@tool
extends Node

const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
const HouseMeshes = preload("res://addons/ember_import/ember_house_mesh_edits.gd")
const Levels = preload("res://addons/ember_import/ember_native_level.gd")
const Grade = preload("res://addons/ember_import/ember_native_grade_links.gd")
const RoadFinish = preload("res://scripts/ember_native_road_finish.gd")
const Roadside = preload("res://addons/ember_import/ember_native_roadside.gd")
const Watercourse = preload("res://addons/ember_import/ember_native_watercourse.gd")
const RunoffGrid = preload("res://world_look/ember_runoff_terrain.gd")
const ConnectedWater = preload("res://world_look/ember_connected_water.gd")
const Canal = preload("res://addons/ember_import/ember_native_canal.gd")
const Rooms = preload("res://addons/ember_import/ember_native_rooms.gd")
const RoomFurnisher = preload("res://addons/ember_import/ember_room_furnisher.gd")
const FurnishCatalog = preload("res://addons/ember_import/ember_room_furnish_catalog.gd")
const FurnishPicker = preload("res://addons/ember_import/ember_visual_library_picker.gd")
const Facade = preload("res://addons/ember_import/ember_native_facade.gd")
const ObjectBrush = preload("res://addons/ember_import/ember_voxel_object_brush.gd")
const WorkshopTheme = preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")
const ToolDock = preload("res://addons/ember_import/ember_workshop_tool_dock.gd")
const TraversalRoute = preload("res://scripts/ember_traversal_route.gd")
const SurfaceCursor = preload("res://addons/ember_import/ember_construction_cursor.gd")
const DirtLane = preload("res://addons/ember_import/ember_native_dirt_lane.gd")
const TRAVERSAL_TYPES := ["route_cable", "route_vine", "route_pipe", "route_ice"]
const ROAD_TOOLS := ["road", "curve", "parallel", "road_points", "branch", "ring"]
const PATH_TOOLS := ["road", "curve", "parallel", "branch", "ring"]
const ROAD_TEMPLATES := ["branch", "ring", "parallel"]
const TERRACE_TOOLS := ["retaining_wall", "stairs"]
const ROW_KINDS := ["hedge", "lamp", "tree", "asset"]
const ROW_TITLES := ["Изгородь", "Фонари", "Деревья", "Из «Ассетов»"]
const ROW_FREE_LINE := 3
const ROW_AREA := 4
const MAP_TOOL_GROUPS := [
	["Дороги", "Path3D", ["curve", "road_points", "branch", "ring", "parallel", "dirt_lane"]],
	["Участки", "GridMap", ["lot", "quarter", "lot_fence"]],
	["Рельеф и проходы", "PlaneMesh", ["level", "retaining_wall", "stairs", "bridge", "wall_road", "rampart"]],
	["Оформление", "MeshInstance3D", ["roadside"]],
	["Вода", "MeshInstance3D", ["river", "water_level"]],
	["Локации", "PackedScene", ["map_passage", "new_map"]],
]
const FREE_MAP_TOOLS := ["dirt_lane", "road", "curve", "branch", "ring", "parallel", "road_points",
	"river", "stairs", "retaining_wall", "rampart"]
const QUAY_POINTER_TOOLS := ["level", "bridge", "road", "curve", "road_points", "branch",
	"stairs", "lot", "quarter", "house", "contour", "open_contour", "lot_fence", "approach", "map_passage"]
const MapPassage := preload("res://addons/ember_import/ember_map_passage.gd")
const ROAD_CARDS := ["Брусчатка", "Каменные плиты", "Две полосы · брусчатка", "Две полосы · плиты"]

const TOOLS := {
	"rampart": ["Крепостная стена", "MeshInstance3D"],
	"new_map": ["Новая Terrain3D-карта", "Add"],
	"map_passage": ["Переход на карту", "PackedScene"],
	"traversal": ["Трассы", "Path3D"],
	"select": ["Выбор", "ToolSelect"],
	"select_inside": ["Выбрать дом", "ToolSelect"],
	"dirt_lane": ["Грунтовая дорога", "Curve3D"],
	"road": ["Прямая", "Path3D"],
	"curve": ["Дороги", "Curve3D"],
	"ring": ["Кольцо", "Curve3D"],
	"parallel": ["Параллельные", "Path3D"],
	"road_points": ["Точки дороги", "ToolMove"],
	"branch": ["Примыкание", "Curve3D"],
	"bridge": ["Мост", "CSGBox3D"],
	"river": ["Река", "Path3D"],
	"water_level": ["Уровень озера или моря", "PlaneMesh"],
	"level": ["Площадка", "PlaneMesh"],
	"retaining_wall": ["Подпорная стена", "CSGBox3D"],
	"wall_road": ["Улица вдоль стены", "Path3D"],
	"stairs": ["Лестница", "Curve3D"],
	"lot": ["Разметить участок", "GridMap"],
	"lot_fence": ["Ограда", "MeshInstance3D"],
	"roadside": ["Расстановка", "Path3D"],
	"quarter": ["Предложить участки", "GridMap"],
	"house": ["Корпус по размерам", "CSGBox3D"],
	"house_compound": ["Корпуса и переходы", "GridMap"],
	"house_floor": ["Разметить пол", "GridMap"],
	"house_levels": ["Следующий этаж", "MoveUp"],
	"contour": ["Контур дома", "GridMap"],
	"open_contour": ["Ограды", "Path3D"],
	"wall": ["Отделка стен", "StandardMaterial3D"],
	"facade_trim": ["Детали фасада", "MeshInstance3D"],
	"window": ["Окна", "Window"],
	"door": ["Двери", "MeshInstance3D"],
	"balcony": ["Балкон", "MeshInstance3D"],
	"roof": ["Форма и размеры", "CSGPolygon3D"],
	"roof_details": ["Детали крыши", "MeshInstance3D"],
	"decor": ["Декор на стену", "OmniLight3D"],
	"approach": ["Дорожка и крыльцо", "Curve3D"],
	"apron": ["Мощение вокруг дома", "GridMap"],
	"room": ["Прямоугольная комната", "CSGBox3D"],
	"room_contour": ["Комната по точкам", "GridMap"],
	"room_template": ["Шаблоны комнат", "PackedScene"],
	"room_furnish_plan": ["Обставить комнату", "MeshInstance3D"],
	"room_platform": ["Площадка по точкам", "PlaneMesh"],
	"room_opening": ["Двусветный зал", "ToolAddNode"],
	"room_platform_rail": ["Ограждение площадки", "MeshInstance3D"],
	"room_split": ["Нож · пол и комнаты", "ToolAddNode"],
	"room_wall": ["Сдвинуть границу", "ToolMove"],
	"room_balcony": ["Выход на балкон", "MeshInstance3D"],
	"room_basement_entry": ["Выход на улицу", "PackedScene"],
	"basement_entry": ["Люк цоколя", "PackedScene"],
	"room_finish": ["Отделка стен", "Material"],
	"room_decor": ["Настенный декор", "MeshInstance3D"],
	"room_window": ["Свет из окна", "SpotLight3D"],
	"room_stair": ["Межэтажная лестница", "Curve3D"],
	"room_passage": ["Проход", "MeshInstance3D"],
	"floor": ["Пол", "GridMap"],
	"ceiling": ["Потолок", "PlaneMesh"],
	"furnish": ["Мебель и предметы", "MeshInstance3D"],
	"pendant": ["Светильники", "OmniLight3D"],
	"room_surface": ["Предметы на мебели", "MeshInstance3D"],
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
	"house_floor": ["Сетка · 1 м", "Сетка · 25 см"],
	"house_levels": ["Сетка · 1 м", "Сетка · 25 см"],
	"open_contour": ["Сетка · 1 м", "Сетка · 25 см"],
	"wall": ["Светлая штукатурка", "Тёплая терракота", "Серо-зелёная"],
	"window": ["Прямоугольное", "Арочное", "Треугольное"],
	"door": ["Тёплое дерево", "Сине-зелёная"],
	"roof_details": Site.ROOF_TINTS,
	"decor": ["Настенный фонарь"],
	"room_contour": ["Сетка · 1 м", "Сетка · 25 см"],
	"room_platform": ["Сетка · 1 м", "Сетка · 25 см"],
	"room_opening": ["Сетка · 1 м", "Сетка · 25 см"],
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
	"rampart": "Поставь две точки на земле. Ширина и высота задают стену с проходом наверху.",
	"new_map": "Создайте карту с готовой землёй и точкой старта.",
	"map_passage": "Поставьте границу перехода там, где герой должен покинуть карту.",
	"traversal": "Укажите начало и конец на поверхности. Shift + щелчок выбирает готовую трассу.",
	"select": "Щёлкните по объекту застройки. Варианты и действия появятся справа.",
	"select_inside": "Щёлкните по фасаду дома, у которого комнаты находятся в этой сцене.",
	"dirt_lane": "Поставьте точки на сухой земле. Enter применяет, Backspace убирает точку, Esc отменяет.",
	"road": "Начните на земле или на свободном конце улицы, затем поставьте вторую точку.",
	"curve": "Щёлкните по земле или свободному концу, чтобы провести дорогу. Щелчок по полотну открывает правку.",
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
	"lot_fence": "Выберите секции во вкладке «Варианты». Enter применяет ограду, Esc возвращает к границе.",
	"roadside": "Выберите край дороги, границу участка, свободную линию или площадь.",
	"quarter": "Выберите сторону в параметрах и щёлкните по дороге, чтобы увидеть свободные места.",
	"house": "Быстрая постройка дома с полом, стенами и крышей. Выберите размеры и щёлкните на участке.",
	"house_floor": "Выберите участок. Поставьте углы пола, затем замкните контур или нажмите Enter.",
	"house_levels": "Создайте этаж по нижнему и поправьте его контур по точкам.",
	"open_contour": "ЛКМ ставит точки · Enter строит · Backspace убирает точку · Shift + ЛКМ выбирает готовую линию.",
	"contour": "Выберите участок · ЛКМ ставит углы · щелчок по первому углу замыкает · Backspace убирает точку · Esc сбрасывает.",
	"wall": "Выберите сторону стены в 3D, затем карточку отделки.",
	"facade_trim": "Выберите дом, чтобы настроить цоколь, угловые стойки и межэтажный пояс.",
	"window": "Щёлкните по окну для правки или по свободной стене для установки.",
	"door": "Выберите дверь или место на стене. На верхнем этаже нужен балкон.",
	"balcony": "Щёлкни по наружной стене второго этажа. Ширина, вылет и перила доступны в настройках.",
	"roof": "Выберите дом. Форма крыши во вкладке «Варианты», размеры в «Параметрах».",
	"roof_details": "Выберите дом, чтобы настроить покрытие и детали крыши.",
	"decor": "Щёлкни по предмету для правки или по свободной стене для установки.",
	"approach": "Щёлкни по дому. В настройках выбираются крыльцо, козырёк, колонны и подход от улицы.",
	"apron": "Выберите дом, чтобы уложить или сменить покрытие вдоль стен.",
	"room": "Поставьте два угла комнаты. У соседних комнат появится проход в общей стене.",
	"room_contour": "ЛКМ ставит углы · щелчок по первой точке замыкает · Backspace убирает точку · Esc отменяет.",
	"room_template": "Выберите комнату для сохранения или карточку шаблона для размещения.",
	"room_furnish_plan": "Щёлкни по комнате, выбери её назначение и посмотри расстановку.",
	"room_platform": "2-й этаж · ЛКМ ставит углы · щелчок по первой точке замыкает · Backspace убирает точку · Esc отменяет.",
	"room_opening": "Поставьте углы проёма · первая точка или Enter замыкает · Esc отменяет.",
	"room_platform_rail": "Щёлкни по ограждению в 3D и выбери материал во вкладке «Варианты».",
	"room_split": "Поставьте начало и конец разреза на краях одной области пола. Esc отменяет разрез.",
	"room_wall": "Потяните метку поперёк границы. Соседние области пола перестроятся вместе.",
	"room_stair": "Выбери направление в параметрах. Щёлкни на текущем этаже, затем на соседнем · Esc отменяет.",
	"room_balcony": "На втором этаже щёлкни по наружной стене комнаты. Выбери балкон в параметрах.",
	"room_basement_entry": "Выбери «Цоколь», затем щёлкни по наружной стене для ответной двери.",
	"basement_entry": "Выбери участок с домом. В карточках можно поставить люк, перенести его или открыть интерьер.",
	"room_finish": "Щёлкни по перегородке и выбери отделку во вкладке «Варианты». Там же можно выбрать другую сторону.",
	"room_decor": "Выбери деталь во вкладке «Варианты», затем щёлкни по стене со стороны комнаты на нужной высоте.",
	"room_window": "Щёлкни по наружной стене комнаты или по окну, чтобы задать проём и свет.",
	"room_passage": "Щёлкни по общей стене и выбери проём, дверь или арку. Esc отменяет примерку.",
	"house_compound": "Выбери корпус или соединение справа. Esc отменяет текущую примерку.",
	"floor": "Выберите комнату в 3D и покрытие во вкладке «Варианты».",
	"ceiling": "Выберите комнату в 3D и отделку потолка во вкладке «Варианты».",
	"furnish": "Выберите предмет во вкладке «Варианты» и щёлкните по свободному месту на полу.",
	"pendant": "Выберите светильник и щёлкните по сетке потолка.",
	"room_surface": "Выберите предмет и наведитесь на столешницу. Щелчок ставит его на клетку.",
}
const FACADE_TOOLS := ["wall", "window", "door", "decor", "balcony"]
const FACADE_PLACEMENT_TOOLS := ["window", "door", "decor"]
const BUILD_GRID_MAJOR := 1.0
const BUILD_GRID_FINE := 0.25
const CONTOUR_ROOF_LEVEL := 3
const ROOM_PLACEMENT_TOOLS := ["furnish", "pendant", "room_decor", "room_surface"]
const ROOM_TOOL_GROUPS := [
	["Планировка", "GridMap", ["room", "room_contour", "room_split", "room_wall", "room_passage", "room_template", "room_window"]],
	["Этажи и лестницы", "MoveUp", ["room_stair", "room_platform", "room_platform_rail", "room_balcony", "room_basement_entry"]],
	["Отделка", "StandardMaterial3D", ["room_finish", "floor", "ceiling"]],
	["Обстановка", "MeshInstance3D", ROOM_PLACEMENT_TOOLS + ["room_furnish_plan"]],
]
const HOUSE_TOOL_GROUPS := [
	["Пол и этажи", "GridMap", ["house_floor", "house_levels", "house", "room_opening", "room_stair", "room_platform", "room_platform_rail"]],
	["Стены и комнаты", "MeshInstance3D", ["contour", "room_split", "room_wall", "room", "room_contour", "room_template", "house_compound"]],
	["Окна и двери", "Window", ["window", "door", "room_passage", "room_window"]],
	["Крыша", "CSGPolygon3D", ["roof", "roof_details"]],
	["Отделка", "StandardMaterial3D", ["wall", "facade_trim", "balcony", "decor", "room_finish", "floor", "ceiling", "room_balcony"]],
	["Обстановка", "MeshInstance3D", ROOM_PLACEMENT_TOOLS + ["room_furnish_plan"]],
	["Двор и вход", "Path3D", ["open_contour", "apron", "approach", "basement_entry", "room_basement_entry"]],
]
const CONTOUR_TOOLS := ["contour", "open_contour", "house_floor", "house_levels"]
const ROOM_GRID_TOOLS := ["room", "room_contour", "room_template", "room_furnish_plan", "room_platform", "room_opening", "room_split", "room_wall", "room_stair", "floor", "ceiling", "furnish", "pendant"]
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
var _map_link_draft: Dictionary
var _map_link_gate := Vector3.INF
var _map_link_hover := Vector3.INF
var _map_link_width := 3.0
var _room_props: Node3D
var _room_body_id := 0
var _room_body_host := ""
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
var _room_stair_turn := Vector2.INF
var _room_stair_rejected_end := Vector2.INF
var _room_stair_turning := false
var _room_stair_id := -1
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
var _left_column: VBoxContainer
var _left_navigation: VBoxContainer
var _compact_toggle: Button
var _dock_open := false
var _editor_window: Window
var _mode_buttons: Array[Button] = []
var _room_context: VBoxContainer
var _room_context_name: Label
var _room_body_row: HBoxContainer
var _room_body_picker: OptionButton
var _room_floor: OptionButton
var _room_floor_levels: Array[int] = []
var _house_parameter_folds := {}
var _compound_mode := 0
var _compound_selected := 0
var _compound_edit := 0
var _compound_corner := Vector2.INF
var _compound_start := {}
var _compound_preview := {}
var _compound_width := 1.8
var _compound_turn := false
const COMPOUND_ROUND_MODE := 4
const COMPOUND_RAMPART_MODE := 5
var _rampart_width := 2.5
var _rampart_height := 3.0
var _rampart_gate_preview := {}
var _compound_link_index := 0
var _dormer_target := {}
var _dormer_preview := {}
var _tools: VBoxContainer
var _bottom: PanelContainer
var _tool_dock: ToolDock
var _cards: VBoxContainer
var _variant_cards: VBoxContainer
var _actions: HBoxContainer
var _gallery_group: ButtonGroup
var _card_renderer: EmberVoxelPreviewRenderer
var _card_images: Dictionary = {}
var _card_waiting: Dictionary = {}
var _card_buttons: Dictionary = {}
var _opening_settings_tab := 0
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
var _cancel_house_move: Button
var _moving_opening := false
var _quarter_actions: HFlowContainer
var _status: Label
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
var _pending_wall_height := INF
var _contour_floor_mode := false
var _upper_floor_cover_mode := false
var _upper_floor_cover_zone := "terrace"
var _upper_floor_cover_hover := ""
var _upper_floor_cover_regions := {}
var _upper_floor_patch_drawing := false
var _upper_floor_patch_draft := PackedVector2Array()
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
var _house_level := 0
var _house_section := false
var _house_from_lot := ""
var _house_view: Button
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
var _level_blocker := {}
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
var _retaining_road := {}
var _retaining_road_side := 0.0
var _retaining_height := 0.85
var _terrace_preview: Dictionary = {}
var _stair_drag := -1
var _stair_offset := Vector2.ZERO
var _stair_points := PackedVector2Array()
var _stair_route_lifts := PackedFloat32Array()
var _stair_route_point := -1
var _stair_route_drag := {}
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
var _river_section_drag := {}
var _river_inserting := false
var _water_bake_pid := -1
var _river_preview := {}
var _river_fit_preview := {}
var _starting_water: Node3D
var _starting_water_enabled := false
var _starting_water_pending := false
var _starting_water_flow_button: Button
var _water_level_target := {}
var _water_level_value := 0.0
var _water_level_preview := {}
var _river_cursor_join := {}
var _river_hover_host := ""
var _river_hover_water := {}
var _path_radii := PackedFloat32Array()
var _snap_right_angle := false
var _road_geometry: VBoxContainer
var _road_snap_button: Button
var _corner_index := -1
var _corner_preview := NAN
var _road_width_preview := NAN
var _canal_feedback := {}
var _canal_street_widths := {}
var _canal_street_focus := ""
var _canal_preview_timer: Timer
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
var _parallel_controls: HFlowContainer
var _parallel_gap: SpinBox
var _parallel_canal: CheckBox
var _parallel_apply: Button
var _parallel_note: Label
var _parallel_layout := {}
var _grade_label: Label
var _try_bridge_button: Button
var _road_bridge_offer := {}
var _grade_road := {}
var _road_passage := {}
var _through_preview := {}
var _upper_crossings: Array[Dictionary] = []
var _crossing_timer: Timer
var _road_support_error := ""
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
var _traversal_widths := PackedFloat32Array()
var _traversal_source_widths := PackedFloat32Array()
var _traversal_gizmo := false
var _points_3d_button: Button
var _points_done_button: Button
var _points_save_button: Button
var _row_settings := {}
var _row_layout := {}
var _row_hover_settings := {}
var _row_hover_layout := {}
var _row_asset_catalog: Array[Dictionary] = []
var _row_source: Node3D
var _row_draft := {}
var _row_context_binding := -1
var _lot_preview: Dictionary = {}
var _lot_outline_draft := PackedVector2Array()
var _lot_zones: Array[Dictionary] = []
var _lot_zone_key := []
var _lot_zone_timer: Timer
var _lot_corner := Vector2.INF
var _lot_press := Vector2.INF
var _lot_press_confirms := false
var _lot_corner_error := ""
var _house_outline: Dictionary = {}
var _new_house_lot := {}
var _new_house_outline := {}
var _house_moving := false
var _house_move_point := Vector2.INF
var _lot_edit := {}
var _lot_edit_source: Resource
var _lot_edit_error := ""
enum LotEdit { POINTS, INSERT, MOVE, ROTATE, ENTRANCE }
var _lot_edit_mode := LotEdit.POINTS
var _lot_gate_mode := 0
var _lot_gate_index := 0
var _lot_edit_drag := {}
var _lot_edit_edge := {}
var _lot_edit_motion := Transform2D.IDENTITY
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
	_crossing_timer.timeout.connect(_check_road_draft)
	_canal_preview_timer = Timer.new()
	_canal_preview_timer.one_shot = true
	_canal_preview_timer.wait_time = 0.18
	add_child(_canal_preview_timer)
	_canal_preview_timer.timeout.connect(_refresh_road_drag_preview)
	_lot_zone_timer = Timer.new()
	_lot_zone_timer.one_shot = true
	_lot_zone_timer.wait_time = 0.18
	add_child(_lot_zone_timer)
	_lot_zone_timer.timeout.connect(_build_lot_zones)
	set_process(false)
	_toolbar = toolbar
	_toolbar.pressed.connect(_toggle)
	var theme := WorkshopTheme.build(EditorInterface.get_editor_theme())
	_left = PanelContainer.new()
	_left.name = "EmberConstructionTools"
	_left.theme = theme
	_left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_column = VBoxContainer.new()
	_left.add_child(_left_column)
	var modes := HBoxContainer.new()
	_left_column.add_child(modes)
	for title in ["Карта", "Дом"]:
		var mode := _button(title, "WorkshopSegmentButton")
		mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mode.pressed.connect(_set_mode.bind(_mode_buttons.size()))
		_mode_buttons.append(mode)
		modes.add_child(mode)
	_install_room_context()
	_compact_toggle = _button("Настройки", "WorkshopSegmentButton", "GuiOptionButton")
	_compact_toggle.tooltip_text = "Параметры и варианты текущего инструмента"
	_compact_toggle.toggle_mode = true
	_compact_toggle.toggled.connect(_show_compact_settings)
	_compact_toggle.hide()
	_left_column.add_child(_compact_toggle)
	_left_navigation = VBoxContainer.new()
	_left_navigation.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_column.add_child(_left_navigation)
	_left_navigation.add_child(HSeparator.new())
	var tool_scroll := ScrollContainer.new()
	tool_scroll.name = "ConstructionToolList"
	tool_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tool_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tool_scroll.follow_focus = true
	_left_navigation.add_child(tool_scroll)
	_tools = VBoxContainer.new()
	_tools.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tool_scroll.add_child(_tools)
	_grid_toggle = CheckBox.new()
	_grid_toggle.name = "ConstructionGridSnap"
	_grid_toggle.text = "Привязка к сетке"
	_grid_toggle.button_pressed = _snap_map_grid
	_grid_toggle.toggled.connect(_set_grid_snap)
	_left_navigation.add_child(_grid_toggle)
	_plugin.add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _left)
	_left.hide()
	_tool_dock = ToolDock.new()
	_tool_dock.name = "EmberConstructionToolDock"
	_tool_dock.title = "Застройка"
	_tool_dock.theme = theme
	_editor_window = EditorInterface.get_base_control().get_window()
	_editor_window.size_changed.connect(_fit_tool_workspace)
	var settings := _tool_dock.parameters
	_cards = VBoxContainer.new()
	_cards.add_theme_constant_override("separation", 8)
	settings.add_child(_cards)
	_variant_cards = _tool_dock.variants
	_window_controls = HFlowContainer.new()
	_window_controls.name = "WindowSettings"
	_window_controls.hide()
	settings.add_child(_window_controls)
	_install_road_geometry()
	settings.add_child(_road_geometry)
	_quarter_actions = HFlowContainer.new()
	_quarter_actions.add_theme_constant_override("h_separation", 8)
	settings.add_child(_quarter_actions)
	_quarter_actions.hide()
	_install_quarter_controls()

	_bottom = PanelContainer.new()
	_bottom.name = "EmberConstructionStatus"
	_bottom.theme = theme
	_actions = HBoxContainer.new()
	_bottom.add_child(_actions)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_actions.add_child(_status)
	_try_bridge_button = _button("Примерить мост", "WorkshopPrimaryButton", "CSGBox3D")
	_try_bridge_button.name = "TryBridge"
	_try_bridge_button.hide()
	_try_bridge_button.pressed.connect(_try_road_bridge)
	_actions.add_child(_try_bridge_button)
	_install_point_toolbar()
	_facade_actions = HBoxContainer.new()
	_facade_actions.name = "FacadePlacementActions"
	_facade_actions.hide()
	_actions.add_child(_facade_actions)
	_facade_apply = _button("Подтвердить · Enter", "WorkshopPrimaryButton", "CheckBox")
	_facade_apply.name = "ConfirmFacadePlacement"
	_facade_apply.pressed.connect(_confirm_facade_placement)
	_facade_actions.add_child(_facade_apply)
	var cancel := _button("Отменить · Esc", "WorkshopSegmentButton")
	cancel.pressed.connect(_cancel_facade_placement)
	_facade_actions.add_child(cancel)
	_cancel_house_move = _button("Отменить перенос · Esc", "WorkshopSegmentButton")
	_cancel_house_move.hide()
	_cancel_house_move.pressed.connect(_set_house_moving.bind(false))
	_actions.add_child(_cancel_house_move)
	_plugin.add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_BOTTOM, _bottom)
	_bottom.hide()
	context_changed.call_deferred(EditorInterface.get_edited_scene_root())


func release() -> void:
	close()
	_editor_window.size_changed.disconnect(_fit_tool_workspace)
	_disconnect_cursor_host()
	_watch_grade_scene(null)
	_plugin.remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _left)
	_plugin.remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_BOTTOM, _bottom)
	_left.queue_free()
	_bottom.queue_free()
	_tool_dock.queue_free()


func _fit_tool_workspace() -> void:
	if not _active: return
	var compact := _editor_window.size.x < maxf(1400, 1200 * EditorInterface.get_editor_scale())
	var inplace := _tool_dock.content.get_parent() == _left_column
	if compact:
		if inplace: return
		var show_settings := _dock_open
		_tool_dock.content.reparent(_left_column, false)
		if _dock_open:
			_plugin.remove_dock(_tool_dock)
			_dock_open = false
		_compact_toggle.show()
		_compact_toggle.set_pressed_no_signal(show_settings)
		_show_compact_settings(show_settings)
	else:
		if _dock_open: return
		if inplace: _tool_dock.content.reparent(_tool_dock, false)
		_tool_dock.content.show()
		_compact_toggle.hide()
		_left_navigation.show()
		_plugin.add_dock(_tool_dock)
		_tool_dock.make_visible()
		_dock_open = true


func _show_compact_settings(value: bool) -> void:
	_compact_toggle.text = "Инструменты" if value else "Настройки"
	_left_navigation.visible = not value
	_tool_dock.content.visible = value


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
	if scene != _scene:
		var draft := _map_link_draft
		close()
		if not draft.is_empty() and is_instance_valid(scene) and scene.scene_file_path in [
			draft.get("source_path"), draft.get("target_path"),
		]:
			if MapPassage.map_for(scene) != null:
				_map_link_draft = draft
				_toggle()
				_set_tool("map_passage")
			elif is_instance_valid(draft.source):
				_map_link_draft = draft
				_map_link_draft.erase("target_path")
				_map_link_draft.notice = "Для перехода выберите сохранённую игровую сцену Terrain3D."
				EditorInterface.open_scene_from_path.call_deferred(draft.source_path)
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
	if _tool == "roadside":
		_clear_roadside_hover()
		_preview_roadside()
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
	_house_level = 0
	_house_section = false
	_room_stair_down = false
	_room_basement_depth = Rooms.read_basement(_room_props).get("depth", Rooms.STOREY_HEIGHT) if _room_props != null else Rooms.STOREY_HEIGHT
	_room_stair_width = Rooms.read_stair(_room_props).get("width", 1.5) if _room_props != null else 1.5
	_site = Site.new(map) if interior == null else null
	_library_parts = Facade.library_parts()
	for button in _mode_buttons: button.visible = interior == null
	_choices.erase("decor")
	_active = true
	_toolbar.set_pressed_no_signal(true)
	_left.show()
	_fit_tool_workspace()
	_bottom.show()
	_set_mode(2 if interior != null else 0)


func close() -> void:
	if not _active: return
	_active = false
	_left.hide()
	_bottom.hide()
	if _dock_open:
		_plugin.remove_dock(_tool_dock)
		_dock_open = false
	if _tool_dock.content.get_parent() == _left_column:
		_tool_dock.content.reparent(_tool_dock, false)
	_compact_toggle.set_pressed_no_signal(false)
	_toolbar.set_pressed_no_signal(false)
	_scene = null
	_site = null
	_clear_room_slice()
	_room_props = null
	_camera = null
	_selected = ""
	_house_from_lot = ""
	_row_draft.clear()
	_cancel_map_link()
	_reset_pointer()
	_plugin.update_overlays()


func _room_target(house: Node3D) -> Node3D:
	if house == null or not house.has_meta(Rooms.SHELL_META): return null
	if _room_body_host == _selected and _room_body_id != 0:
		var body := Site.compound_body(house, _room_body_id)
		if body != null and body.has_meta(Rooms.SHELL_META): return body
	return house


func _select_room_body(id: int) -> void:
	_room_body_id = id
	_room_body_host = _selected
	var level := _room_level if _mode == 2 else _house_level
	if _mode != 2:
		_set_mode(2)
		return
	_room_props = _room_target(_site.find_piece(Site.HOUSE, _selected))
	_room_index = -1
	_room_basement_depth = Rooms.read_basement(_room_props).get("depth", Rooms.STOREY_HEIGHT)
	var floors := int(_room_props.get_meta(Rooms.SHELL_FLOORS_META, 1))
	var spiral := Site.shared_room_layout(_room_props.get_meta(Site.STYLES, {})).has(Site.TOWER_SPIRAL)
	var next_tool := _tool
	if (spiral and _tool in ["room_opening", "room_stair"]) or (
			floors < 2 and _tool in ["room_opening", "room_platform", "room_platform_rail"]):
		next_tool = "room_split"
	_set_tool(next_tool)
	_select_room_level(clampi(level, Rooms.lowest_level(Rooms.read(_room_props)), floors - 1))


func _set_mode(value: int) -> void:
	_clear_room_slice()
	_mode = value
	if _mode == 2: _house_section = true
	_room_index = -1
	_room_props = null
	if _mode == 2:
		var interior := Rooms.find_map(_scene)
		if interior != null:
			_room_props = interior.get_node("Props") as Node3D
		elif _site != null:
			_room_props = _room_target(_site.find_piece(Site.HOUSE, _selected))
		if _room_props != null:
			_room_level = clampi(_house_level, Rooms.lowest_level(Rooms.read(_room_props)),
				int(_room_props.get_meta(Rooms.SHELL_FLOORS_META, 2)) - 1)
			_room_stair_down = false
			_room_basement_depth = Rooms.read_basement(_room_props).get("depth", Rooms.STOREY_HEIGHT)
			_room_stair_width = Rooms.read_stair(_room_props).get("width", 1.5)
	for index in _mode_buttons.size():
		var mode := _mode_buttons[index]
		mode.toggle_mode = true
		mode.set_pressed_no_signal(index == mini(_mode, 1))
	var initial := "select" if _mode == 0 else "house"
	var return_lot := {}
	if _mode == 0:
		if _site != null and not _house_from_lot.is_empty() and _selected == _house_from_lot:
			return_lot = _selected_lot(_site.read_plan())
		_house_from_lot = ""
		if not return_lot.is_empty(): initial = "lot"
	if _mode == 1 and _site != null:
		var house := _site.find_piece(Site.HOUSE, _selected)
		if house == null or house.get_meta(Site.STYLES, {}).get(Site.HOUSE_PHASE, -1) == Site.HousePhase.FLOOR:
			initial = "house_floor"
	if _mode == 2: initial = "select_inside" if _room_props == null else "room"
	_set_tool(initial)
	if not return_lot.is_empty():
		_select_lot_edit(return_lot)
		_plugin.update_overlays()


func _set_tool(value: String, row_binding := -1) -> void:
	if _site != null and _mode != 0:
		var room_tool := _is_house_room_tool(value)
		if room_tool:
			var house := _site.find_piece(Site.HOUSE, _selected)
			var target := _room_target(house)
			if value != "select_inside" and target == null:
				_message("Сначала поднимите наружные стены или подключите комнаты у выбранного дома.")
				return
			if value == "room_opening":
				var styles: Dictionary = target.get_meta(Site.STYLES, {})
				if not styles.has(Site.HOUSE_PHASE) or Site.contour_wall_storeys(styles) < 2:
					_message("Для двусветного зала поднимите наружные стены второго этажа в «Следующий этаж».")
					return
			var room_changed := _room_props != target or _mode != 2
			_room_props = target
			if _mode != 2: _house_section = true
			_mode = 2
			if _room_props != null:
				if room_changed:
					_room_level = clampi(_house_level, Rooms.lowest_level(Rooms.read(_room_props)),
						int(_room_props.get_meta(Rooms.SHELL_FLOORS_META, 1)) - 1)
				if value == "room_opening": _room_level = 1
				_room_basement_depth = Rooms.read_basement(_room_props).get("depth", Rooms.STOREY_HEIGHT)
				_room_stair_width = Rooms.read_stair(_room_props).get("width", 1.5)
		else:
			_mode = 1
			_room_props = null
	_map_link_gate = Vector3.INF
	_map_link_hover = Vector3.INF
	if _tool == "roadside" and _roadside_has_draft():
		_row_draft = {"settings": _row_settings,
			"source_id": _row_source.get_instance_id() if is_instance_valid(_row_source) else 0}
	if value != "roadside": _row_asset_catalog.clear()
	_tool = value
	_row_context_binding = row_binding
	var facade_grid := _mode == 1 and _tool in FACADE_PLACEMENT_TOOLS
	_grid_toggle.visible = (_mode == 0 and _tool in FREE_MAP_TOOLS) or facade_grid
	_grid_toggle.set_pressed_no_signal(_facade_snap if facade_grid else _snap_map_grid)
	if _tool in ["room_platform", "room_platform_rail"]: _room_level = 1
	_reset_pointer()
	if _tool == "room_stair":
		_room_stair_down = _room_level > 0
		_room_stair_width = _room_saved_stair().get("width", 1.5)
	var row_notice := _restore_roadside_draft() if _tool == "roadside" else ""
	if _tool == "house_floor": _house_level = 0
	if _tool == "house_levels": _house_level = maxi(1, _house_level)
	if _tool in ["contour", "house_levels"]:
		_contour_storey = clampi(_house_level, 0, 2)
		_contour_floor_mode = _tool == "house_levels"
	_sync_construction_view()
	for child in _tools.get_children():
		_tools.remove_child(child)
		child.queue_free()
	if _mode == 0:
		_add_tool_button("select")
		_add_tool_groups(MAP_TOOL_GROUPS)
		_add_tool_button("traversal")
	elif _site == null:
		_add_room_tools()
	else:
		var house := _site.find_piece(Site.HOUSE, _selected)
		_add_tool_groups(_available_room_groups(HOUSE_TOOL_GROUPS, _room_props if _mode == 2 else house), true)
	_refresh_cards()
	if _tool != "map_passage": _message(_lot_hint() if _tool == "lot" else INSTRUCTIONS[_tool])
	if _tool == "roadside":
		_preview_roadside()
		if not row_notice.is_empty(): _message(row_notice)
	_plugin.update_overlays()


func _is_house_room_tool(tool: String) -> bool:
	return tool in ["select_inside", "room_opening"] or ROOM_TOOL_GROUPS.any(func(group: Array): return tool in group[2])


func _add_room_tools() -> void:
	if _site != null: _add_tool_button("select_inside")
	if _room_props == null: return
	_add_tool_groups(_available_room_groups(ROOM_TOOL_GROUPS, _room_props), true)


func _available_room_groups(source: Array, house: Node3D) -> Array:
	var unavailable := []
	if house != null and house.has_meta(Rooms.SHELL_META):
		unavailable = ["room_balcony", "room_basement_entry", "room_window", "room", "room_contour"]
		if house.get_meta(Rooms.SHELL_FLOORS_META, 1) < 2:
			unavailable.append_array(["room_platform", "room_platform_rail"])
		var layout := Site.shared_room_layout(house.get_meta(Site.STYLES, {}))
		if layout.has(Site.TOWER_SPIRAL):
			unavailable.append_array(["room_opening", "room_stair"])
	var groups := []
	for group in source:
		var tools: Array = group[2].filter(func(id: String): return id not in unavailable)
		if not tools.is_empty(): groups.append([group[0], group[1], tools])
	return groups


func _add_tool_groups(groups: Array, keep_single_groups := false) -> void:
	for group in groups:
		var tools: Array = group[2]
		if tools.size() == 1 and not keep_single_groups:
			_add_tool_button(tools[0])
			continue
		var expanded := _tool in tools
		var button := _button(group[0], "WorkshopDisclosureButton", group[1])
		if tools[0] == "curve": button.name = "RoadsTool"
		if tools[0] == "lot": button.name = "LotsTool"
		if tools[0] == "level": button.name = "GradePassagesTool"
		if tools[0] == "roadside": button.name = "RoadsideTool"
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.set_pressed_no_signal(expanded)
		button.pressed.connect(_select_tool_group.bind(button, tools))
		_tools.add_child(button)
		if expanded:
			var indent := MarginContainer.new()
			indent.add_theme_constant_override("margin_left", 12)
			var children := VBoxContainer.new()
			indent.add_child(children)
			_tools.add_child(indent)
			for name in tools:
				if tools[0] == "curve" and name in ["curve", "road_points", "branch", "ring", "parallel"]: continue
				if tools[0] == "lot" and name == "lot_fence": continue
				if tools[0] == "level" and name == "wall_road": continue
				_add_tool_button(name, children)


func _select_tool_group(button: Button, tools: Array) -> void:
	if tools[0] == "curve" and _tool in ["road_points", "dirt_lane"]:
		_set_tool("curve")
		return
	if _tool in tools:
		button.set_pressed_no_signal(true)
	else:
		_set_tool(tools[0])


func _add_tool_button(name: String, container: VBoxContainer = null) -> void:
	var entry: Array = TOOLS[name]
	var button := _button(entry[0], "WorkshopToolButton", entry[1])
	if name == "roadside":
		button.name = "RoadsideTool"
		button.text = "Оформление"
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.toggle_mode = true
	button.set_pressed_no_signal(name == _tool)
	button.tooltip_text = INSTRUCTIONS[name]
	if name == "select" and _mode == 1:
		button.pressed.connect(_set_mode.bind(0))
	elif name == "lot":
		button.pressed.connect(_start_new_lot)
	else:
		button.pressed.connect(_set_tool.bind(name))
	(_tools if container == null else container).add_child(button)


func _reset_pointer() -> void:
	_close_starting_water()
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
	_pending_wall_height = INF
	_clear_compound_draft()
	_clear_dormer_draft()
	_contour_floor_mode = false
	_reset_upper_floor_cover()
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
	_clear_roadside_hover()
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
	_path_join = {}
	_road_bridge_offer.clear()
	_path_lifts.clear()
	if _road_lift_toggle != null: _road_lift_toggle.set_pressed_no_signal(false)
	if _road_span_toggle != null: _road_span_toggle.set_pressed_no_signal(false)
	if _road_span_support != null: _road_span_support.select(0)
	if _road_arch_count != null: _road_arch_count.set_value_no_signal(1)
	_bridge_pier_count = 0
	_bridge_is_pier = false
	_bridge_start.clear()
	_free_bridge_approach(_bridge_offer.get("approach", {}))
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
	_retaining_road.clear()
	_retaining_road_side = 0.0
	_terrace_preview.clear()
	_stair_drag = -1
	_stair_points.clear()
	_stair_route_lifts.clear()
	_stair_route_point = -1
	_stair_route_drag = {}
	_river_link = {}
	_river_source_host = ""
	if not _river_id.is_empty(): _river_settings = RIVER_DEFAULTS.duplicate()
	_river_id = ""
	_river_point = -1
	_river_level_point = -1
	_river_width_point = -1
	_river_section_drag.clear()
	_river_inserting = false
	_river_preview = {}
	_river_fit_preview = {}
	_river_settings.erase("bank_fit")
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
	_canal_feedback = {}
	_canal_street_widths = {}
	_canal_street_focus = ""
	if is_instance_valid(_canal_preview_timer): _canal_preview_timer.stop()
	_road_drag.clear()
	_path_existing = ""
	_path_reversed = false
	_grade_road.clear()
	_grade.clear()
	_road_passage.clear()
	_road_support_error = ""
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
	_room_stair_turn = Vector2.INF
	_room_stair_turning = false
	_room_stair_id = -1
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
	_lot_outline_draft.clear()
	_lot_zones.clear()
	_lot_zone_key.clear()
	if is_instance_valid(_lot_zone_timer): _lot_zone_timer.stop()
	_clear_lot_corners()
	_lot_edit.clear()
	_lot_edit_source = null
	_lot_edit_error = ""
	_lot_edit_drag.clear()
	_lot_edit_edge.clear()
	_lot_edit_motion = Transform2D.IDENTITY
	_clear_quarter()


func _refresh_cards() -> void:
	_rampart_gate_preview.clear()
	var rooms := Rooms.read(_room_props) if is_instance_valid(_room_props) else []
	var lowest_level := Rooms.lowest_level(rooms)
	_refresh_room_context(lowest_level)
	_balcony_outline.clear()
	_house_outline.clear()
	_new_house_lot.clear()
	_new_house_outline.clear()
	_window_controls.hide()
	if _tool not in ["road", "curve", "branch"]: _try_bridge_button.hide()
	_cancel_house_move.visible = _tool == "house" and _house_moving
	_sync_facade_actions()
	_refresh_point_toolbar()
	_tool_dock.clear_actions()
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
	if _tool == "rampart":
		_quarter_actions.hide()
		_road_geometry.hide()
		_rampart_cards(true)
		return
	if _tool in ["map_passage", "new_map"]:
		_quarter_actions.hide()
		_road_geometry.hide()
		_map_link_cards()
		return
	if _tool == "traversal":
		_tool_dock.set_target("Трасса · точки в 3D" if _traversal_gizmo else "Трассы")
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
	if _room_index >= 0 and _room_index < rooms.size():
		room = rooms[_room_index]
		selected_name = "%s %d" % ["Площадка" if Rooms.is_platform(room) else "Комната", _room_index + 1]
	var name: String = TOOLS[_tool][0]
	var selected_canal := _editable_canal(_selected) if _tool == "road_points" else null
	if _tool == "road_points":
		name = "Канал · правка" if selected_canal != null else "Дороги · правка"
		if selected_canal != null: selected_name = str(selected_canal.name)
	if _tool == "lot" and index >= 0 and plan.regions[index].kind == "construction": name = "Участок"
	if _tool == "lot_fence": name = "Участок · ограда"
	if _tool == "level" and not _level_quay.is_empty(): name = "Набережная"
	if _tool == "bridge" and _bridge_is_pier: name = "Причал"
	_tool_dock.set_target(name, selected_name)
	if _tool == "dirt_lane":
		_road_geometry.hide()
		_quarter_actions.hide()
		_dirt_lane_cards()
		return
	var new_structure: String = {"level": "Новая площадка", "retaining_wall": "Новая подпорная стена",
		"stairs": "Новая лестница", "bridge": "Новый мост"}.get(_tool, "")
	if not new_structure.is_empty() and (not _level_id.is_empty() or is_instance_valid(_terrace_selected)
			or is_instance_valid(_bridge_rail_target)):
		_tool_dock.actions.text = "Действия с сооружением"
		_tool_dock.add_action(new_structure, _set_tool.bind(_tool))
	if _tool == "road_points" or _tool in ROAD_TEMPLATES:
		var draw_road := _button("Провести или продлить", "WorkshopSegmentButton", "Path3D")
		draw_road.name = "DrawRoad"
		draw_road.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		draw_road.pressed.connect(_set_tool.bind("curve"))
		_cards.add_child(draw_road)
	elif _tool == "curve" and _path_points.is_empty():
		var templates := _choice_card("Дополнительно", ["Выбрать инструмент", "Примыкание и перекрёсток", "Кольцо", "Параллельные дороги"], 0)
		templates.set_item_disabled(0, true)
		templates.item_selected.connect(func(choice: int): _set_tool(ROAD_TEMPLATES[choice - 1]))
	if _tool == "lot" and not _lot_edit.is_empty():
		_lot_context_cards(_lot_edit)
		_lot_cards()
		_quarter_actions.hide()
		_refresh_road_geometry()
		return
	var selected_lot := _selected_lot(plan) if _tool in ["lot", "lot_fence"] else {}
	if not selected_lot.is_empty(): _lot_context_cards(selected_lot)
	if _tool == "lot": _lot_placement_cards()
	var values: Array = CARDS.get(_tool, []).duplicate()
	if _tool == "lot" and _choices.get("lot_placement", 0) == 1:
		values[Site.GRIDS.size()] = "По двум углам"
	var first_material := values.size()
	var surface_tool := _tool in ["floor", "ceiling"]
	var coverings := Rooms.covering_materials(_tool) if surface_tool else []
	for material: Dictionary in coverings: values.append(material.title)
	var library_start := values.size()
	var parts: Array = _library_parts.get(_tool, [])
	for entry: Dictionary in parts:
		values.append(str(entry.title).capitalize())
	var selected_house := _site.find_piece(Site.HOUSE, _selected) if _site != null and not _selected.is_empty() else null
	if _upper_floor_cover_mode: values.clear()
	var styles: Dictionary = selected_house.get_meta(Site.STYLES, {}) if selected_house != null else {}
	var contour := styles.has(Site.CONTOUR)
	var compound_roofs: bool = _tool == "roof" and _compound_supported(selected_house) \
		and not Site.compound_plan(selected_house).volumes.is_empty()
	var roof_owner := selected_house
	if compound_roofs:
		roof_owner = Site.compound_body(selected_house, _compound_selected)
		if roof_owner == null:
			_compound_selected = 0
			roof_owner = selected_house
	if _tool == "house":
		if selected_house != null:
			values.clear()
			_tool_dock.set_target("Выбранный дом", str(selected_house.name))
		else:
			_tool_dock.set_target("Новый корпус", selected_name)
	var roof_forms := _tool == "roof" and selected_house != null and not contour
	if _tool == "roof_details" and (selected_house == null or not contour): values.clear()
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
			_tool_dock.set_target(name, "Комната %d · %s" % [_room_finish_target.owner + 1, Rooms.level_label(_room_level)])
	if _room_props != null and _tool in ROOM_PLACEMENT_TOOLS:
		var item := _selected_room_item(Rooms.read(_room_props))
		if not item.is_empty():
			selected_variant = int(item.variant)
			if item.has("asset"):
				var card := parts.find_custom(func(entry: Dictionary): return entry.previewPath == item.asset)
				selected_variant = CARDS[_tool].size() + card if card >= 0 else -1
	if _tool == "roof_details": selected_variant = Site.roof_color_index(styles)
	if _tool == "window": selected_variant = 0
	if _tool == "door": selected_variant = -1
	if _tool in ["decor", "house"]:
		selected_variant = int(_choices.get(_tool, 2 if _tool == "house" else 0))
	if _tool == "house" and not _house_variant.is_empty(): selected_variant = -1
	if _tool == "decor" and _decor_mount() != null and _decor_draft.is_empty(): selected_variant = _decor_variant(_decor_mount())
	var wall := _facade_selection.get("wall") as Node3D
	if is_instance_valid(wall) and wall.is_inside_tree():
		var side: float = _facade_selection.side
		var floor := int(wall.get_meta(Facade.Plot.LEVEL_META, 0)) + 1
		var facade_name := str(wall.get_parent().name)
		var facade_detail := "%s · этаж %d" % [facade_name, floor]
		_tool_dock.set_target(name, "%s · %s" % [facade_detail, "снаружи" if side > 0.0 else "изнутри"])
		if _tool in ["window", "door"]:
			var door := _tool == "door"
			var kind := Site.Plot.WALL_DOOR if door else Site.Plot.WALL_WINDOW
			var existing := Site.Plot.placed_opening_kind(wall) == kind
			var opening := ("Выбранная дверь" if existing else "Новая дверь") if door else ("Выбранное окно" if existing else "Новое окно")
			_tool_dock.set_target(opening, facade_detail)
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
	if _tool == "roof" and selected_house != null and contour and styles.get(Site.HOUSE_PHASE, -1) != Site.HousePhase.FLOOR and not Site.roof_waits_for_upper_walls(styles):
		var roof_styles: Dictionary = roof_owner.get_meta(Site.STYLES)
		_contour_roof_shape_gallery(roof_owner, roof_styles, selected_house if compound_roofs else null)
	if _tool in ["road", "road_points"] and index >= 0 and plan.regions[index].kind == "road":
		selected_variant = _site.road_style(plan.regions[index])
		if _tool == "road_points": selected_variant %= Site.ROAD_SURFACES.size()
	if not values.is_empty():
		if _tool in ROAD_TOOLS or _tool == "wall_road":
			_tool_dock.add_variant_section("Покрытие")
		elif _tool == "roof_details":
			_tool_dock.add_variant_section("Цвет кровли")
		elif not parts.is_empty() and library_start > 0:
			_tool_dock.add_variant_section("Встроенные варианты")
	for variant in values.size():
		if variant == library_start: _tool_dock.add_variant_section("Из «Ассетов»")
		var icon: String = TOOLS[_tool][1]
		var card := _gallery_card(values[variant], icon, variant == selected_variant, _choose.bind(variant))
		var swatches: Array = {"wall": Facade.FINISH_COLORS, "roof_details": Site.ROOF_COLORS, "door": Site.DOOR_COLORS,
			"floor": Rooms.FLOOR_COLORS, "ceiling": Rooms.CEILING_COLORS,
			"room_finish": [Rooms.DEFAULT_WALL_COLOR] + Facade.FINISH_COLORS}.get(_tool, [])
		if variant < swatches.size(): _card_texture(card, _card_swatch(swatches[variant]))
		if _tool in ROAD_TOOLS or _tool in ["wall_road", "road_points"]:
			var material := Site.Plot.road_surface_material(Site.ROAD_SURFACES[variant % Site.ROAD_SURFACES.size()], 1.0)
			_card_texture(card, material.albedo_texture if material.albedo_texture != null else _card_swatch(material.albedo_color))
		elif _tool in ["window", "door"] and variant < first_material:
			var kind := _tool
			_preview_model_card(card, "facade-detail:%s:%d" % [kind, variant], _opening_gallery_model.bind(kind, variant))
		elif _tool == "bridge":
			var style: String = Site.BRIDGE_STYLES[variant]
			_preview_model_card(card, "bridge:" + style, _bridge_gallery_model.bind(style))
		elif _tool == "roof_details":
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
				card.tooltip_text += "\nПовтор рисунка по умолчанию %.2f м" % material.repeat_m
		var entry := _library_part(variant)
		if not entry.is_empty():
			var size: Vector3 = entry.bounds.size
			card.tooltip_text += "\nИз «Ассетов» · %.2f × %.2f м" % [size.x, size.y]
			var preview_path: String = entry.previewPath
			_preview_asset_card(card, preview_path)
			if _tool in ["window", "door"]: card.tooltip_text += "\nРазмер проёма подстраивается под модель."
		if _tool == "room_finish": card.disabled = _room_finish_target.is_empty()
		if _tool == "road_points": card.disabled = index < 0 or plan.regions[index].kind != "road"
	if _tool == "house" and selected_house == null: _house_variant_cards()
	if _tool in ["window", "door"] and is_instance_valid(wall) and wall.is_inside_tree(): _opening_fields(wall)
	if _tool == "road_points" and index >= 0 and plan.regions[index].kind == "road":
		_tool_dock.actions.text = "Действия с береговой улицей" if selected_canal != null else "Действия с дорогой"
		_tool_dock.add_action("Оформить вдоль дороги", _open_roadside_tool.bind(1))
		if selected_canal == null:
			_tool_dock.add_action("Подпорная стена у дороги", _start_retaining_at_road.bind(plan.regions[index]))
		if selected_canal != null: _canal_street_width_cards(plan, selected_canal)
		else: _road_width_card(plan.regions[index])
		_road_point_cards(plan, plan.regions[index])
		_road_curb_card(plan.regions[index])
		if plan.regions[index].get("closed_loop", false): _ring_entry_curb_cards(plan.regions[index])
	if _tool == "bridge":
		var legacy := is_instance_valid(_bridge_rail_target) and not _bridge_rail_target.has_meta(Site.Plot.BRIDGE_PROFILE_META)
		if not legacy:
			var pier_mode := CheckBox.new()
			pier_mode.name = "BridgePierMode"
			pier_mode.text = "Причал"
			pier_mode.tooltip_text = "Первый щелчок на берегу или у дороги, второй — по морю."
			pier_mode.set_pressed_no_signal(_bridge_is_pier)
			pier_mode.disabled = is_instance_valid(_bridge_rail_target)
			pier_mode.toggled.connect(_bridge_pier_mode_changed)
			if _bridge_offer.is_empty(): _cards.add_child(pier_mode)
			else: pier_mode.free()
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
		if not _bridge_offer.is_empty():
			var locked: bool = _bridge_offer.get("locked", false)
			if locked:
				var apply := _button("Построить мост · Enter", "WorkshopPrimaryButton", "CheckBox")
				apply.name = "BuildOfferedBridge"
				apply.pressed.connect(_bridge_click)
				_cards.add_child(apply)
				var choose_end := _button("Выбрать другой въезд", "WorkshopSegmentButton")
				choose_end.name = "ChooseBridgeEnd"
				choose_end.pressed.connect(_choose_offered_bridge_end)
				_cards.add_child(choose_end)
			var cancel := _button("К дороге · Esc", "WorkshopSegmentButton")
			cancel.pressed.connect(_cancel_road_bridge)
			_cards.add_child(cancel)
		if is_instance_valid(_bridge_rail_target) and _bridge_rail_target.has_meta(Site.Plot.BRIDGE_PROFILE_META):
			var apply := _button("Применить профиль", "WorkshopCardButton", "Curve3D")
			apply.pressed.connect(_commit_bridge_profile)
			_cards.add_child(apply)
	if _tool in CONTOUR_TOOLS: _contour_cards()
	if _tool in ["window", "door", "lot_fence", "open_contour", "wall"]:
		var title := "Своя секция из Blender…" if _tool in ["lot_fence", "open_contour", "wall"] else "Свой ассет из Blender…"
		var author := _button(title, "WorkshopDisclosureButton", "PackedScene")
		author.name = "OpenFacadeAssetAuthoring"
		author.pressed.connect(_open_facade_asset_authoring)
		_variant_cards.add_child(author)
	if _tool == "wall" and Facade.wall_module(wall) != null:
		var restore := _button("Вернуть обычную стену", "WorkshopCardButton", "UndoRedo")
		restore.name = "RestoreWallModule"
		restore.pressed.connect(_apply_wall_module.bind(wall, {}))
		_cards.add_child(restore)
	if _room_props != null: _room_tool_controls(lowest_level)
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
	if _tool == "stairs": _stair_route_cards()
	if _tool == "retaining_wall": _retaining_path_cards()
	if _tool == "lot_fence":
		var gate := _choice_card("Оформление входа", ["Столбы", "Открытые ворота", "Каменный портал"],
			int(_choices.get("lot_gate", 0)))
		gate.name = "LotGateStyle"
		gate.fit_to_longest_item = false
		gate.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		gate.item_selected.connect(func(index: int): _choices.lot_gate = index)
		var apply_fence := _button("Применить ограду", "WorkshopPrimaryButton", "CheckBox")
		apply_fence.name = "ApplyLotFence"
		apply_fence.disabled = selected_lot.is_empty()
		apply_fence.pressed.connect(_apply_selected_lot_fence)
		_cards.add_child(apply_fence)
	if _tool == "roadside": _roadside_cards()
	if _tool == "water_level": _water_level_cards()
	if _tool == "house" and selected_house != null:
		_house_edit_cards(selected_house)
	elif _tool in ["lot", "quarter", "house"] and selected_variant == 2 and not _lot_uses_corners():
		_size_cards()
	if _tool == "facade_trim" and selected_house != null: _facade_trim_cards(selected_house, styles)
	if _tool == "house_compound" and selected_house != null: _compound_cards(selected_house)
	if _tool == "apron" and selected_house != null:
		_house_apron_card(selected_house, not selected_house.has_meta(Rooms.SHELL_META))
	if _tool == "approach" and selected_house != null: _porch_cards(selected_house)
	if _tool == "balcony" and is_instance_valid(wall) and wall.is_inside_tree(): _balcony_cards(wall)
	if _tool == "wall": _yard_wall_cards(wall)
	if _tool == "wall":
		_round_part_cards(wall)
	if _tool in ["window", "door"]:
		_tool_dock.actions.text = "Подготовить стену"
		_tool_dock.add_action("Закончить разрез" if _splitting_wall else "Разделить стену для проёмов", _toggle_opening_wall_split)
	if _tool == "wall" and selected_house != null and not contour and int(styles.get("wing_side", 0)) == 0:
		var corners := _button("Перетащить углы старого корпуса", "WorkshopCardButton")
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
		if contour and Site.roof_waits_for_upper_walls(styles):
			var continue_walls := _button("К наружным стенам второго этажа", "WorkshopPrimaryButton")
			continue_walls.name = "ContinueUpperWalls"
			continue_walls.pressed.connect(func():
				_set_tool("house_levels")
				_set_upper_floor_mode(false))
			_cards.add_child(continue_walls)
		elif styles.get(Site.HOUSE_PHASE, Site.HousePhase.ROOF) != Site.HousePhase.ROOF:
			if styles.get(Site.HOUSE_PHASE) == Site.HousePhase.WALLS:
				var add_roof := _button("Добавить крышу", "WorkshopPrimaryButton", "Add")
				add_roof.name = "AddHouseRoof"
				add_roof.pressed.connect(_advance_house_phase.bind(Site.HousePhase.ROOF))
				_cards.add_child(add_roof)
		elif contour:
			if compound_roofs: _compound_roof_cards(selected_house, roof_owner)
			var roof_styles: Dictionary = roof_owner.get_meta(Site.STYLES)
			_contour_roof_dimensions_cards(roof_owner, roof_styles.get(Site.CONTOUR_ROOF, {}),
				selected_house if compound_roofs else null)
			if roof_owner == selected_house: _contour_main_roof_cards(selected_house, styles)
		else:
			_roof_size_cards(selected_house)
	if _tool == "roof_details" and selected_house != null:
		if contour: _contour_roof_details_cards(selected_house, styles)
		else: _legacy_roof_details_cards(selected_house, styles)
	if _tool == "stairs": _selected_turn_stair()
	if _tool == "retaining_wall" and not _retaining_road.is_empty():
		var free := _button("Размещать свободно", "WorkshopSegmentButton")
		free.pressed.connect(_set_tool.bind("retaining_wall"))
		_cards.add_child(free)
	if _tool in TERRACE_TOOLS and is_instance_valid(_terrace_selected) and _terrace_selected.is_inside_tree():
		var update := _button("Обновить по рельефу", "WorkshopCardButton", "Reload")
		update.pressed.connect(_rebuild_terrace)
		_cards.add_child(update)
		if _tool == "retaining_wall" and not _choices.get("free_retaining_wall", false):
			var street := _button("Продолжить улицей", "WorkshopSegmentButton", "Path3D")
			street.pressed.connect(_preview_road_along_wall.bind(_terrace_selected))
			_cards.add_child(street)
	_quarter_actions.visible = _tool == "quarter"
	if _tool == "quarter": _refresh_quarter_controls()
	_refresh_road_geometry()


func _toggle_opening_wall_split() -> void:
	_splitting_wall = not _splitting_wall
	_moving_opening = false
	_opening_move_hit.clear()
	_facade_selection.clear()
	_window_draft.clear()
	_refresh_cards()
	_message("Поставьте точку разделения стены · Esc отменяет." if _splitting_wall else INSTRUCTIONS[_tool])
	_plugin.update_overlays()


func _sync_card_gallery() -> void:
	_cards.visible = _cards.get_child_count() > 0
	var has_parameters := _cards.visible or _window_controls.visible or _road_geometry.visible or _quarter_actions.visible
	var prefer_roof_variants := _tool == "roof" and _cards.find_child("CompoundRoofBody", true, false) == null
	_tool_dock.refresh_sections(_tool, has_parameters, prefer_roof_variants)


func _gallery_card(title: String, icon: String, chosen: bool, action: Callable, group: ButtonGroup = null) -> Button:
	var card := _button(title, "WorkshopVariantButton", icon)
	card.tooltip_text = title
	card.toggle_mode = true
	card.button_group = group if group != null else _gallery_group
	card.set_pressed_no_signal(chosen)
	card.pressed.connect(action)
	_tool_dock.add_variant_card(card)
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
	_tool_dock.set_preview(card, texture)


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
	_tool_dock.reserve_preview(card)
	var receivers: Array = _card_buttons.get_or_add(key, [])
	receivers.append(weakref(card))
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
	for receiver: WeakRef in _card_buttons.get(key, []):
		var card := receiver.get_ref() as Button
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


func _contour_roof_shape_gallery(house: Node3D, styles: Dictionary, compound: Node3D = null) -> void:
	var profile: Dictionary = styles.get(Site.CONTOUR_ROOF, {})
	var selected := int(profile.get("form", Site.Plot.ContourRoof.FLAT))
	var color := Site.roof_color_index(styles)
	var texture := Site.contour_roof_texture(styles)
	var group := ButtonGroup.new()
	var rounded := Site.contour_uses_rounded_roof(styles)
	_tool_dock.add_variant_section("Форма крыши")
	var forms := [Site.Layout.ROOF_FLAT, Site.Layout.ROOF_GABLE, Site.Layout.ROOF_HIP]
	var titles := ["Плоская", "Двускатная", "Вальмовая"]
	var apply := _roof_profile_action(house, compound)
	for index in forms.size():
		var card := _gallery_card(titles[index], "MeshInstance3D", index == selected, func():
			var next := profile.merged({"form": index}, true)
			if index != Site.Plot.ContourRoof.FLAT: next.erase(Site.ROOF_LANDING)
			apply.call(next, "Изменить форму крыши"), group)
		card.name = "ContourRoofShape%d" % index
		card.disabled = rounded and index == Site.Plot.ContourRoof.HIPPED
		if card.disabled: card.tooltip_text = "Скруглённый контур поддерживает плоскую и двускатную крышу."
		var key := "roof:%d:%d:%d" % [forms[index], color, texture]
		_preview_model_card(card, key, _roof_gallery_model.bind(forms[index], color, texture))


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
	if not door:
		options.top_shape = variant
		options.grid = 1 if variant == 0 else 2
		options.sill = true
		options.bottom = 0.32
	var span := float(options.width) + 0.55
	var height := float(options.bottom + options.height) + 0.23
	options.center = span * 0.5
	var surface := func(point: Vector2) -> Vector3: return Vector3(point.x, 0.0, point.y)
	var sample := Site.Plot.make_wall(Vector2.ZERO, Vector2(span, 0), opening, surface,
		1.0, 0.0, false, [], options, Color("e1c9a2"), 0, Site.Plot.WALL_DEPTH_M, null, 1.0, height)
	if sample == null: return null
	if door:
		Site.Plot.set_initial_finish(sample, Site.Plot.wall_finish(Site.DOOR_COLORS[variant], 0, 1.0), Site.Plot.FINISH_DOOR)
	sample.rotation.y = deg_to_rad(30.0)
	return sample


func _road_width_card(road: Dictionary) -> void:
	var group := VBoxContainer.new()
	var label := Label.new()
	var bank := _canal_bank_street(road.id)
	label.text = "Ширина береговой улицы" if bank else "Ширина"
	group.add_child(label)
	var select := OptionButton.new()
	select.name = "RoadWidth"
	select.add_item("3 м")
	select.add_item("6 м")
	var width_m: float = road.parameters.width_m
	select.select(0 if is_equal_approx(width_m, 3.0) else (1 if is_equal_approx(width_m, 6.0) else -1))
	if select.selected < 0:
		select.tooltip_text = "Текущая ширина %.2f м" % width_m
	select.disabled = bank
	if select.disabled: select.tooltip_text = "Ширина береговой улицы определяется профилем канала."
	select.item_selected.connect(func(index: int): _change_road_profile(road.id, index, "width"))
	group.add_child(select)
	_cards.add_child(group)


func _canal_street_width_cards(plan: Resource, canal: Path3D) -> void:
	var ids: PackedStringArray = canal.get_node("Берега").bank_road_ids
	for side in ids.size():
		var id := ids[side]
		var index: int = plan.index_of(id)
		if index < 0: continue
		var current: float = plan.regions[index].parameters.width_m
		var caption := "Ширина улицы " + _canal_street_label(side)
		var width := _numeric_card(caption, _canal_street_widths.get(id, current), 1.5, 16.0, 0.05, "м")
		width.name = "CanalStreetWidth_" + id
		width.tooltip_text = "Та же метка показана на берегу в 3D."
		width.mouse_entered.connect(_focus_canal_street.bind(id))
		width.get_line_edit().focus_entered.connect(_focus_canal_street.bind(id))
		width.value_changed.connect(func(value: float):
			if is_equal_approx(value, current): _canal_street_widths.erase(id)
			else: _canal_street_widths[id] = value
			_focus_canal_street(id)
			_canal_feedback = {}
			_queue_road_drag_preview()
			_plugin.update_overlays())
	var apply := _button("Применить ширину улиц", "WorkshopSegmentButton", "CheckBox")
	apply.name = "ApplyCanalStreetWidths"
	apply.pressed.connect(_apply_canal_street_widths)
	_cards.add_child(apply)


func _canal_street_label(side: int) -> String:
	return "А" if side == 0 else "Б"


func _focus_canal_street(id: String) -> void:
	_canal_street_focus = id
	_plugin.update_overlays()


func _apply_canal_street_widths() -> void:
	if _canal_street_widths.is_empty() or not _road_drag.is_empty(): return
	var canal := _editable_canal(_selected)
	if canal == null: return
	var guide := _canal_guide(_site.read_plan(), canal)
	var staged := _stage_canal_axis(canal, guide.points_m, PackedFloat32Array(), _canal_street_widths)
	if staged.has("error"):
		_canal_feedback = staged
		_message(staged.error)
	else:
		_commit_road_plan("Изменить ширину береговых улиц", staged.plan, staged.roads, staged.changes, staged.patch)
		_canal_street_widths = {}
		_canal_feedback = {}
		_canal_preview_timer.stop()
		_refresh_cards()
		_message("Береговые улицы и стыки обновлены.")
	_plugin.update_overlays()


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
		_canal_feedback = {}
		if canal != null: _queue_road_drag_preview()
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
	_canal_feedback = {}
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
	if _corner_index >= points.size(): return
	var stage := _stage_canal_axis(canal, points, _canal_gaps(guide, value))
	if stage.has("error"):
		_canal_feedback = stage
		_message(stage.error)
		_plugin.update_overlays()
		return
	_commit_road_plan("Изменить ширину канала", stage.plan, stage.roads, stage.changes, stage.patch)
	_road_width_preview = NAN
	_canal_feedback = {}
	_refresh_cards()
	_message("Русло и обе береговые улицы обновлены.")
	_plugin.update_overlays()


func _canal_gaps(guide: Dictionary, width: float) -> PackedFloat32Array:
	var gaps: PackedFloat32Array = guide.get("gap_profile_m", PackedFloat32Array()).duplicate()
	gaps.resize(guide.points_m.size())
	gaps[_corner_index] = width / Canal.WATER_WIDTH_FRACTION
	return gaps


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
	_road_geometry = VBoxContainer.new()
	_road_geometry.add_theme_constant_override("separation", 8)
	var controls := HFlowContainer.new()
	controls.add_theme_constant_override("h_separation", 8)
	_road_geometry.add_child(controls)
	_road_snap_button = _button("Привязка 90°", "WorkshopSegmentButton")
	_road_snap_button.name = "Snap90"
	_road_snap_button.toggle_mode = true
	_road_snap_button.toggled.connect(func(value: bool):
		_snap_right_angle = value
		_refresh_road_grade()
		_plugin.update_overlays())
	controls.add_child(_road_snap_button)
	_separate_button = _button("Отдельный отрезок", "WorkshopSegmentButton")
	_separate_button.name = "SeparateRoadSegment"
	_separate_button.toggle_mode = true
	_separate_button.tooltip_text = "Начните с конца улицы и выберите профиль нового отрезка."
	_separate_button.toggled.connect(func(value: bool):
		_separate_segment = value
		_refresh_join_info()
		_plugin.update_overlays())
	controls.add_child(_separate_button)
	_crossing_button = _button("Перекрёсток", "WorkshopSegmentButton")
	_crossing_button.name = "Crossroads"
	_crossing_button.toggle_mode = true
	_crossing_button.tooltip_text = "Добавьте ветку напротив существующего Т-стыка."
	_crossing_button.toggled.connect(func(_value: bool):
		_refresh_join_info()
		_message("Наведите на существующий Т-стык." if _crossing_button.button_pressed else INSTRUCTIONS.branch)
		_plugin.update_overlays())
	controls.add_child(_crossing_button)
	_parallel_controls = HFlowContainer.new()
	_parallel_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_parallel_controls.add_theme_constant_override("h_separation", 8)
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
	controls.add_child(_parallel_controls)
	_parallel_note = Label.new()
	_parallel_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_parallel_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_parallel_note.modulate = Color("ffb27a")
	_road_geometry.add_child(_parallel_note)
	_join_info = Label.new()
	_join_info.name = "RoadJoinInfo"
	_join_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_road_geometry.add_child(_join_info)
	_corner_label = Label.new()
	controls.add_child(_corner_label)
	_corner_mode = OptionButton.new()
	_corner_mode.name = "CornerMode"
	for title in ["Свободный", "Чёткий", "Скруглённый"]: _corner_mode.add_item(title)
	_corner_mode.item_selected.connect(_preview_corner_mode)
	controls.add_child(_corner_mode)
	_corner_radius = SpinBox.new()
	_corner_radius.name = "CornerRadius"
	_corner_radius.suffix = "м"
	_corner_radius.step = 0.05
	_corner_radius.value_changed.connect(func(value: float):
		_corner_preview = value
		_update_corner_button())
	controls.add_child(_corner_radius)
	_corner_apply = _button("Применить угол", "WorkshopSegmentButton")
	_corner_apply.name = "ApplyCorner"
	_corner_apply.pressed.connect(_apply_corner)
	controls.add_child(_corner_apply)
	_road_lift_toggle = CheckBox.new()
	_road_lift_toggle.name = "RaiseNextRoadPoint"
	_road_lift_toggle.text = "Поднять следующую точку"
	_road_lift_toggle.tooltip_text = "H · Подъём над землёй. Под полотном будет каменная кладка."
	_road_lift_toggle.toggled.connect(func(_raised: bool):
		_refresh_road_geometry()
		_plugin.update_overlays())
	controls.add_child(_road_lift_toggle)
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
	controls.add_child(_road_lift_value)
	_road_lift_apply = _button("Применить подъём", "WorkshopSegmentButton")
	_road_lift_apply.name = "ApplyRoadLift"
	_road_lift_apply.pressed.connect(_apply_road_lift)
	controls.add_child(_road_lift_apply)
	_road_span_toggle = CheckBox.new()
	_road_span_toggle.name = "StoneRoadSpan"
	_road_span_toggle.text = "Дорога через перепад"
	_road_span_toggle.tooltip_text = "Держит высоту между двумя сухими въездами. Опору можно выбрать ниже."
	_road_span_toggle.toggled.connect(func(_enabled: bool):
		_refresh_road_geometry()
		_plugin.update_overlays())
	controls.add_child(_road_span_toggle)
	_road_span_support = OptionButton.new()
	_road_span_support.name = "RoadSpanSupport"
	_road_span_support.add_item("Опора · Сплошная кладка")
	_road_span_support.add_item("Опора · Арка")
	_road_span_support.tooltip_text = "Кладка до земли или проём над перепадом."
	_road_span_support.item_selected.connect(func(_item: int):
		if _tool == "road_points":
			_change_road_structure()
		_refresh_road_geometry())
	controls.add_child(_road_span_support)
	_road_arch_count = SpinBox.new()
	_road_arch_count.name = "RoadArchCount"
	_road_arch_count.min_value = 1
	_road_arch_count.max_value = 8
	_road_arch_count.step = 1
	_road_arch_count.prefix = "Арки"
	_road_arch_count.tooltip_text = "Арки распределяются по пролёту. Между ними остаются каменные простенки."
	controls.add_child(_road_arch_count)
	_road_arch_count_apply = _button("Применить арки", "WorkshopSegmentButton")
	_road_arch_count_apply.name = "ApplyRoadArchCount"
	_road_arch_count_apply.pressed.connect(func():
		_change_road_structure()
		_refresh_road_geometry())
	controls.add_child(_road_arch_count_apply)
	_road_wall_finish = OptionButton.new()
	_road_wall_finish.name = "RoadWallFinish"
	_road_wall_finish.tooltip_text = "Текстура стен и свода под дорогой."
	for id in [2, 1, 6, 11, 5]:
		_road_wall_finish.add_item(Site.Plot.WALL_FINISHES[id].title, id)
	_road_wall_finish.item_selected.connect(func(_item: int):
		if _tool == "road_points": _change_road_structure())
	controls.add_child(_road_wall_finish)
	_road_arch_width = SpinBox.new()
	_road_arch_width.name = "RoadArchWidth"
	_road_arch_width.min_value = 1.5
	_road_arch_width.max_value = 14.0
	_road_arch_width.step = 0.1
	_road_arch_width.value = 5.0
	_road_arch_width.prefix = "Арка"
	_road_arch_width.suffix = "м"
	_road_arch_width.tooltip_text = "Ширина арки вдоль верхней дороги. Оставьте запас по бокам нижнего полотна."
	controls.add_child(_road_arch_width)
	_road_arch_apply = _button("Арка у точки", "WorkshopSegmentButton")
	_road_arch_apply.name = "ApplyRoadArch"
	_road_arch_apply.pressed.connect(_change_road_structure.bind(1))
	controls.add_child(_road_arch_apply)
	_road_arch_remove = _button("Убрать арку", "WorkshopSegmentButton")
	_road_arch_remove.pressed.connect(_change_road_structure.bind(-1))
	controls.add_child(_road_arch_remove)
	_grade_label = Label.new()
	_grade_label.name = "RoadGrade"
	_grade_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	_road_snap_button.visible = drawing
	_road_snap_button.set_pressed_no_signal(_snap_right_angle)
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
	var gate := {}
	if _pointer.is_finite() and _tool in ["road", "curve"]:
		gate = Levels.quay_gate(_site, _pointer)
		cursor = gate.get("point", cursor)
	var span := _tool == "curve" and _road_span_toggle.button_pressed
	var finish := _road_placement_finish(_pointer, cursor, span) if gate.is_empty() or span else {}
	if not finish.is_empty(): cursor = finish.point
	var append_point := cursor.is_finite() and points[-1].distance_to(cursor) >= 1.0
	var linked_extension := append_point and not finish.is_empty() and not _path_existing.is_empty()
	if linked_extension:
		points = _road_connection_points(cursor)
	elif append_point:
		points.append(cursor)
	if points.size() < 2: return {}
	var width := 6.0 if int(_choices.get(_tool, 0)) >= Site.ROAD_SURFACES.size() else 3.0
	var road := {"points_m": points, "parameters": {"width_m": width, "edge_m": 0.5}}
	if linked_extension:
		road.road_end_join = {"host": _path_existing, "end": int(not _path_reversed)}
	elif not _path_existing.is_empty():
		road.id = _path_existing
	if not linked_extension and _path_join.has("end"): road.road_end_join = _path_join
	if append_point and not finish.is_empty():
		road.road_finish_join = {"host": finish.host, "fraction": finish.fraction}
		if finish.has("error"): road.join_error = finish.error
	if span:
		road.road_structure = _road_span_structure()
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
	if linked_extension: radii = radii.slice(radii.size() - points.size())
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
		_road_support_error = ""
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
				var check_support := _tool in ["road", "curve"] and road.has("road_finish_join") \
					and not road.has("join_error") and _through_preview.is_empty()
				if (check_support or not _upper_crossings.is_empty()) and is_instance_valid(_crossing_timer):
					_crossing_timer.start()
	_parallel_apply.disabled = _path_points.size() < 2
	_parallel_note.visible = _tool == "parallel" and _parallel_layout.has("error")
	if _parallel_note.visible: _parallel_note.text = _parallel_layout.error
	_show_road_grade()


func _show_road_grade() -> void:
	_grade_label.visible = not _grade.is_empty()
	var crossings: PackedVector2Array = _grade.get("water", PackedVector2Array())
	var last := _road_bridge_end()
	if _path_points.is_empty() or _road_bridge_offer.get("from") != _path_points[-1] \
			or (_tool == "curve" and _road_span_toggle.button_pressed):
		_road_bridge_offer.clear()
	if last.is_finite(): _road_bridge_offer = {"from": _path_points[-1], "to": last}
	_try_bridge_button.visible = not _road_bridge_offer.is_empty() and _tool in ["road", "curve", "branch"]
	if _grade.is_empty():
		if _tool == "road": _road_geometry.hide()
		return
	_road_geometry.show()
	var warning: bool = _grade.gaps or not _grade.warnings.is_empty() or not _road_support_error.is_empty() \
		or _road_passage.has("error") or _through_preview.has("error")
	_grade_label.modulate = Color("ffb27a") if warning else Color.WHITE
	var detail := "Уклон до %.0f%% на %.1f м" % [_grade.max_percent, _grade.window] if _grade.max_percent >= 0.0 else "Уклон недоступен"
	if not crossings.is_empty():
		detail += " · дорога пересекает воду"
	elif _grade.gaps:
		detail += " · есть разрыв сухой опоры"
	elif not _grade.warnings.is_empty():
		detail += " · ориентир %.0f%% · проверьте въезд" % _grade.limit
	if not _road_support_error.is_empty(): detail = _road_support_error
	if not _through_preview.is_empty(): detail += " · " + _through_preview.get("error", "Перекрёсток")
	if not _road_passage.is_empty(): detail += " · " + _road_passage_label(_road_passage)
	elif not _upper_crossings.is_empty(): detail += " · Пролёт над дорогой"
	_grade_label.text = detail
	_grade_label.tooltip_text = detail


func _try_road_bridge() -> void:
	if not _try_bridge_button.visible or _road_bridge_offer.is_empty(): return
	var last: Vector2 = _road_bridge_offer.to
	var source := Site.Plan.read(_site.map)
	var first := _path_points[-1]
	var approach := {}
	if _path_points.size() > maxi(1, _selected_path_size()):
		var land := _confirmed_road_path()
		approach = _stage_road(land.points, _path_existing, _path_join, false, land.radii, {}, land.lifts, land.structure)
		if approach.has("error"):
			_message("Не готов подъезд к мосту. " + approach.error)
			return
	var regions: Array = approach.plan.regions if not approach.is_empty() else (source.regions if source != null else [])
	var road_id: String = _path_join.get("host", "") if _path_existing.is_empty() else _path_existing
	if not approach.is_empty(): road_id = "" if approach.crossing else approach.id
	var start := Grade.bridge_anchor(regions, first, road_id)
	if start.link.is_empty() and not _site.crossing_floor(start.point).is_finite():
		_free_bridge_approach(approach)
		_message("Для начала моста поставьте первую точку на дорогу или на сухой берег.")
		return
	var draft := {"tool": _tool, "points": _path_points.duplicate(), "join": _path_join.duplicate(true),
		"radii": _path_radii.duplicate(), "lifts": _path_lifts.duplicate(), "pointer": _pointer,
		"existing": _path_existing, "reversed": _path_reversed, "selected": _selected,
		"lift_enabled": _road_lift_toggle.button_pressed, "lift_value": _road_lift_value.value,
		"wall_finish": _road_wall_finish.selected, "cursor": _surface_cursor.duplicate(),
		"water": _road_bridge_offer.duplicate(), "source": source, "approach": approach, "locked": false}
	_set_tool("bridge")
	_bridge_offer = draft
	_bridge_start = start
	_update_bridge_pointer(last)
	if _bridge_preview.has("stations") and not _bridge_preview.has("error"):
		_bridge_offer.locked = true
		_message("Проверьте пролёт. Enter строит, Esc возвращает к дороге.")
	_refresh_cards()
	_plugin.update_overlays()


func _road_bridge_end() -> Vector2:
	if _tool not in ["road", "curve", "branch"] or _path_points.is_empty(): return Vector2.INF
	if not _pointer.is_finite() or (_tool == "curve" and _road_span_toggle.button_pressed): return Vector2.INF
	var points: PackedVector2Array = _grade_road.get("points_m", PackedVector2Array())
	if points.is_empty() or points[-1].distance_to(_path_points[-1]) < 1.0: return Vector2.INF
	var first := _path_points[-1]
	var last := points[-1]
	for point: Vector2 in _grade.get("water", PackedVector2Array()):
		if Geometry2D.get_closest_point_to_segment(point, first, last).distance_to(point) <= 0.5:
			return last
	return Vector2.INF


func _free_bridge_approach(approach: Dictionary) -> void:
	for change: Dictionary in approach.get("changes", []):
		if is_instance_valid(change.added): change.added.free()


func _choose_offered_bridge_end() -> void:
	_bridge_offer.locked = false
	_refresh_cards()
	_message(_bridge_end_prompt())


func _cancel_road_bridge() -> void:
	var draft := _bridge_offer.duplicate()
	_set_tool(draft.tool)
	_selected = draft.selected
	_path_points = draft.points
	_path_join = draft.join
	_path_radii = draft.radii
	_path_lifts = draft.lifts
	_pointer = draft.pointer
	_path_existing = draft.existing
	_path_reversed = draft.reversed
	_road_lift_toggle.set_pressed_no_signal(draft.lift_enabled)
	_road_lift_value.set_value_no_signal(draft.lift_value)
	_road_wall_finish.select(draft.wall_finish)
	_surface_cursor = draft.cursor
	_road_bridge_offer = draft.water
	_refresh_cards()
	_road_grid_anchor()
	_message("Черновик дороги восстановлен. Enter применяет, Esc отменяет.")
	_plugin.update_overlays()


func _check_road_draft() -> void:
	if _grade_road.is_empty() or _road_passage_plan == null: return
	var road := _grade_road
	var support_only := _upper_crossings.is_empty()
	var join: Dictionary = road.get("road_end_join", {})
	var finish: Dictionary = road.get("road_finish_join", {})
	var built := _site.make_road(_next_id(_road_passage_plan, "road"), road.points_m, int(_choices.get(_tool, 0)), join,
		Site.Math.road_radii(road), _road_link_host(_road_passage_plan, join), false, finish,
		road.get("road_lift_m", PackedFloat32Array()), road.get("road_structure", {}),
		_road_link_host(_road_passage_plan, finish), false, 0.0, PackedFloat32Array(), support_only)
	if support_only:
		_road_support_error = built.get("error", "")
		_road_grid_anchor()
	elif built.has("error"):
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
	_status.tooltip_text = text


func _choose(variant: int) -> void:
	if _tool == "house": _house_variant.clear()
	var previous := int(_choices.get(_tool, 0))
	_choices[_tool] = variant
	if _tool == "lot":
		_clear_lot_corners()
		_lot_preview.clear()
		_refresh_cards()
		_message(_lot_hint())
		_plugin.update_overlays()
		return
	if _tool == "traversal":
		_refresh_cards()
		return
	if _tool in TERRACE_TOOLS:
		if _tool == "stairs" and _choices.get("stair_route", false):
			_refresh_stair_route()
			return
		if _tool == "retaining_wall" and _choices.get("free_retaining_wall", false):
			_refresh_retaining_path(_terrace_preview.get("closed", false))
			return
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
	if _tool == "roof_details" and not _selected.is_empty():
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
	if (_rampart_gate_preview.get("dirty", false) and event is InputEventKey and event.pressed
			and not event.echo and event.keycode == KEY_ESCAPE):
		_refresh_cards()
		_message("Примерка ворот отменена.")
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "roof" and not _dormer_target.is_empty(): return _dormer_input(camera, event)
	if _tool == "map_passage" and not is_instance_valid(_plugin._compact_map_panel):
		return _map_link_input(camera, event)
	if _tool in ["map_passage", "new_map"]: return EditorPlugin.AFTER_GUI_INPUT_PASS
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
	if _tool == "rampart": return _free_rampart_input(camera, event)
	if _tool == "traversal": return _traversal_input(camera, event)
	if _tool == "river" and _pick_river_point_handle(camera, event): return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "river" and _river_section_input(camera, event): return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "house" and _house_moving: return _house_move_input(camera, event)
	if _tool == "room_wall": return _room_wall_input(camera, event)
	if _tool == "room_split" and event is InputEventKey and event.pressed and event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]:
		_room_first = Vector2.INF
		_room_split_preview.clear()
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _tool in CONTOUR_TOOLS: return _contour_input(camera, event)
	if _tool == "level":
		_camera = camera
		return _level_input(camera, event)
	if _tool == "wall" and _drawing_yard_wall:
		return _yard_wall_input(camera, event)
	if _tool == "wall" and _wall_move_input(camera, event):
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "stairs":
		if _choices.get("stair_route", false): return _stair_route_input(camera, event)
		if _stair_edit_input(camera, event): return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "retaining_wall" and _choices.get("free_retaining_wall", false):
		return _retaining_path_input(camera, event)
	if _tool == "road_points":
		if event is InputEventKey and event.keycode == KEY_ESCAPE and event.echo:
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if not _road_drag.is_empty() and event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE or (event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]):
				_cancel_road_drag()
				return EditorPlugin.AFTER_GUI_INPUT_STOP
		if not _canal_street_widths.is_empty() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_canal_street_widths = {}
			_canal_feedback = {}
			_canal_preview_timer.stop()
			_refresh_cards()
			_message("Правка ширины улиц отменена.")
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if (is_finite(_corner_preview) or is_finite(_road_width_preview)) \
				and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_corner_preview = NAN
			_road_width_preview = NAN
			_canal_feedback = {}
			_refresh_cards()
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event is InputEventMouse:
			if event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
				if not _road_drag.is_empty(): _cancel_road_drag()
				return EditorPlugin.AFTER_GUI_INPUT_PASS
			_camera = camera
			return _road_point_input(camera, event)
	if event is InputEventKey and event.pressed and not event.echo:
		if _lot_draws_outline():
			if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not _lot_outline_draft.is_empty():
				_commit_lot_outline()
				return EditorPlugin.AFTER_GUI_INPUT_STOP
			if event.keycode in [KEY_BACKSPACE, KEY_ESCAPE] and not _lot_outline_draft.is_empty():
				if event.keycode == KEY_ESCAPE: _lot_outline_draft.clear()
				else: _lot_outline_draft.remove_at(_lot_outline_draft.size() - 1)
				_message(_lot_hint())
				_plugin.update_overlays()
				return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "curve" and _road_lift_toggle.visible and event.physical_keycode == KEY_H \
				and not event.is_command_or_control_pressed() and not event.alt_pressed:
			_road_lift_toggle.button_pressed = not _road_lift_toggle.button_pressed
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "dirt_lane" and not event.is_command_or_control_pressed() and not event.alt_pressed:
			if event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
				_commit_dirt_lane()
				return EditorPlugin.AFTER_GUI_INPUT_STOP
			if event.keycode == KEY_BACKSPACE and not _path_points.is_empty():
				_path_points.remove_at(_path_points.size() - 1)
				_refresh_cards()
				_plugin.update_overlays()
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
		if _tool == "roadside" and event.keycode == KEY_BACKSPACE and _drawing_free_row():
			var points: PackedVector2Array = _row_settings.path_m
			points.resize(points.size() - 1)
			if points.is_empty(): _clear_roadside_row()
			else:
				_row_settings.path_m = points
				_preview_roadside()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "bridge" and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and is_instance_valid(_bridge_rail_target):
			if _bridge_rail_target.has_meta(Site.Plot.BRIDGE_PROFILE_META): _commit_bridge_profile()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _tool == "bridge" and _bridge_offer.get("locked", false):
			_bridge_click()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "river" and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _path_points.size() >= 2:
			_commit_river(false)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "river" and event.keycode == KEY_BACKSPACE and _river_id.is_empty() and not _path_points.is_empty():
			var levels: Dictionary = _river_settings.get("point_levels", {})
			levels.erase(_path_points.size() - 1)
			for key in ["point_widths", "point_depths", "point_shores"]:
				if _river_settings.has(key): _river_settings[key].erase(_path_points.size() - 1)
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
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _tool == "lot_fence":
			_apply_selected_lot_fence()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _tool == "quarter":
			_commit_quarter()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _tool == "parallel" and _path_points.size() >= 2:
			_build_parallel()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _tool in ["curve", "branch"] and _path_points.size() >= 2:
			if not _path_existing.is_empty() and _path_points.size() == _selected_path_size():
				_message("Добавьте точку для продолжения дороги.")
				return EditorPlugin.AFTER_GUI_INPUT_STOP
			var land := _confirmed_road_path()
			_build_road(land.points, _path_existing, _path_join, false, land.radii, {}, land.lifts, land.structure)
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
	if _tool == "room_passage" and not _room_passage_wall.is_empty() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_room_passage_wall.clear()
		_room_passage_hover.clear()
		_room_passage_draft.clear()
		_refresh_cards()
		_message(INSTRUCTIONS[_tool])
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "room_stair" and _room_stair_start.is_finite() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_room_stair_start = Vector2.INF
		_room_stair_turn = Vector2.INF
		_sync_construction_view()
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool in ["room_contour", "room_platform", "room_opening"] and event is InputEventKey and event.pressed and not event.echo:
		if _tool == "room_opening" and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not _room_draft.is_empty():
			_apply_floor_opening(_room_draft)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode == KEY_BACKSPACE and not _room_draft.is_empty():
			_room_draft.remove_at(_room_draft.size() - 1)
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode == KEY_ESCAPE and not _room_draft.is_empty():
			_room_draft.clear()
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if event.echo: return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "house_compound" and (_compound_corner.is_finite() or not _compound_start.is_empty()):
			_clear_compound_draft()
			_message(INSTRUCTIONS.house_compound)
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "roadside" and not _row_settings.is_empty():
			_cancel_roadside()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "lot_fence":
			_open_lot_boundary(LotEdit.POINTS)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "lot" and not _lot_edit.is_empty():
			_cancel_lot_edit()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "lot" and _lot_corner.is_finite():
			_clear_lot_corners()
			_message(_lot_hint())
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if not _bridge_offer.is_empty():
			_cancel_road_bridge()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _splitting_wall or _editing_house_corners:
			_splitting_wall = false
			_editing_house_corners = false
			_refresh_cards()
			_message(INSTRUCTIONS[_tool])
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
		elif _mode == 0:
			_set_tool("curve" if (_tool in ROAD_TOOLS or _tool == "dirt_lane") and _tool != "curve" else "select")
		else:
			close()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not (event is InputEventMouseMotion or event is InputEventMouseButton) or event.alt_pressed:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is InputEventMouseButton and (event.button_index != MOUSE_BUTTON_LEFT
			or (not event.pressed and _lot_edit_drag.is_empty() and not (_lot_uses_corners() and _lot_press.is_finite()))):
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	_camera = camera
	if _lot_draws_outline() and _lot_outline_draft.size() >= 3 and _plain_point_click(event) \
			and _loop_start_hit(camera, event.position, _lot_control_position(_lot_outline_draft[0])):
		_commit_lot_outline()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "roadside" and _drawing_free_row() and _row_settings.path_m.size() >= 3 and _plain_point_click(event) \
			and _loop_start_hit(camera, event.position, _lot_control_position(_row_settings.path_m[0])):
		_row_settings.closed = true
		_commit_roadside()
		if _row_settings.id.is_empty(): _row_settings.closed = false
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	var ray := camera.project_ray_origin(event.position)
	var direction := camera.project_ray_normal(event.position)
	if _tool == "house_compound": return _compound_input(event, ray, direction, camera.far)
	if _tool == "select_inside":
		if _site == null: return EditorPlugin.AFTER_GUI_INPUT_PASS
		if event is InputEventMouseMotion: return EditorPlugin.AFTER_GUI_INPUT_PASS
		var hit := Facade.pick(_site.props, Site.HOUSE, ray, direction, camera.far)
		if not hit.is_empty():
			var house := (hit.wall as Node3D).get_parent() as Node3D
			if house != null:
				_selected = str(house.get_meta(Site.HOUSE))
				if house.has_meta(Rooms.SHELL_META) or house.has_node(NodePath(Rooms.ENTRY)):
					_open_house_interior()
				else:
					_message("У этого дома пока нет комнат. Подключите их в действиях с домом.")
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
		var level := _house_level if _house_section else -1
		_facade_hover = Facade.pick(_site.props, Site.HOUSE, ray, direction, camera.far, level)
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
	if _tool in ["house", "roof", "roof_details", "facade_trim", "apron", "approach"] and event is InputEventMouseButton:
		var hit := Facade.pick(_site.props, Site.HOUSE, ray, direction, camera.far)
		if not hit.is_empty():
			_selected = str(hit.wall.get_parent().get_meta(Site.HOUSE))
			_refresh_cards()
			_message("Откройте «Изменить контур», чтобы передвинуть угол или стену." if _tool == "house" else INSTRUCTIONS[_tool])
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
	var hit := _construction_hit(ray, direction, camera.far)
	var surface: Vector3 = hit.get("position", Vector3.INF)
	if _mode == 0: _surface_cursor = _cursor_marker(hit, surface, _construction_coords(surface), 0.0)
	if _tool == "bridge":
		if _bridge_offer.get("locked", false):
			_surface_cursor.clear()
			return EditorPlugin.AFTER_GUI_INPUT_PASS
		if _bridge_offer.is_empty() and event is InputEventMouseButton and event.shift_pressed:
			_select_bridge_rail(ray, direction, camera.far)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event is InputEventMouseButton and is_instance_valid(_bridge_rail_target) and surface.is_finite():
			if _has_bridge_profile_draft():
				_message("Примените профиль или нажмите Esc, чтобы поставить новый мост.")
				return EditorPlugin.AFTER_GUI_INPUT_STOP
			_bridge_rail_target = null
			_bridge_edit_path = NodePath()
			_bridge_loaded_id = 0
			_bridge_preview = {}
			_refresh_cards()
		if _bridge_is_pier and not _bridge_start.is_empty():
			var water := Watercourse.pick_surface(_site, ray, direction, surface, camera.far, [])
			if water.has("position"):
				surface = water.position
				_surface_cursor = _cursor_marker({"kind": "Вода", "normal": Vector3.UP},
					surface, _construction_coords(surface), 0.0)
		_update_bridge_pointer(_site.coords(surface) if surface.is_finite() else Vector2.INF, hit.get("road", ""))
		_bridge_grid_anchor()
		if event is InputEventMouseButton:
			if _bridge_offer.is_empty():
				_bridge_click()
			elif _bridge_preview.has("stations") and not _bridge_preview.has("error"):
				_bridge_offer.locked = true
				_refresh_cards()
				_message("Проверьте пролёт. Enter строит, Esc возвращает к дороге.")
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_PASS if event is InputEventMouseMotion else EditorPlugin.AFTER_GUI_INPUT_STOP
	var previous_pointer := _pointer
	var previous_host := _river_hover_host
	if _tool == "water_level":
		var water_hit := Watercourse.pick_level_lake(_site, ray, direction, surface, camera.far)
		if water_hit.has("position"):
			var water_at: Vector3 = water_hit.position
			_surface_cursor = _cursor_marker({"kind": "Вода", "normal": Vector3.UP},
				water_at, _construction_coords(water_at), 0.0)
		else:
			_surface_cursor.clear()
		if event is InputEventMouseButton:
			if water_hit.has("position"):
				_select_water_level(water_hit)
			else:
				_message("Щёлкните по озеру. Для моря есть кнопка «Море».")
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_PASS if event is InputEventMouseMotion else EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "river":
		_river_hover_water = Watercourse.pick_surface(_site, ray, direction, surface, camera.far, _river_targets, true)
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
	if _lot_uses_corners():
		return _lot_corner_input(event, previous_pointer)
	if _tool == "lot" and not _lot_edit.is_empty():
		return _lot_edit_input(camera, event, _construction_coords(surface))
	if event is InputEventMouseMotion:
		if _tool == "roadside" and _row_settings.is_empty():
			_hover_roadside(_pointer, str(hit.get("road", "")))
		if _tool == "house" and (_pointer != previous_pointer or _new_house_lot.is_empty()):
			_hover_new_house(_pointer)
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
			if not _lot_draws_outline():
				var result := _draft_lot("preview", _site.read_plan().regions, _pointer, int(_choices.get("lot", 0)))
				_lot_preview = result.get("region", {})
			_update_lot_zones(_pointer)
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _pointer.is_finite():
		if _tool in TERRACE_TOOLS and event.shift_pressed:
			_select_terrace(_pointer)
		elif _tool == "roadside":
			_roadside_click(_pointer, event.shift_pressed, str(hit.get("road", "")), event.is_command_or_control_pressed())
		elif _tool == "river" and event.shift_pressed:
			_select_river(_pointer)
		elif _tool == "river" and (_river_inserting or event.is_command_or_control_pressed()) and _path_points.size() >= 2:
			_insert_river_point(_pointer)
		elif _lot_draws_outline():
			_lot_outline_click(_pointer)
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
	_selection_target = {}
	if not _selection_options.is_empty() and (_selection_options.size() == 1 or _selection_options[0].kind == "bridge"):
		_selection_target = _selection_options[0]
	_measure_selection_box(_selection_target)
	_selection_hover = {}
	_selected = ""
	_refresh_cards()
	_message(INSTRUCTIONS.select if _selection_options.is_empty() else
		("Выберите действие." if not _selection_target.is_empty() else "Выберите объект в настройках. Наведение подсвечивает его на карте."))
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
	if ground.is_finite():
		var point := _site.coords(ground)
		for node in _site.props.get_children():
			var level: Variant = node.get_meta(Levels.TAG, {})
			if not level is Dictionary or level.is_empty() or not Levels.contains(level, point): continue
			if options.any(func(item: Dictionary): return item.kind == "level" and item.id == level.id): continue
			var item := _level_selection(level, node)
			item.position = ground
			options.append(item)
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
		if node.has_meta(Site.RAMPART) and node.get_parent() == _site.props:
			return {"kind": "rampart", "node": node, "id": _site.props.get_path_to(node), "title": "Крепостная стена"}
		if node.has_meta(Roadside.TAG):
			var settings: Dictionary = node.get_meta(Roadside.TAG)
			var title: String = {"hedge": "Изгородь", "lamp": "Ряд фонарей", "tree": "Ряд деревьев",
				"asset": "Объекты по площади" if settings.get("area", false) else "Ряд объектов"}.get(settings.kind, "Ряд")
			return {"kind": "roadside", "node": node, "id": settings.id, "title": title}
		for entry in [[Site.HOUSE, "house"], [Site.ROAD, "road"], [Site.LOT_FENCE, "lot"], [Watercourse.TAG, "river"]]:
			var id: String = str(node.get_meta(entry[0], ""))
			var index: int = plan.index_of(id) if not id.is_empty() else -1
			if index >= 0 and plan.regions[index].get("enabled", true):
				return _selection_region(entry[1], plan.regions[index], node)
		if node is StaticBody3D and node.get_meta(Site.Plot.BRIDGE_STYLE_META, false) is String:
			var title := "Причал" if node.get_meta(Site.Plot.BRIDGE_PROFILE_META, {}).get("pier", false) else "Мост"
			return {"kind": "bridge", "node": node, "id": _site.props.get_path_to(node), "title": title}
		var terrace: Dictionary = node.get_meta(Site.TERRACE, {})
		var kind: String = terrace.get("kind", "")
		if kind in TERRACE_TOOLS:
			return {"kind": kind, "node": node, "id": _site.props.get_path_to(node), "title": TOOLS[kind][0]}
		var level: Variant = node.get_meta(Levels.TAG, {})
		if level is Dictionary and not level.is_empty():
			return _level_selection(level, node)
		if node is Path3D and node.has_meta(Watercourse.LEGACY):
			return {"kind": "canal", "node": node, "id": "@/" + str(_site.props.get_path_to(node)), "title": "Канал"}
		if node.get_script() == TraversalRoute:
			var route_kind: int = node.route_mode
			var title: String = ["Канат", "Лиана", "Труба", "Верёвка", "Ледяной спуск"][route_kind]
			return {"kind": "traversal", "node": node, "id": _site.props.get_path_to(node), "title": title}
		node = node.get_parent()
	return {}


func _level_selection(level: Dictionary, node: Node) -> Dictionary:
	var title := "Площадка" if level.get("quay", {}).is_empty() else "Набережная"
	return {"kind": "level", "node": node, "id": level.id, "title": title}


func _selection_region(kind: String, region: Dictionary, node: Node = null) -> Dictionary:
	var labels := {"house": "Дом", "lot": "Участок", "road": "Дорога", "river": "Река"}
	var title: String = region.get("name", "")
	var type: String = labels[kind]
	return {"kind": kind, "node": node, "id": region.id, "region": region,
		"title": type if title.is_empty() else (title if kind != "house" and title.begins_with(type) else type + " · " + title)}


func _selection_cards() -> void:
	_tool_dock.set_target("Выбор" if _selection_target.is_empty() else _selection_target.title)
	if _selection_target.is_empty():
		for candidate in _selection_options:
			var choice := _button(candidate.title, "WorkshopCardButton", "ToolSelect")
			choice.mouse_entered.connect(_preview_selection.bind(candidate))
			choice.mouse_exited.connect(_preview_selection.bind({}))
			choice.pressed.connect(_choose_selection.bind(candidate))
			_cards.add_child(choice)
		return
	var item := _selection_target
	if item.kind == "rampart":
		var wall := item.node as Node3D
		if is_instance_valid(wall) and wall.get_parent() == _site.props:
			_rampart_gate_cards(wall, wall.get_meta(Site.RAMPART_GATE, {}), _apply_free_rampart_gate.bind(wall))
		var remove := _button("Убрать стену", "WorkshopCardButton", "Remove")
		remove.pressed.connect(func():
			if not is_instance_valid(item.node): return
			_commit_facade("Убрать крепостную стену", [{"parent": _site.props, "removed": item.node}])
			_reset_pointer()
			_refresh_cards()
			_plugin.update_overlays())
		_cards.add_child(remove)
		return
	var title: String = {"lot": "Править участок", "house": "Открыть дом", "bridge": "Настроить пролёт",
		"level": "Править площадку", "retaining_wall": "Править подпорную стену", "stairs": "Править лестницу",
		"roadside": "Править расстановку"}.get(item.kind, "Править точки")
	var edit := _button(title, "WorkshopPrimaryButton")
	edit.pressed.connect(_edit_map_selection.bind(item, false))
	_cards.add_child(edit)
	if _selection_options.size() > 1:
		var back := _button("Другой объект", "WorkshopSegmentButton")
		back.pressed.connect(_choose_selection.bind({}))
		_cards.add_child(back)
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
			_open_road_edit(item.id)
		"roadside":
			_set_tool("roadside")
			if _roadside_has_draft():
				_message("Сначала примените примерку ряда или отмените её через Esc.")
				return
			_open_roadside_row(item.node)
		"bridge":
			_set_tool("bridge")
			_edit_picked_bridge(item.node)
		"level":
			_set_tool("level")
			_open_level_edit(item.node.get_meta(Levels.TAG))
		"retaining_wall", "stairs":
			_set_tool(item.kind)
			_open_terrace_edit(item.node)
		"river", "canal":
			_set_tool("river")
			_edit_picked_water(item)
		"traversal":
			_set_tool("traversal")
			_select_traversal(item.node)
	_plugin.update_overlays()


func _measure_selection_box(item: Dictionary) -> void:
	if item.get("kind") not in ["house", "bridge", "level", "retaining_wall", "stairs"] or item.has("box") or not is_instance_valid(item.node):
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
	if item.kind == "level":
		var level: Dictionary = item.node.get_meta(Levels.TAG)
		var points: PackedVector2Array = level.get("points", PackedVector2Array())
		_outline(overlay, camera, Site.Math.rectangle_points(level.rect) if points.is_empty() else points, SELECTED)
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


func _map_link_cards() -> void:
	_tool_dock.set_target(TOOLS[_tool][0])
	if _tool == "new_map":
		var create := _button("Открыть форму создания", "WorkshopPrimaryButton", "Add")
		create.pressed.connect(func(): _plugin._new_compact_map())
		_cards.add_child(create)
		return
	if MapPassage.map_for(_scene) == null:
		_message("Сохраните карту Terrain3D, чтобы поставить переход.")
		return
	if _map_link_draft.is_empty():
		_cards.add_child(_map_link_width_field())
		_map_link_snap_card()
		for passage in _site.map.get_node("Regions").get_children():
			var exit := passage.get_node_or_null(MapPassage.EXIT) as EmberRegion
			if exit == null: continue
			var open := _button("Открыть " + exit.target_map_id, "WorkshopSegmentButton", "PackedScene")
			open.pressed.connect(_open_saved_map_link.bind(exit.target_map_id))
			_cards.add_child(open)
		_message(INSTRUCTIONS.map_passage)
		return
	var cancel := _button("Отменить переход", "WorkshopSegmentButton")
	cancel.pressed.connect(_discard_map_link)
	if _scene == _map_link_draft.source:
		if _map_link_draft.has("target_path"):
			var resume := _button("Открыть вторую карту", "WorkshopPrimaryButton", "PackedScene")
			resume.pressed.connect(_open_map_link_target.bind(str(_map_link_draft.target_path), false))
			_cards.add_child(resume)
			_message("Продолжите размещение на второй карте.")
		else:
			var existing := MenuButton.new()
			existing.text = "Выбрать существующую карту"
			existing.about_to_popup.connect(_fill_passage_destinations.bind(existing.get_popup()))
			existing.get_popup().id_pressed.connect(func(index: int):
				_open_map_link_target(str(existing.get_popup().get_item_metadata(index)), false))
			_cards.add_child(existing)
			var create := _button("Создать новую Terrain3D-карту", "WorkshopPrimaryButton", "Add")
			create.pressed.connect(func(): _plugin._new_compact_map(_open_map_link_target.bind(true)))
			_cards.add_child(create)
			_message(str(_map_link_draft.get("notice", "Первый конец готов. Выберите вторую карту.")))
	elif _map_link_draft.has("target_end"):
		var apply := _button("Создать оба перехода · Enter", "WorkshopPrimaryButton", "CheckBox")
		apply.pressed.connect(_apply_map_link)
		_cards.add_child(apply)
		_message("Проверьте место выхода и стрелку прибытия. Применение добавит переход на обе карты.")
	else:
		_cards.add_child(_map_link_width_field())
		_map_link_snap_card()
		_message("Поставьте обратный выход на этой карте.")
	_cards.add_child(cancel)


func _map_link_width_field() -> SpinBox:
	var width := SpinBox.new()
	width.min_value = 1.5
	width.max_value = 12.0
	width.step = 0.5
	width.value = _map_link_width
	width.prefix = "Ширина выхода"
	width.suffix = "м"
	width.tooltip_text = "Ширина зоны, через которую герой переходит на другую карту."
	width.value_changed.connect(func(value: float):
		_map_link_width = value
		_plugin.update_overlays())
	return width


func _map_link_snap_card() -> void:
	var snap := CheckBox.new()
	snap.name = "MapPassageRoadSnap"
	snap.text = "Привязка к оси дороги"
	snap.button_pressed = _choices.get("map_link_snap", true)
	snap.toggled.connect(func(value: bool): _choices.map_link_snap = value)
	_cards.add_child(snap)


func _fill_passage_destinations(menu: PopupMenu) -> void:
	menu.clear()
	for id in EmberInteractionContent.map_ids():
		if id == _site.map.map_id: continue
		menu.add_item(id.replace("_", " "), menu.item_count)
		menu.set_item_metadata(menu.item_count - 1, EmberMapTransition.scene_path(id))


func _open_saved_map_link(id: String) -> void:
	var path := EmberMapTransition.scene_path(id)
	if ResourceLoader.exists(path):
		EditorInterface.open_scene_from_path.call_deferred(path)
	else:
		_message("Карта «%s» недоступна." % id)


func _open_map_link_target(path: String, already_opening: bool) -> void:
	if _map_link_draft.is_empty() or _scene != _map_link_draft.source: return
	if not ResourceLoader.exists(path, "PackedScene"):
		_message("Не удалось открыть выбранную карту.")
		return
	_map_link_draft.target_path = path
	_map_link_draft.erase("notice")
	if not already_opening: EditorInterface.open_scene_from_path.call_deferred(path)


func _cancel_map_link() -> void:
	_map_link_draft = {}
	_map_link_gate = Vector3.INF
	_map_link_hover = Vector3.INF


func _discard_map_link() -> void:
	_cancel_map_link()
	_refresh_cards()
	_plugin.update_overlays()


func _map_link_input(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and not event.echo and not event.is_command_or_control_pressed():
		if event.keycode == KEY_ESCAPE and (not _map_link_draft.is_empty() or _map_link_gate.is_finite()):
			_discard_map_link()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _map_link_draft.has("target_end"):
			_apply_map_link()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not event is InputEventMouse or event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _scene == _map_link_draft.get("source") or _map_link_draft.has("target_end"):
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	_camera = camera
	var hit := _construction_hit(camera.project_ray_origin(event.position), camera.project_ray_normal(event.position), camera.far)
	_map_link_hover = _map_link_position(hit)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _map_link_hover.is_finite(): _pick_map_link_point(_map_link_hover)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	_plugin.update_overlays()
	return EditorPlugin.AFTER_GUI_INPUT_PASS


func _map_link_position(hit: Dictionary) -> Vector3:
	var at: Vector3 = hit.get("position", Vector3.INF)
	if not at.is_finite() or not _choices.get("map_link_snap", true): return at
	var id: String = hit.get("road", "")
	if id.is_empty(): return at
	var plan: Resource = Site.Plan.read(_site.map)
	var index: int = plan.index_of(id) if plan != null else -1
	if index < 0: return at
	var road: Dictionary = plan.regions[index]
	var center := Site.Math.road_curve(road).get_closest_point(_site.coords(at))
	var road_mesh := _site.find_piece(Site.ROAD, id) as MeshInstance3D
	var world := center + _site.origin
	if road_mesh != null:
		var box := road_mesh.global_transform * road_mesh.get_aabb()
		var snapped := ObjectBrush.PlacementMath.mesh_surface_hit(road_mesh,
			Vector3(world.x, box.end.y + 0.1, world.y), Vector3(world.x, box.position.y - 0.1, world.y))
		if snapped.has("position"): return snapped.position
	return at


func _pick_map_link_point(point: Vector3) -> void:
	var map := MapPassage.map_for(_scene)
	if map == null: return
	if not _map_link_gate.is_finite():
		_map_link_gate = point
		_message("Укажите, где герой появится при возвращении сюда. Отступите от границы хотя бы на 1,5 м.")
		_plugin.update_overlays()
		return
	var unit := maxf(map.imported_tile_size, 1.0)
	var endpoint := MapPassage.make_endpoint(map.get_node("Regions"), _map_link_gate, point, _map_link_width, unit)
	if endpoint.is_empty():
		_message("Точка прибытия должна быть не ближе 1,5 м от выхода.")
		return
	if not map.occupying_region_id(point, ["trigger", "teleport"]).is_empty():
		_message("Место прибытия попадает в действующую зону. Выберите точку дальше по дороге.")
		return
	if _map_link_draft.is_empty():
		_map_link_draft = {"source": _scene, "source_path": _scene.scene_file_path, "source_end": endpoint}
	else:
		_map_link_draft.target_end = endpoint
	_map_link_gate = Vector3.INF
	_map_link_hover = Vector3.INF
	_refresh_cards()
	_plugin.update_overlays()


func _apply_map_link() -> void:
	if not _map_link_draft.has("target_end"): return
	var source: Node = _map_link_draft.source if is_instance_valid(_map_link_draft.source) else null
	var from_map := MapPassage.map_for(source)
	var to_map := MapPassage.map_for(_scene)
	if from_map == null or to_map == null or source == _scene or _scene.scene_file_path != _map_link_draft.target_path:
		_discard_map_link()
		_message("Одна из карт изменилась или закрыта. Начните размещение заново.")
		return
	var token := "passage_" + Crypto.new().generate_random_bytes(12).hex_encode()
	var departure := MapPassage.build_end(_map_link_draft.source_end, from_map.map_id, to_map.map_id, token)
	var return_end := MapPassage.build_end(_map_link_draft.target_end, to_map.map_id, from_map.map_id, token)
	_record_map_link_end(source, from_map.get_node("Regions"), departure)
	_record_map_link_end(_scene, to_map.get_node("Regions"), return_end)
	_discard_map_link()
	_message("Оба перехода созданы. Сохраните обе сцены через «Сохранить все сцены».")


func _record_map_link_end(scene: Node, regions: Node3D, passage: Node3D) -> void:
	var history := _plugin.get_undo_redo()
	# Godot resolves inactive scene nodes to global history. A scene-local
	# resource path selects the right tab's history even while it is inactive.
	var context := Resource.new()
	context.resource_path = scene.scene_file_path + "::EmberMapPassageHistory"
	history.create_action("Поставить переход на карту", UndoRedo.MERGE_DISABLE, context)
	history.add_do_method(self, "_add_map_link_end", scene, regions, passage)
	history.add_undo_method(self, "_remove_map_link_end", regions, passage)
	history.add_do_reference(passage)
	history.commit_action()


func _add_map_link_end(scene: Node, regions: Node3D, passage: Node3D) -> void:
	MapPassage.add_end(scene, regions, passage)
	if _active and _tool == "map_passage" and _map_link_draft.is_empty():
		_refresh_cards.call_deferred()
	_plugin.update_overlays()


func _remove_map_link_end(regions: Node3D, passage: Node3D) -> void:
	regions.remove_child(passage)
	if _active and _tool == "map_passage" and _map_link_draft.is_empty():
		_refresh_cards.call_deferred()
	_plugin.update_overlays()


func _draw_map_links(overlay: Control, camera: Camera3D) -> void:
	var map := _site.map
	var regions := map.get_node_or_null("Regions") as Node3D
	if regions == null: return
	for passage in regions.get_children():
		var exit := passage.get_node_or_null(MapPassage.EXIT) as EmberRegion
		var arrival := passage.get_node_or_null(MapPassage.ARRIVAL) as EmberRegion
		if exit == null or arrival == null: continue
		var shape := exit.get_node_or_null("Shape") as CollisionShape3D
		if shape == null or not shape.shape is BoxShape3D: continue
		_draw_map_link_end(overlay, camera, exit.global_transform, arrival.global_position,
			(shape.shape as BoxShape3D).size.x, exit.target_map_id, SELECTED)
	var endpoint: Dictionary = _map_link_draft.get("source_end" if _scene == _map_link_draft.get("source") else "target_end", {})
	if endpoint.is_empty() and _map_link_gate.is_finite() and _map_link_hover.is_finite():
		endpoint = MapPassage.make_endpoint(regions, _map_link_gate, _map_link_hover, _map_link_width, maxf(map.imported_tile_size, 1.0))
	if not endpoint.is_empty():
		var gate: Transform3D = regions.global_transform * endpoint.exit_transform
		var arrival := regions.to_global(endpoint.arrival_transform.origin)
		_draw_map_link_end(overlay, camera, gate, arrival, endpoint.size.x, "Выход", OUTLINE)
		return
	var point := _map_link_gate if _map_link_gate.is_finite() else _map_link_hover
	if point.is_finite() and not camera.is_position_behind(point):
		_draw_overlay_marker(overlay, camera.unproject_position(point), OUTLINE, "Выход")


func _draw_map_link_end(overlay: Control, camera: Camera3D, gate: Transform3D, arrival: Vector3, width: float,
		label: String, color: Color) -> void:
	var across := gate.basis.x.normalized() * width * 0.5
	var back := gate.basis.z.normalized() * 0.55
	var wing := gate.basis.x.normalized() * 0.27
	_draw_grid_segment(overlay, camera, gate.origin - across, gate.origin + across, color, 3.0)
	_draw_grid_segment(overlay, camera, gate.origin, arrival, color, 2.0)
	_draw_grid_segment(overlay, camera, arrival + back - wing, arrival, color, 2.0)
	_draw_grid_segment(overlay, camera, arrival + back + wing, arrival, color, 2.0)
	if not camera.is_position_behind(gate.origin):
		_draw_overlay_marker(overlay, camera.unproject_position(gate.origin), color, label)
	if not camera.is_position_behind(arrival):
		_draw_overlay_marker(overlay, camera.unproject_position(arrival), color, "Здесь появится герой")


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
		_actions.add_child(button)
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
				_message("Перетащите точку канала. Ширина воды в выбранной точке доступна справа.")
			else:
				_message("Перетащите точку дороги. Ширина и подъём выбранной точки доступны в настройках.")
		"river":
			_message("Щёлкните по точке русла, затем укажите новое место. Ширина и уровень выбранной точки доступны в настройках.")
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
		var route := _traversal_route_path.get_parent() as TraversalRoute
		var bounds := _traversal_width_range(route)
		if bounds.x > 0.0:
			var width := _numeric_card("Ширина в точке", _traversal_point_width(route, _traversal_point),
				bounds.x, bounds.y, bounds.z, "м")
			width.name = "TraversalPointWidth"
			width.value_changed.connect(_set_traversal_width)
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
	_begin_traversal_draft()
	var point := _traversal_route_path.to_global(_traversal_draft.get_point_position(_traversal_point))
	point[axis] = value
	_traversal_draft.set_point_position(_traversal_point, _traversal_route_path.to_local(point))
	_plugin.update_overlays()


func _traversal_width_range(route: TraversalRoute) -> Vector3:
	match route.route_mode:
		TraversalRoute.Mode.PIPE: return Vector3(24, 160, 0.5)
		TraversalRoute.Mode.ICE: return Vector3(8, 96, 0.5)
		TraversalRoute.Mode.VINE, TraversalRoute.Mode.CABLE: return Vector3(0.1, 12, 0.05)
	return Vector3.ZERO


func _traversal_point_width(route: TraversalRoute, index: int) -> float:
	var widths := _traversal_widths if _traversal_draft != null else route.point_widths
	if widths.size() == _traversal_route_path.curve.point_count and widths[index] > 0.0:
		return widths[index]
	return route.default_width()


func _begin_traversal_draft() -> void:
	if _traversal_draft != null: return
	_traversal_source = _traversal_route_path.curve
	_traversal_draft = _traversal_source.duplicate()
	var route := _traversal_route_path.get_parent() as TraversalRoute
	_traversal_source_widths = route.point_widths
	_traversal_widths = _traversal_source_widths.duplicate()


func _set_traversal_width(value: float) -> void:
	if not _has_traversal_path() or _traversal_point < 0: return
	_begin_traversal_draft()
	if _traversal_widths.size() != _traversal_draft.point_count:
		_traversal_widths = PackedFloat32Array()
		_traversal_widths.resize(_traversal_draft.point_count)
	_traversal_widths[_traversal_point] = value
	_plugin.update_overlays()


func _apply_traversal_point() -> void:
	if _traversal_draft == null or not _has_traversal_path(): return
	var route := _traversal_route_path.get_parent() as TraversalRoute
	if _traversal_route_path.curve != _traversal_source or route.point_widths != _traversal_source_widths:
		_traversal_draft = null
		_traversal_source = null
		_refresh_cards()
		_message("Трасса изменилась. Выберите точку заново.")
		_plugin.update_overlays()
		return
	var widths := _traversal_widths if _traversal_widths != _traversal_source_widths else PackedFloat32Array()
	if not _plugin._interact_actions.replace_traversal_curve(_scene, _traversal_route_path, _traversal_draft, widths):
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
			if _has_traversal_path() and points.size() > 1:
				var route := _traversal_route_path.get_parent() as TraversalRoute
				var width := _traversal_point_width(route, index)
				var tangent := points[mini(index + 1, points.size() - 1)] - points[maxi(0, index - 1)]
				var half := tangent.cross(Vector3.UP).normalized() * width * 0.5
				if half.length_squared() > 0.0:
					_water_level_segment(overlay, camera, at - half, at + half, OUTLINE)
			_draw_overlay_marker(overlay, camera.unproject_position(at), OUTLINE, "Точка %d · %.2f м" % [index + 1, at.y])
		else:
			overlay.draw_circle(camera.unproject_position(at), 5.0, SELECTED)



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
	if _tool == "dirt_lane":
		_dirt_lane_click(point)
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
		_create_lot(plan, result)
		return
	var lot := _site.lot_at(plan.regions, point)
	if _tool == "basement_entry" and _placing_hatch:
		_place_basement_hatch(lot, point)
		return
	if _tool == "lot_fence":
		if not lot.is_empty() and lot.id != _selected:
			_selected = lot.id
			_load_lot_fence_options()
			_refresh_cards()
		return
	_selected = lot.get("id", "")
	if _tool == "approach" and not lot.is_empty():
		var house := _site.find_piece(Site.HOUSE, lot.id)
		if house == null:
			_message("Сначала поставьте дом на участке.")
		else:
			_message(INSTRUCTIONS.approach)
	elif _tool == "house" and not lot.is_empty():
		var old := _site.find_piece(Site.HOUSE, lot.id)
		if old == null:
			if _house_variant.is_empty(): _build_house(lot.id, _new_house_options())
			else: _place_house_variant(lot, plan)
		else:
			_message("Дом выбран. Для правки стен откройте «Изменить контур».")
	else:
		_message(INSTRUCTIONS[_tool])
	_refresh_cards()


func _new_house_options() -> Dictionary:
	var style := int(_choices.get("house", 2))
	var options := {"house": style}
	if style == 2: options.merge(_custom_house)
	return options


func _hover_new_house(point: Vector2) -> void:
	var lot := {}
	if point.is_finite() and not _house_moving and _house_variant.is_empty():
		lot = _site.lot_at(_site.read_plan().regions, point)
	if lot.get("id", "") == _new_house_lot.get("id", ""): return
	_new_house_lot = lot.duplicate()
	_preview_new_house()


func _preview_new_house() -> void:
	_new_house_outline = {}
	if not _new_house_lot.is_empty() and _site.find_piece(Site.HOUSE, _new_house_lot.id) == null:
		var settings := _site.house_settings(_new_house_options())
		_new_house_outline = _site.house_placement(_new_house_lot, settings, 0.0)


func _select_lot_edit(lot: Dictionary, mode := LotEdit.POINTS) -> void:
	_lot_edit = lot.duplicate(true)
	_lot_edit_source = Site.Plan.read(_site.map)
	_lot_edit_error = ""
	_lot_edit_mode = mode
	_lot_gate_mode = 0
	_lot_gate_index = 0
	_lot_edit_drag.clear()
	_lot_edit_edge.clear()
	_lot_edit_motion = Transform2D.IDENTITY
	_lot_preview.clear()
	_clear_lot_corners()
	_selected = lot.get("id", "")
	_refresh_cards()
	_message(_lot_hint() if lot.is_empty() else _lot_edit_hint())


func _contour_step() -> float:
	if _upper_floor_cover_mode: return BUILD_GRID_FINE
	if _tool == "contour" and _contour_storey == CONTOUR_ROOF_LEVEL and _contour_operation == 4: return BUILD_GRID_FINE
	return BUILD_GRID_FINE if int(_choices.get(_tool, 0)) == 1 else BUILD_GRID_MAJOR


func _contour_layout() -> Dictionary:
	if _selected.is_empty() or _site == null: return {}
	var plan := Site.Plan.read(_site.map)
	if plan == null: return {}
	var index: int = plan.index_of(_selected)
	if index < 0: return {}
	var lot: Dictionary = plan.regions[index]
	if lot.kind != "construction": return {}
	var closed := _tool != "open_contour"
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
	if storey == 2 and not contour.has(Site.THIRD_STOREY): storey = 1
	var footprint := PackedVector2Array()
	var floor_mode := storey in [1, 2] and _contour_floor_mode
	if piece != null:
		if not closed: level = float(contour.level)
		elif piece.has_meta(Rooms.SHELL_META): level = piece.global_position.y
		else: level = (piece.get_node("PlotFloor") as Node3D).global_position.y
	if storey in [1, 2]:
		level += Site.Plot.storey_elevation(saved, storey)
		if floor_mode:
			contour = {} if _redraw_upper_floor else {"points": Site.upper_floor_outline(saved, storey)}
		else:
			footprint = Site.upper_floor_outline(saved, storey)
			contour = Site.contour_storey(contour, storey)
	elif storey == CONTOUR_ROOF_LEVEL:
		level = Site.contour_roof_base(saved, level) + Site.CONTOUR_ROOF_THICKNESS
		contour = {"points": Site.contour_roof_outline(saved)}
	return {"lot": lot, "grid": grid, "level": level + 0.035, "closed": closed, "storey": storey,
		"piece": piece, "editing": piece != null and not contour.is_empty(), "saved": saved, "footprint": footprint,
		"floor_mode": floor_mode,
		"points": contour.get("points", _contour_draft), "contour": contour,
		"roof_follows": storey == CONTOUR_ROOF_LEVEL and Site.contour_uses_rounded_roof(saved)}


func _contour_cards() -> void:
	var layout := _contour_layout()
	if _tool != "open_contour" and not layout.is_empty() and layout.piece != null:
		var phase := int(layout.saved.get(Site.HOUSE_PHASE, Site.HousePhase.ROOF))
		if _tool == "house_levels" and phase != Site.HousePhase.FLOOR:
			_house_storey_height_cards(layout.piece, layout.saved)
		if phase == Site.HousePhase.FLOOR:
			_tool_dock.set_target("Пол первого этажа", str(layout.piece.name))
			var knife := _button("Нож по полу", "WorkshopCardButton", "ToolAddNode")
			knife.name = "OpenFloorKnife"
			knife.pressed.connect(_open_floor_knife)
			_cards.add_child(knife)
			var height := _storey_height_card("Высота стен", Site.Plot.storey_height(layout.saved, 0))
			height.name = "GroundWallHeight"
			var walls := _button("Поднять наружные стены", "WorkshopPrimaryButton", "Add")
			walls.name = "RaiseHouseWalls"
			walls.pressed.connect(func():
				height.apply()
				var heights := PackedFloat32Array([height.value, Site.Plot.storey_height(layout.saved, 1)])
				_advance_house_phase(Site.HousePhase.WALLS, {"floor_heights_m": heights}))
			_cards.add_child(walls)
			if layout.storey != 0: return
		if _room_shell_wall_layout(layout):
			_shell_wall_cards(phase == Site.HousePhase.FLOOR)
			return
		if layout.storey == CONTOUR_ROOF_LEVEL:
			_tool_dock.set_target("Контур крыши", str(layout.piece.name))
			var back := _button("К параметрам крыши", "WorkshopSegmentButton")
			back.pressed.connect(_set_tool.bind("roof"))
			_cards.add_child(back)
			_contour_roof_cards(layout.piece, layout.saved)
			if _contour_operation == 4: _canopy_cards(layout)
		elif phase != Site.HousePhase.FLOOR:
			_tool_dock.set_target("Основание дома" if _tool == "house_floor" else "Контур корпуса", str(layout.piece.name))
			if layout.storey in [1, 2]:
				_tool_dock.set_target(Rooms.level_label(layout.storey), str(layout.piece.name))
				if layout.storey == 1 and not layout.saved[Site.CONTOUR].has(Site.THIRD_STOREY) \
						and layout.saved.has(Site.HOUSE_PHASE) and Site.contour_wall_storeys(layout.saved) == 2:
					var add := _button("Третий этаж по контуру второго", "WorkshopPrimaryButton", "Add")
					add.name = "CreateThirdStorey"
					add.pressed.connect(_create_third_storey)
					_cards.add_child(add)
				var layer := _choice_card(Rooms.level_label(layout.storey), ["Пол", "Стены"], 0 if layout.floor_mode else 1)
				layer.name = "UpperStoreyPart"
				layer.item_selected.connect(func(index: int): _set_upper_floor_mode(index == 0))
			if layout.floor_mode:
				if layout.storey == 1:
					var view := _choice_card("Пол", ["Контур", "Покрытие"], int(_upper_floor_cover_mode))
					view.name = "UpperFloorView"
					view.item_selected.connect(func(index: int): _set_upper_floor_mode(true, index == 1))
				if _upper_floor_cover_mode: _upper_floor_cover_cards(layout)
				else: _upper_floor_cards(layout)
			elif layout.editing and layout.storey != 2:
				_contour_radius_cards(layout)
			elif not layout.editing:
				var confirm := _button("Построить этаж · Enter", "WorkshopPrimaryButton", "CheckBox")
				confirm.pressed.connect(func(): _apply_contour(_contour_layout(), _contour_draft))
				_cards.add_child(confirm)
				var base: Dictionary = layout.saved[Site.CONTOUR]
				if layout.saved.has(Site.HOUSE_PHASE) and Site.has_upper_floor(layout.saved):
					var height := _storey_height_card("Высота стен", _pending_wall_height if is_finite(_pending_wall_height)
						else Site.Plot.storey_height(layout.saved, 1))
					height.name = "UpperWallHeight"
					height.value_changed.connect(func(value: float): _pending_wall_height = value)
					var raise_walls := _button("Поднять стены по краю пола", "WorkshopPrimaryButton", "Add")
					raise_walls.name = "RaiseUpperWalls"
					raise_walls.pressed.connect(func():
						height.apply()
						var current := _contour_layout()
						_apply_contour(current, Site.upper_floor_outline(current.saved)))
					_cards.add_child(raise_walls)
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
	if not layout.is_empty() and layout.editing and not layout.roof_follows and not _upper_floor_cover_mode:
		var labels := ["Переместить", "Вставить на ребро", "Удалить"]
		if layout.storey == CONTOUR_ROOF_LEVEL: labels.append_array(["Спрямить свес", "Опоры навеса"])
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
			if layout.storey == CONTOUR_ROOF_LEVEL: _refresh_cards()
			_plugin.update_overlays())


func _set_upper_floor_mode(enabled: bool, cover := false) -> void:
	_contour_floor_mode = enabled
	_reset_upper_floor_cover()
	_upper_floor_cover_mode = enabled and cover
	_redraw_upper_floor = false
	_contour_draft.clear()
	_contour_vertex = -1
	_contour_operation = 0
	_contour_edge.clear()
	_contour_cursor = Vector2.INF
	_refresh_cards()
	_plugin.update_overlays()
	if _upper_floor_cover_mode:
		_message("Щёлкните по полу для выбора покрытия. Свой контур — в меню «Участки пола».")
	elif _contour_storey == 2:
		_message("Потяните углы пола." if enabled else "Потяните углы стен.")
	else:
		_message("Выберите связь с первым этажом или поправьте контур." if enabled
			else "Поставьте стены на полу второго этажа.")


func _upper_floor_cards(layout: Dictionary) -> void:
	if _redraw_upper_floor:
		var apply := _button("Построить пол · Enter", "WorkshopPrimaryButton", "CheckBox")
		apply.name = "ApplyUpperFloor"
		apply.pressed.connect(func(): _apply_contour(_contour_layout(), _contour_draft))
		_cards.add_child(apply)
		return
	if layout.storey == 1:
		var custom: bool = layout.saved[Site.CONTOUR].has(Site.UPPER_FLOOR)
		var linked := _choice_card("Контур пола", ["По первому этажу", "Свой контур"], int(custom))
		linked.name = "UpperFloorSource"
		linked.item_selected.connect(func(index: int):
			var current := _contour_layout()
			_set_upper_floor_outline(current, current.points if index == 1 else PackedVector2Array()))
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
	if not Site.has_upper_floor(layout.saved):
		var create := _button("Создать пол по первому этажу", "WorkshopPrimaryButton", "Add")
		create.name = "CreateLinkedUpperFloor"
		create.pressed.connect(func(): _set_upper_floor_outline(_contour_layout(), PackedVector2Array()))
		_cards.add_child(create)


func _reset_upper_floor_cover() -> void:
	if _upper_floor_cover_mode: _clear_room_slice()
	_upper_floor_cover_mode = false
	_upper_floor_cover_zone = "terrace"
	_upper_floor_cover_hover = ""
	_upper_floor_cover_regions = {}
	_upper_floor_patch_drawing = false
	_upper_floor_patch_draft.clear()


func _upper_floor_cover_cards(layout: Dictionary) -> void:
	if not Site.has_upper_floor(layout.saved):
		var create := _button("Создать пол по первому этажу", "WorkshopPrimaryButton", "Add")
		create.name = "CreateLinkedUpperFloor"
		create.pressed.connect(func(): _set_upper_floor_outline(_contour_layout(), PackedVector2Array()))
		_cards.add_child(create)
		return
	_clear_room_slice()
	for part in layout.piece.get_children():
		if part.name == &"PlotRoof" or (part.get_meta(Site.Plot.LEVEL_META, 0) == 1 and part.name != &"PlotFloor2"):
			for mesh: VisualInstance3D in part.find_children("*", "VisualInstance3D", true, false):
				_hide_room_mesh(mesh)
	var room_branch := (layout.piece as Node3D).get_node_or_null(NodePath(Rooms.NAME))
	if room_branch != null:
		for mesh: VisualInstance3D in room_branch.find_children("Потолок*", "VisualInstance3D", true, false):
			_hide_room_mesh(mesh)
	var contour: Dictionary = layout.saved[Site.CONTOUR]
	var finish: Dictionary = contour.get(Site.UPPER_FLOOR_FINISH, {})
	var patch: PackedVector2Array = finish.get("points", PackedVector2Array())
	var walls := Site.contour_geometry(contour[Site.UPPER_CONTOUR]).get("outline", PackedVector2Array()) as PackedVector2Array \
		if contour.has(Site.UPPER_CONTOUR) else PackedVector2Array()
	_upper_floor_cover_regions = Site.upper_floor_regions(layout.points, walls, patch)
	var keys := ["interior", "terrace", "custom"]
	var names := ["Внутри", "Терраса", "Свой участок"]
	var available := keys.filter(func(key: String): return not _upper_floor_cover_regions[key].is_empty())
	if not _upper_floor_cover_zone in available: _upper_floor_cover_zone = available.front() if not available.is_empty() else ""
	var areas := _choice_card("Область", names, keys.find(_upper_floor_cover_zone))
	areas.name = "UpperFloorCoverArea"
	for i in keys.size(): areas.set_item_disabled(i, keys[i] not in available)
	areas.item_selected.connect(func(index: int): _select_upper_floor_cover_zone(keys[index]))
	if _upper_floor_patch_drawing:
		var apply := _button("Замкнуть участок · Enter", "WorkshopPrimaryButton", "CheckBox")
		apply.name = "ApplyUpperFloorPatch"
		apply.pressed.connect(func(): _apply_upper_floor_cover_patch(_contour_layout()))
		_cards.add_child(apply)
		var cancel := _button("Отменить контур · Esc", "WorkshopCardButton", "UndoRedo")
		cancel.pressed.connect(_cancel_upper_floor_patch)
		_cards.add_child(cancel)
		return
	_tool_dock.actions.text = "Участки пола"
	_tool_dock.add_action("Обвести участок" if patch.is_empty() else "Перерисовать участок", func():
		_upper_floor_patch_drawing = true
		_upper_floor_patch_draft.clear()
		_contour_cursor = Vector2.INF
		_refresh_cards()
		_tool_dock._tabs.current_tab = ToolDock.PARAMETERS
		_plugin.update_overlays()
		_message("Ставьте точки внутри пола. Щёлкните по первой точке или нажмите Enter."))
	if not patch.is_empty():
		_tool_dock.add_action("Убрать свой участок", func():
			var next := finish.duplicate(true)
			next.erase("points")
			next.erase("custom")
			_commit_upper_floor_finish(_contour_layout(), next))
	if _upper_floor_cover_zone.is_empty(): return
	_tool_dock.add_variant_section(names[keys.find(_upper_floor_cover_zone)])
	var selected: String = finish.get(_upper_floor_cover_zone, "")
	_gallery_card("Исходное покрытие", "UndoRedo", selected.is_empty(), _set_upper_floor_material.bind(""))
	for profile: Dictionary in Site.upper_floor_materials():
		var path: String = profile.texture
		var card := _gallery_card(profile.title, "StandardMaterial3D", selected == path, _set_upper_floor_material.bind(path))
		_card_texture(card, load(path) as Texture2D)


func _select_upper_floor_cover_zone(zone: String) -> void:
	if zone.is_empty() or _upper_floor_patch_drawing: return
	if zone != _upper_floor_cover_zone:
		_upper_floor_cover_zone = zone
		_refresh_cards()
	_tool_dock._tabs.current_tab = ToolDock.VARIANTS
	_message("Выберите покрытие для подсвеченного участка.")
	_plugin.update_overlays()


func _cancel_upper_floor_patch() -> void:
	_upper_floor_patch_drawing = false
	_upper_floor_patch_draft.clear()
	_contour_cursor = Vector2.INF
	_refresh_cards()
	_plugin.update_overlays()
	_message("Контур участка сброшен.")


func _upper_floor_patch_error(layout: Dictionary, points: PackedVector2Array) -> String:
	var error: String = Site.Layout.contour_error(points, true, BUILD_GRID_FINE, 32)
	if not error.is_empty(): return error.replace("Стены контура", "Края участка").replace("Стена должна", "Край участка должен")
	if not Geometry2D.clip_polygons(points, layout.points).is_empty():
		return "Весь участок покрытия должен быть внутри пола."
	return ""


func _apply_upper_floor_cover_patch(layout: Dictionary) -> void:
	if layout.is_empty(): return
	var error := _upper_floor_patch_error(layout, _upper_floor_patch_draft)
	if not error.is_empty():
		_message(error)
		return
	var finish: Dictionary = layout.saved[Site.CONTOUR].get(Site.UPPER_FLOOR_FINISH, {}).duplicate(true)
	finish.points = _upper_floor_patch_draft.duplicate()
	_upper_floor_patch_drawing = false
	_upper_floor_patch_draft.clear()
	_contour_cursor = Vector2.INF
	_upper_floor_cover_zone = "custom"
	_commit_upper_floor_finish(layout, finish)
	_select_upper_floor_cover_zone("custom")


func _set_upper_floor_material(path: String) -> void:
	var layout := _contour_layout()
	if layout.is_empty() or _upper_floor_cover_zone.is_empty(): return
	var finish: Dictionary = layout.saved[Site.CONTOUR].get(Site.UPPER_FLOOR_FINISH, {}).duplicate(true)
	if path.is_empty(): finish.erase(_upper_floor_cover_zone)
	else: finish[_upper_floor_cover_zone] = path
	_commit_upper_floor_finish(layout, finish)


func _commit_upper_floor_finish(layout: Dictionary, finish: Dictionary) -> void:
	var house := layout.piece as Node3D
	var styles: Dictionary = layout.saved.duplicate(true)
	var contour: Dictionary = styles[Site.CONTOUR]
	if finish == contour.get(Site.UPPER_FLOOR_FINISH, {}):
		_refresh_cards()
		return
	if finish.is_empty(): contour.erase(Site.UPPER_FLOOR_FINISH)
	else: contour[Site.UPPER_FLOOR_FINISH] = finish
	if house.has_meta(Rooms.SHELL_META):
		_commit_shared_floor_finish(house, styles)
		return
	var deck := house.get_node_or_null("PlotFloor2") as StaticBody3D
	if deck == null: return
	var plan: Dictionary = deck.get_meta(Site.CONTOUR_DECK)
	var floor_node := house.get_node("PlotFloor") as Node3D
	var height := floor_node.position.y + Site.Plot.storey_height(styles, 0)
	var next := _site.make_upper_floor_slab(styles, plan.floor, plan.upper, height)
	if next == null:
		_message("Не удалось собрать покрытие пола.")
		return
	var properties := [
		{"node": deck.get_node("Surface"), "property": "mesh", "value": next.get_node("Surface").mesh},
		{"node": deck.get_node("SurfaceShape"), "property": "shape", "value": next.get_node("SurfaceShape").shape},
	]
	next.free()
	_commit_facade("Изменить покрытие второго этажа", [],
		[{"node": house, "key": Site.STYLES, "value": styles}], [], false, {}, {}, properties)
	_message("Покрытие обновлено · Ctrl + Z отменяет.")


func _commit_shared_floor_finish(house: Node3D, styles: Dictionary) -> void:
	var branch := house.get_node(NodePath(Rooms.NAME))
	var previous := branch.get_node_or_null("ПерекрытиеВторогоЭтажа") as Node3D
	if previous == null: return
	var storeys: PackedFloat32Array = house.get_meta(Rooms.SHELL_STOREYS_META)
	var stairs := Rooms.stair_profiles(Rooms.read(house), Rooms.read_stair(house), Rooms.read_basement(house), storeys)
	if stairs.has("error"):
		_message(stairs.error)
		return
	var deck := Rooms.make_shared_upper_deck(Site.shared_room_layout(styles),
		Rooms.stair_holes(stairs, 0), previous.position.y)
	if deck == null:
		_message("Не удалось собрать покрытие второго этажа.")
		return
	_commit_facade("Изменить покрытие второго этажа", [{"parent": branch, "added": deck, "removed": previous}],
		[{"node": house, "key": Site.STYLES, "value": styles}])
	_message("Покрытие обновлено · Ctrl + Z отменяет.")


func _upper_floor_cover_input(camera: Camera3D, event: InputEvent) -> int:
	var stop := EditorPlugin.AFTER_GUI_INPUT_STOP
	var pass_input := EditorPlugin.AFTER_GUI_INPUT_PASS
	var layout := _contour_layout()
	if layout.is_empty(): return pass_input
	if event is InputEventKey and event.pressed and not event.echo and _upper_floor_patch_drawing:
		match event.keycode:
			KEY_ESCAPE: _cancel_upper_floor_patch()
			KEY_BACKSPACE:
				if not _upper_floor_patch_draft.is_empty(): _upper_floor_patch_draft.remove_at(_upper_floor_patch_draft.size() - 1)
			KEY_ENTER, KEY_KP_ENTER: _apply_upper_floor_cover_patch(layout)
			_: return pass_input
		_plugin.update_overlays()
		return stop
	if not event is InputEventMouse or event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		return pass_input
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if not click and not event is InputEventMouseMotion: return pass_input
	var world := _road_drag_ground(camera, event.position, null, layout.level)
	var point: Vector2 = layout.grid.affine_inverse() * world if world.is_finite() else Vector2.INF
	if _upper_floor_patch_drawing:
		_contour_cursor = point.snapped(Vector2.ONE * BUILD_GRID_FINE) if point.is_finite() else Vector2.INF
		if _upper_floor_patch_draft.size() >= 3:
			var start := _contour_world(layout, _upper_floor_patch_draft[0])
			if _point_handle_at(camera, PackedVector3Array([start]), event.position) == 0:
				_contour_cursor = _upper_floor_patch_draft[0]
		if click and _contour_cursor.is_finite():
			if _upper_floor_patch_draft.size() >= 3 and _contour_cursor == _upper_floor_patch_draft[0]:
				_apply_upper_floor_cover_patch(layout)
			elif not Geometry2D.is_point_in_polygon(_contour_cursor, layout.points):
				_message("Поставьте точку внутри пола.")
			elif _upper_floor_patch_draft.size() >= 32:
				_message("Замкните участок. В контуре уже 32 точки.")
			elif _contour_cursor not in _upper_floor_patch_draft:
				_upper_floor_patch_draft.append(_contour_cursor)
	else:
		_upper_floor_cover_hover = ""
		if point.is_finite():
			for zone in _upper_floor_cover_regions:
				if _upper_floor_cover_regions[zone].any(func(part: PackedVector2Array): return Geometry2D.is_point_in_polygon(point, part)):
					_upper_floor_cover_hover = zone
					break
		if click: _select_upper_floor_cover_zone(_upper_floor_cover_hover)
	_plugin.update_overlays()
	return stop if click else pass_input


func _draw_upper_floor_cover(overlay: Control, camera: Camera3D, layout: Dictionary) -> void:
	var boundary: PackedVector2Array = layout.points
	for i in boundary.size():
		_draw_grid_segment(overlay, camera, _contour_world(layout, boundary[i]),
			_contour_world(layout, boundary[(i + 1) % boundary.size()]), OUTLINE, 1.5)
	if not _upper_floor_patch_drawing:
		var focus := _upper_floor_cover_zone if _upper_floor_cover_hover.is_empty() else _upper_floor_cover_hover
		for part: PackedVector2Array in _upper_floor_cover_regions.get(focus, []):
			var projected := PackedVector2Array()
			for point in part:
				var world := _contour_world(layout, point)
				if camera.is_position_behind(world): break
				projected.append(camera.unproject_position(world))
			if projected.size() == part.size():
				overlay.draw_colored_polygon(projected, Color(SELECTED, 0.22))
		return
	var bounds := Rect2(boundary[0], Vector2.ZERO)
	for point in boundary: bounds = bounds.expand(point)
	var world_at := func(point: Vector2) -> Vector3: return _contour_world(layout, point)
	_draw_build_grid(overlay, camera, bounds, BUILD_GRID_FINE, world_at, boundary)
	var route := _upper_floor_patch_draft.duplicate()
	if _contour_cursor.is_finite() and (_upper_floor_patch_draft.is_empty() or route[-1] != _contour_cursor):
		route.append(_contour_cursor)
	var color := SELECTED
	if route.size() >= 3 and not _upper_floor_patch_error(layout, route).is_empty(): color = Color("f18b78")
	for i in route.size():
		var at := _contour_world(layout, route[i])
		_draw_wall_handle(overlay, camera, at, color)
		if i > 0: _draw_grid_segment(overlay, camera, _contour_world(layout, route[i - 1]), at, color, 2.5)
	if route.size() >= 3:
		_draw_grid_segment(overlay, camera, _contour_world(layout, route[-1]), _contour_world(layout, route[0]), color, 1.0)


func _contour_radius_cards(layout: Dictionary) -> void:
	var radius := _numeric_card("Радиус скругления", layout.contour.get("corner_radius", 0.0), 0.0, 8.0, 0.25, "м")
	radius.name = "ContourCornerRadius" if layout.closed else "OpenContourCornerRadius"
	radius.tooltip_text = "0 м — прямые углы."
	var apply := _button("Применить радиус", "WorkshopPrimaryButton", "CheckBox")
	apply.name = "ApplyContourCornerRadius" if layout.closed else "ApplyOpenContourCornerRadius"
	apply.pressed.connect(func():
		radius.apply()
		var current := _contour_layout()
		if not current.is_empty() and current.piece == layout.piece and current.storey == layout.storey:
			_apply_contour(current, current.points, -1, radius.value))
	_cards.add_child(apply)


func _contour_roof_cards(house: Node3D, styles: Dictionary) -> void:
	var profile: Dictionary = styles.get(Site.CONTOUR_ROOF, {})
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


func _flat_roof_guard_card(house: Node3D, profile: Dictionary) -> void:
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
	_tool_dock.add_variant_section("Детали кровли")
	var selector := _choice_card("Участок крыши", names, _roof_detail_edge, _variant_cards)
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


func _contour_roof_details_cards(house: Node3D, styles: Dictionary) -> void:
	var profile: Dictionary = styles.get(Site.CONTOUR_ROOF, {})
	var form := int(profile.get("form", Site.Plot.ContourRoof.FLAT))
	var supports := _button("Опоры навеса", "WorkshopCardButton", "MeshInstance3D")
	supports.name = "EditCanopySupports"
	supports.pressed.connect(_open_canopy_supports)
	_cards.add_child(supports)
	if house.has_node("WingRoof"):
		var paint := _choice_card("Цвет крыши крыла", ["Как основная"] + Site.ROOF_TINTS, int(styles.get("wing_roof_color", 0)))
		paint.name = "ContourWingRoofColor"
		paint.item_selected.connect(func(index: int):
			_rebuild_house(house, {"wing_roof_color": index}, "Изменить цвет крыла"))
	_cover_roof_recesses_card(house, styles, profile)
	var rectangular := Site.rectangular_contour_bounds(Site._contour_top_points(styles)).has_area()
	if form == Site.Plot.ContourRoof.FLAT:
		_flat_roof_guard_card(house, profile)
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


func _contour_roof_dimensions_cards(house: Node3D, profile: Dictionary, compound: Node3D = null) -> void:
	var form := int(profile.get("form", Site.Plot.ContourRoof.FLAT))
	if form == Site.Plot.ContourRoof.FLAT: return
	var styles: Dictionary = house.get_meta(Site.STYLES)
	var update_profile := _roof_profile_action(house, compound)
	if form == Site.Plot.ContourRoof.GABLE:
		var ridge := _choice_card("Направление конька", ["Вдоль X сетки", "Вдоль Z сетки"], int(profile.get("across_x", false)))
		ridge.name = "ContourRoofRidge"
		ridge.item_selected.connect(func(index: int):
			var next := profile.merged({"across_x": index == 1}, true)
			update_profile.call(next, "Повернуть конёк крыши"))
	var shared: bool = form == Site.Plot.ContourRoof.HIPPED and profile.get("shared_ridge", false)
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
		update_profile.call(next, "Изменить размеры скатов"))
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
	if level < CONTOUR_ROOF_LEVEL: _house_level = level
	_contour_floor_mode = level in [1, 2]
	_reset_upper_floor_cover()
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
	_sync_construction_view()
	var layout := _contour_layout()
	if level == CONTOUR_ROOF_LEVEL:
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
		if layout.storey == CONTOUR_ROOF_LEVEL: on_edge = a.move_toward(b, snappedf(a.distance_to(on_edge), _contour_step()))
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
	if layout.closed and layout.storey != CONTOUR_ROOF_LEVEL and not layout.floor_mode \
			and layout.saved.get(Site.HOUSE_PHASE, -1) != Site.HousePhase.FLOOR:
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
	_set_contour_storey(CONTOUR_ROOF_LEVEL)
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
	if _upper_floor_cover_mode:
		return _upper_floor_cover_input(camera, event)
	if event is InputEventKey and event.pressed and not event.echo:
		if not _contour_wall_drag.is_empty() and (event.keycode == KEY_ESCAPE or
				(event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y])):
			_contour_wall_drag.clear()
			_plugin.update_overlays()
			_message("Сдвиг отменён.")
			return stop_input if event.keycode == KEY_ESCAPE else pass_input
		if event.keycode == KEY_ESCAPE and _contour_storey == CONTOUR_ROOF_LEVEL and _contour_operation == 4:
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
	if (_tool == "house_levels" and layout.piece == null) or (layout.storey == 1
			and layout.saved.get(Site.HOUSE_PHASE, -1) == Site.HousePhase.FLOOR):
		if click and event.pressed: _message("Сначала поднимите наружные стены первого этажа.")
		return stop_input if click else pass_input
	if _room_shell_wall_layout(layout):
		return _room_shell_wall_input(camera, event, layout, click)
	if layout.storey == CONTOUR_ROOF_LEVEL and _contour_operation == 4:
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
	var straightening: bool = editing and layout.storey == CONTOUR_ROOF_LEVEL and _contour_operation == 3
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
	var inside := Site.Math.plot_has_point(layout.lot, layout.grid * _contour_cursor, 0.001)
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
	if not layout.closed or layout.storey != 0 or layout.piece == null or not layout.piece.has_meta(Rooms.SHELL_META): return false
	if layout.saved.get(Site.HOUSE_PHASE, -1) != Site.HousePhase.FLOOR: return true
	var plan: Node = layout.piece.get_node_or_null(NodePath(Rooms.NAME))
	return plan != null and plan.get_meta(Rooms.PLAN_META, []).size() > 1


func _shell_wall_cards(floor_only: bool) -> void:
	var labels := ["Сдвинуть край", "Разделить край", "Сдвинуть секцию"] if floor_only else \
		["Сдвинуть стену", "Разделить стену", "Сдвинуть секцию"]
	var operation := _choice_card("Действие", labels, mini(_contour_operation, 2))
	operation.name = "ContourOperation"
	operation.item_selected.connect(func(value: int):
		_contour_operation = value
		_contour_wall_drag.clear()
		_contour_edge.clear()
		_message("Щёлкните по линии, чтобы разделить её." if value == 1 else "Потяните выбранную линию поперёк её направления.")
		_plugin.update_overlays())


func _room_shell_wall_input(camera: Camera3D, event: InputEventMouse, layout: Dictionary, click: bool) -> int:
	var intercept := _road_drag_ground(camera, event.position, null, layout.level)
	var local := Vector2.INF
	if intercept.is_finite(): local = layout.grid.affine_inverse() * intercept
	if _contour_wall_drag.is_empty():
		_contour_edge = _contour_edge_at(layout, camera, event.position)
		if _contour_operation == 1 and not _contour_edge.is_empty():
			var edge: int = _contour_edge.index
			var outline: PackedVector2Array = layout.points
			var first := outline[edge]
			var last := outline[(edge + 1) % outline.size()]
			_contour_edge.point = first.move_toward(last, snappedf(first.distance_to(_contour_edge.point), BUILD_GRID_FINE))
			var wall := layout.piece.get_node_or_null(NodePath(Site.contour_wall_name(Site.contour_ids(layout.contour)[edge]))) as Node3D
			if wall != null:
				var cut := Site.contour_wall_station(outline, edge, _contour_edge.point) - float(wall.get_meta(Site.CONTOUR_WALL_CUT, 0.0))
				_contour_edge.error = _facade_split_error(wall, cut)
		_plugin.update_overlays()
		if not click or not event.pressed: return EditorPlugin.AFTER_GUI_INPUT_PASS
		if _contour_edge.is_empty() or not local.is_finite():
			_select_contour_lot(camera, event.position)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _contour_operation == 1:
			if _contour_edge.get("error", "").is_empty(): _edit_contour_point(layout, _contour_edge.index, _contour_edge.point)
			else: _message(_contour_edge.error)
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
			draft.move = Rooms.slide_shell_wall(layout.points, draft.edge, offset, _contour_operation == 2)
			_message(draft.move.get("error", "Сдвиг %.2f м · Отпустите, чтобы применить." % offset))
	_plugin.update_overlays()
	if click and not event.pressed:
		_contour_wall_drag = {}
		if local.is_finite() and not is_zero_approx(float(draft.offset)) and not draft.move.has("error"):
			var plan := _site.read_plan()
			var road := _site.road_for_lot(plan.regions, layout.lot)
			var result := _site.move_room_house_wall(layout.lot, road, layout.piece, draft.edge, draft.offset, _contour_operation == 2)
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
		if not _open_contour_path.is_empty(): message = "Потяните точку или выберите операцию в настройках."
	_refresh_cards()
	if _selected.is_empty():
		message = "Сначала выберите размеченный участок."
	elif _contour_layout().is_empty():
		message = "Для нового контура выберите свободный участок. Для готового дома откройте «Корпус по размерам → Изменить контур»."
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
		if points.size() < 3: _message("Поставьте хотя бы три точки контура пола.")
		else: _set_upper_floor_outline(layout, points)
		return
	if layout.storey == CONTOUR_ROOF_LEVEL:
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
	var contour := Site.contour_storey(base, layout.storey)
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
	if layout.saved.get(Site.HOUSE_PHASE, -1) == Site.HousePhase.FLOOR and contour.ids.size() != points.size():
		contour.erase("ids")
	var styles: Dictionary = layout.saved.merged({Site.CONTOUR: base}, true)
	if layout.storey == 1 and is_finite(_pending_wall_height) and Site.contour_storey(layout.saved[Site.CONTOUR], 1).is_empty():
		styles.floor_heights_m = PackedFloat32Array([Site.Plot.storey_height(styles, 0), _pending_wall_height])
	if house == null and _tool == "house_floor":
		styles[Site.HOUSE_PHASE] = Site.HousePhase.FLOOR
	var plan := _site.read_plan()
	var road := _site.road_for_lot(plan.regions, layout.lot)
	_install_contour(layout, _site.make_house(layout.lot, road, styles, house),
		"Разметить пол дома" if _tool == "house_floor" else "Изменить контур дома")


func _advance_house_phase(phase: int, draft := {}) -> void:
	var current := _site.find_piece(Site.HOUSE, _selected)
	if current == null: return
	var styles: Dictionary = current.get_meta(Site.STYLES, {}).duplicate(true)
	if not styles.has(Site.HOUSE_PHASE) or int(styles[Site.HOUSE_PHASE]) >= phase: return
	if phase == Site.HousePhase.ROOF and Site.roof_waits_for_upper_walls(styles):
		_message("Поставьте стены второго этажа перед крышей.")
		return
	var plan := _site.read_plan()
	var index: int = plan.index_of(_selected)
	if index < 0: return
	var lot: Dictionary = plan.regions[index]
	styles.merge(draft, true)
	styles[Site.HOUSE_PHASE] = phase
	var result := _site.make_house(lot, _site.road_for_lot(plan.regions, lot), styles, current)
	if result.has("node") and phase == Site.HousePhase.WALLS and not result.node.has_meta(Rooms.SHELL_META):
		var shell := result.node as Node3D
		result = _site.with_shared_interior(shell)
		shell.free()
	var action := "Поднять наружные стены" if phase == Site.HousePhase.WALLS else "Добавить крышу"
	_install_contour({"piece": current, "closed": true}, result, action)
	if result.has("node") and phase == Site.HousePhase.WALLS: _set_tool("room_split")


func _open_floor_knife() -> void:
	var layout := _contour_layout()
	if layout.is_empty() or layout.piece == null: return
	if not layout.piece.has_meta(Rooms.SHELL_META):
		var draft := _site.with_shared_interior(layout.piece)
		_install_contour(layout, draft, "Подготовить разметку пола")
		if draft.has("error"): return
	_set_tool("room_split")


func _set_upper_floor_outline(layout: Dictionary, points: PackedVector2Array) -> void:
	var styles: Dictionary = layout.saved.duplicate(true)
	var contour: Dictionary = styles[Site.CONTOUR]
	if layout.storey == 2:
		contour[Site.THIRD_STOREY].deck = points.duplicate()
	elif points.is_empty():
		contour.erase(Site.UPPER_FLOOR)
		contour[Site.UPPER_FLOOR_ENABLED] = true
	else:
		contour[Site.UPPER_FLOOR] = points.duplicate()
	if styles == layout.saved: return
	var plan := _site.read_plan()
	var road := _site.road_for_lot(plan.regions, layout.lot)
	var built := _site.make_house(layout.lot, road, styles, layout.piece)
	if built.has("node"): _redraw_upper_floor = false
	_install_contour(layout, built, "Изменить пол %d-го этажа" % (layout.storey + 1))


func _create_third_storey() -> void:
	var layout := _contour_layout()
	if not layout.has("saved") or not layout.saved.has(Site.CONTOUR): return
	var styles: Dictionary = layout.saved.duplicate(true)
	var third := Site.third_storey_from_second(styles)
	if third.is_empty(): return
	styles[Site.CONTOUR][Site.THIRD_STOREY] = third
	var plan := _site.read_plan()
	var road := _site.road_for_lot(plan.regions, layout.lot)
	var built := _site.make_house(layout.lot, road, styles, layout.piece)
	_install_contour(layout, built, "Добавить третий этаж")
	if built.has("node"):
		_set_contour_storey(2)
		_set_upper_floor_mode(false)
		_message("Третий этаж создан. Перетащите углы его стен или выберите пол для отдельной правки.")


func _install_contour(layout: Dictionary, built: Dictionary, house_action := "Изменить контур дома") -> void:
	if built.has("error"):
		_message(built.error)
		_refresh_cards()
		return
	var piece := layout.piece as Node3D
	var node := built.node as Node3D
	var action := house_action if piece != null else "Построить дом по контуру"
	if piece == null and _tool == "house_floor": action = "Разметить пол дома"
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
	if piece == null and _tool == "house_floor":
		_message("Пол готов. Выберите высоту и нажмите «Поднять наружные стены».")
	else:
		_message("Правка применена · Ctrl + Z отменяет · Ctrl + S сохраняет сцену.")


func _next_open_contour_name() -> String:
	var index := 1
	while _site.props.has_node(NodePath("ОградаПоТочкам%d" % index)): index += 1
	return "ОградаПоТочкам%d" % index


func _draw_grid_segment(overlay: Control, camera: Camera3D, a: Vector3, b: Vector3, color: Color, width := 1.0) -> void:
	if not a.is_finite() or not b.is_finite() or camera.is_position_behind(a) or camera.is_position_behind(b): return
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
	if _upper_floor_cover_mode:
		_draw_upper_floor_cover(overlay, camera, layout)
		return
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
		if layout.storey == CONTOUR_ROOF_LEVEL and closed: error = Site.contour_roof_error(layout.lot, layout.saved, points, true)
		elif layout.floor_mode and closed: error = Site.upper_floor_error(layout.lot, layout.saved, points, layout.storey)
		elif layout.storey == 2 and closed and error.is_empty() and not Geometry2D.clip_polygons(points, layout.footprint).is_empty():
			error = "Стены выходят за пол."
		if not error.is_empty() or not Geometry2D.is_point_in_polygon(_contour_cursor, boundary):
			color = Color("f18b78")
		elif closed and _contour_vertex >= 0 and Geometry2D.is_polygon_clockwise(points) != Geometry2D.is_polygon_clockwise(layout.points):
			color = Color("f18b78")
	var route := points
	if closed and layout.storey < CONTOUR_ROOF_LEVEL and float(layout.contour.get("corner_radius", 0.0)) > 0.0:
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
	if layout.storey == CONTOUR_ROOF_LEVEL and _contour_operation == 4:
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
	if layout.storey == CONTOUR_ROOF_LEVEL and _contour_operation == 3 and _roof_straight_from >= 0 and _roof_straight_from < points.size():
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
			var minimum := 0.25 if layout.storey == CONTOUR_ROOF_LEVEL else Site.CONTOUR_MIN_EDGE
			var fits := _contour_operation == 3 or minf(at.distance_to(points[edge]), at.distance_to(points[(edge + 1) % points.size()])) >= minimum - 0.001
			if fits and closed and layout.storey != CONTOUR_ROOF_LEVEL and not layout.floor_mode \
					and layout.saved.get(Site.HOUSE_PHASE, -1) != Site.HousePhase.FLOOR:
				var contour := Site.contour_storey(layout.saved[Site.CONTOUR], layout.storey)
				var wall := layout.piece.get_node(NodePath(Site.contour_wall_name(Site.contour_ids(contour)[edge], layout.storey))) as Node3D
				var cut := Site.contour_wall_station(points, edge, at) - float(wall.get_meta(Site.CONTOUR_WALL_CUT, 0.0))
				fits = Facade.wall_split_error(wall, cut).is_empty()
			_draw_wall_handle(overlay, camera, _contour_world(layout, at), SELECTED if fits else Color("f18b78"))


func _lot_placement_cards() -> void:
	var mode := _choice_card("Размещение", ["Вдоль улицы", "Свободно по сетке", "Контур по точкам"], int(_choices.get("lot_placement", 0)))
	mode.name = "LotPlacement"
	mode.item_selected.connect(func(index: int):
		_clear_lot_corners()
		_lot_outline_draft.clear()
		_lot_zones.clear()
		_lot_zone_key.clear()
		_choices.lot_placement = index
		if index == 1: _choices.lot = Site.GRIDS.size()
		_lot_preview = {}
		_refresh_cards()
		_message(_lot_hint())
		_plugin.update_overlays())
	if _choices.get("lot_placement", 0) != 1: return
	var turn := _choice_card("Поворот участка", ["0°", "90°", "180°", "270°"], int(_choices.get("lot_turn", 0)))
	turn.name = "LotTurn"
	turn.item_selected.connect(func(index: int):
		_choices.lot_turn = index
		_lot_preview = {}
		_plugin.update_overlays())


func _lot_uses_corners() -> bool:
	return _tool == "lot" and _lot_edit.is_empty() and _choices.get("lot_placement", 0) == 1 \
		and _choices.get("lot", 0) == Site.GRIDS.size()


func _lot_hint() -> String:
	if _lot_draws_outline():
		return "Поставьте углы участка. Щёлкните по первой точке или нажмите Enter, чтобы замкнуть контур."
	if _lot_uses_corners():
		return "Щёлкните по двум углам участка или протяните прямоугольник. Esc отменяет разметку."
	if _choices.get("lot_placement", 0) == 1:
		return "Щёлкните, чтобы поставить участок выбранного размера."
	return INSTRUCTIONS.lot


func _lot_draws_outline() -> bool:
	return _tool == "lot" and _lot_edit.is_empty() and _choices.get("lot_placement", 0) == 2


func _lot_control_position(point: Vector2) -> Vector3:
	return _site.construction_global_surface(point) + Vector3.UP * 0.12


func _plain_point_click(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
		and not event.alt_pressed and not event.shift_pressed and not event.is_command_or_control_pressed() \
		and not event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE)


func _loop_start_hit(camera: Camera3D, pixel: Vector2, first: Vector3) -> bool:
	return first.is_finite() and not camera.is_position_behind(first) \
		and camera.unproject_position(first).distance_squared_to(pixel) <= 169.0


func _draw_loop_start(overlay: Control, camera: Camera3D, first: Vector3, color: Color) -> bool:
	if not first.is_finite() or camera.is_position_behind(first): return false
	var pointed := _loop_start_hit(camera, _cursor_pixel, first)
	var screen := camera.unproject_position(first)
	overlay.draw_circle(screen, 9.0, color, false, 2.0, true)
	if pointed: _draw_overlay_marker(overlay, screen, color, "Замкнуть контур")
	return pointed


func _lot_outline_click(point: Vector2) -> void:
	if _lot_outline_draft.is_empty():
		var existing := _site.lot_at(_site.read_plan().regions, point)
		if not existing.is_empty():
			_select_lot_edit(existing)
			return
	if _lot_outline_draft.size() >= 3 and point.distance_to(_lot_outline_draft[0]) < 0.75:
		_commit_lot_outline()
	elif _lot_outline_draft.size() < 24 and (_lot_outline_draft.is_empty() or point.distance_to(_lot_outline_draft[-1]) >= 1.0):
		_lot_outline_draft.append(point)
		_message(_lot_hint())


func _commit_lot_outline() -> void:
	if _lot_outline_draft.size() < 3:
		_message("Поставьте хотя бы три точки контура.")
		return
	var plan := _site.read_plan()
	_create_lot(plan, _site.make_lot_from_outline(_next_id(plan, "lot"), plan.regions, _lot_outline_draft))


func _update_lot_zones(point: Vector2) -> void:
	if _choices.get("lot_placement", 0) != 0: return
	var plan: Resource = Site.Plan.read(_site.map)
	if plan == null: return
	var road := _road_at(plan, point, [], true)
	if road.is_empty(): road = _site.closest_road(plan.regions, point)
	var style: int = _choices.get("lot", 0)
	var key := [plan, road.get("id", ""), style, _custom_lot]
	if key == _lot_zone_key: return
	_lot_zone_key = key
	_lot_zones.clear()
	if not road.is_empty(): _lot_zone_timer.start()


func _build_lot_zones() -> void:
	if not _active or _tool != "lot" or not _lot_edit.is_empty() or _lot_zone_key.is_empty() \
			or _choices.get("lot_placement", 0) != 0 or _lot_zone_key[1].is_empty():
		return
	var plan: Resource = Site.Plan.read(_site.map)
	if plan != _lot_zone_key[0]: return
	_lot_zones = _site.propose_quarter(_lot_zone_key[1], plan, _lot_zone_key[2], false, _lot_zone_key[3])
	_plugin.update_overlays()


func _clear_lot_corners() -> void:
	_lot_corner = Vector2.INF
	_lot_press = Vector2.INF
	_lot_press_confirms = false
	_lot_corner_error = ""


func _lot_corner_input(event: InputEventMouse, previous: Vector2) -> int:
	if event is InputEventMouseMotion:
		if _lot_corner.is_finite() and _pointer.is_finite() and _pointer != previous:
			var plan := _site.read_plan()
			var result := _draft_corner_lot("preview", plan.regions)
			_lot_corner_error = result.get("error", "")
			_message(_lot_corner_error if not _lot_corner_error.is_empty() else
				"Подтвердите противоположный угол. Esc отменяет разметку.")
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	var click := event as InputEventMouseButton
	if click.pressed and _pointer.is_finite():
		_lot_press_confirms = _lot_corner.is_finite()
		if not _lot_press_confirms:
			var saved := _site.lot_at(_site.read_plan().regions, _pointer)
			if not saved.is_empty():
				_select_lot_edit(saved)
				_plugin.update_overlays()
				return EditorPlugin.AFTER_GUI_INPUT_STOP
			_lot_corner = _pointer
			_message("Выберите противоположный угол. Esc отменяет разметку.")
		_lot_press = click.position
	elif not click.pressed:
		var confirms := _lot_press_confirms or _lot_press.distance_squared_to(click.position) >= 36.0
		_lot_press = Vector2.INF
		if confirms and _pointer.is_finite():
			var plan := _site.read_plan()
			var result := _draft_corner_lot(_next_id(plan, "lot"), plan.regions)
			_lot_corner_error = result.get("error", "")
			_create_lot(plan, result)
	_plugin.update_overlays()
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _draft_corner_lot(id: String, regions: Array) -> Dictionary:
	return _site.make_lot_from_corners(id, regions, _lot_corner, _pointer, int(_choices.get("lot_turn", 0)))


func _draft_lot(id: String, regions: Array, point: Vector2, style: int) -> Dictionary:
	if _choices.get("lot_placement", 0) == 0 and not _lot_zone_key.is_empty() \
			and _lot_zone_key[0] == Site.Plan.read(_site.map) and _lot_zone_key[2] == style and _lot_zone_key[3] == _custom_lot:
		for candidate in _lot_zones:
			if Site.Math.plot_has_point(candidate, point):
				var lot := candidate.duplicate(true)
				lot.id = id
				return {"region": lot}
	return _site.make_lot(id, regions, point, style, _custom_lot,
		_choices.get("lot_placement", 0) == 1, int(_choices.get("lot_turn", 0)))


func _create_lot(plan: Resource, result: Dictionary) -> void:
	if result.has("error"):
		_message(result.error)
		return
	plan.regions.append(result.region)
	if _commit("Разметить участок", plan):
		_selected = result.region.id
		_lot_preview.clear()
		_clear_lot_corners()
		_lot_outline_draft.clear()
		_refresh_cards()
		_message("Участок готов. Выберите границу, вход, ограду или разметку пола справа.")


func _selected_lot(plan: Resource) -> Dictionary:
	if plan == null: return {}
	var index: int = plan.index_of(_selected)
	if index < 0 or plan.regions[index].kind != "construction": return {}
	return plan.regions[index]


func _lot_context_cards(lot: Dictionary) -> void:
	var row := HBoxContainer.new()
	var labels := ["Граница", "Вход", "Ограда"]
	var names := ["LotBoundary", "LotEntrance", "LotFence"]
	var commands := [_open_lot_boundary.bind(LotEdit.POINTS), _open_lot_boundary.bind(LotEdit.ENTRANCE), _open_lot_fence]
	var active := -1
	if _tool == "lot_fence": active = 2
	elif not _lot_edit.is_empty(): active = int(_lot_edit_mode == LotEdit.ENTRANCE)
	for index in labels.size():
		var button := _button(labels[index], "WorkshopSegmentButton")
		button.name = names[index]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.set_pressed_no_signal(index == active)
		button.pressed.connect(func():
			button.set_pressed_no_signal(index == active)
			commands[index].call())
		row.add_child(button)
	_cards.add_child(row)
	var house := _site.find_piece(Site.HOUSE, lot.id)
	var house_button := _button("Разметить пол" if house == null else "Открыть дом", "WorkshopSegmentButton", "CSGBox3D")
	house_button.name = "LotHouse"
	house_button.pressed.connect(_open_lot_house)
	_cards.add_child(house_button)
	_tool_dock.actions.text = "Действия с участком"
	_tool_dock.add_action("Оформить край участка", _open_roadside_tool.bind(2))
	if not _lot_edit.is_empty() or _tool == "lot_fence":
		_tool_dock.add_action("Новый участок", _start_new_lot)
	if not _lot_edit.is_empty(): _tool_dock.add_action("Удалить участок", _remove_lot)


func _lot_navigation_allowed() -> bool:
	if _lot_corner.is_finite():
		_message("Завершите разметку участка или нажмите Esc.")
		return false
	if not _lot_edit.is_empty():
		var saved := _selected_lot(Site.Plan.read(_site.map))
		if saved != _lot_edit or not _lot_edit_motion.is_equal_approx(Transform2D.IDENTITY):
			_message("Примените правку участка или нажмите Esc.")
			return false
	return true


func _open_lot_boundary(mode: int) -> void:
	if not _lot_edit.is_empty():
		_set_lot_edit_mode(mode)
		return
	if not _lot_navigation_allowed(): return
	var lot := _selected_lot(Site.Plan.read(_site.map))
	if _tool != "lot": _set_tool("lot")
	_select_lot_edit(lot, mode)
	_plugin.update_overlays()


func _open_lot_fence() -> void:
	if not _lot_navigation_allowed(): return
	_load_lot_fence_options()
	_set_tool("lot_fence")


func _open_lot_house() -> void:
	if not _lot_navigation_allowed(): return
	if _selected_lot(_site.read_plan()).is_empty(): return
	_house_from_lot = _selected
	_set_mode(1)


func _start_new_lot() -> void:
	if not _lot_navigation_allowed(): return
	if _tool != "lot": _set_tool("lot")
	_select_lot_edit({})
	_plugin.update_overlays()


func _set_lot_edit_mode(mode: int) -> void:
	_lot_edit_mode = mode
	_lot_edit_drag.clear()
	_lot_edit_edge.clear()
	_refresh_cards()
	_message(_lot_edit_hint())
	_plugin.update_overlays()


func _lot_cards() -> void:
	var free: bool = _lot_edit.get("free_placement", false)
	if _lot_edit_mode != LotEdit.ENTRANCE:
		var action := _choice_card("На карте", ["Двигать точки", "Добавить точку", "Перенести", "Повернуть"], _lot_edit_mode)
		action.name = "LotEditMode"
		action.set_item_disabled(LotEdit.INSERT, not free)
		action.tooltip_text = "Перенос и поворот перемещают участок и его постройки вместе."
		action.item_selected.connect(_set_lot_edit_mode)
	if not free and _lot_edit_mode != LotEdit.ENTRANCE:
		var unlock := _button("Свободный контур", "WorkshopSegmentButton", "GridMap")
		unlock.tooltip_text = "Переводит участок в свободное размещение. Калитка привязывается к границе участка."
		unlock.pressed.connect(_free_lot_edit)
		_cards.add_child(unlock)
	if _lot_edit_mode == LotEdit.ROTATE:
		var field := _numeric_card("Угол участка", rad_to_deg(Site.Math.plot_frame(_lot_edit).get_rotation()), -180, 180, 1, "°")
		field.name = "LotAngle"
		field.value_changed.connect(func(value: float):
			var before := _lot_with_frame(_lot_edit)
			var after := Site.Math.rotate_plot(before, deg_to_rad(value))
			_update_lot_motion(before, after, _lot_edit_motion)
			_lot_edit = after
			_check_lot_draft(true))
	if _lot_edit_mode == LotEdit.POINTS and not _lot_edit.has("plot_outline_m"):
		var size := Vector2i(Site.Math.plot_rect(_lot_edit).size)
		for axis in 2:
			var field := _numeric_card("Ширина участка" if axis == 0 else "Глубина участка", size[axis],
				Site.LOT_MIN_SIZE, Site.LOT_MAX_SIZE, 1, "м")
			field.value_changed.connect(_resize_lot_edit.bind(axis))
	if _lot_edit_mode == LotEdit.ENTRANCE:
		if free: _lot_gate_cards()
		else: _lot_road_entrance_card()
	var apply := _button("Применить участок", "WorkshopCardButton", "GridMap")
	apply.pressed.connect(_commit_lot_edit)
	_cards.add_child(apply)


func _lot_road_entrance_card() -> void:
	var entrance := _numeric_card("Вход вдоль улицы", float(_lot_edit.get("entrance_fraction", 0.5)) * 100, 1, 99, 1, "%")
	entrance.tooltip_text = "Маркер в 3D показывает положение входа."
	entrance.value_changed.connect(func(value: float):
		_lot_edit.entrance_fraction = value / 100.0
		_check_lot_draft(true))


func _lot_gate_cards() -> void:
	var action := _choice_card("Действие в 3D", ["Переместить вход", "Добавить вход", "Удалить вход", "Связать с дорогой"], _lot_gate_mode)
	action.item_selected.connect(func(index: int):
		_lot_gate_mode = index
		_refresh_cards()
		_message(_lot_edit_hint()))
	var gates := Site.Math.free_plot_gates(_lot_edit)
	if not gates.is_empty() and _lot_gate_mode in [0, 2, 3]:
		_lot_gate_index = clampi(_lot_gate_index, 0, gates.size() - 1)
		var labels: Array[String] = []
		for index in gates.size(): labels.append("Вход %d" % (index + 1))
		var gate := _choice_card("Калитка", labels, _lot_gate_index)
		gate.item_selected.connect(func(index: int):
			_lot_gate_index = index
			_plugin.update_overlays())
	if not str(_lot_edit.get("frontage_road", "")).is_empty():
		var detach := _button("Отвязать от дороги", "WorkshopSegmentButton")
		detach.pressed.connect(func():
			_lot_edit.frontage_road = ""
			_check_lot_draft(true)
			_refresh_cards())
		_cards.add_child(detach)


func _lot_edit_hint() -> String:
	if _lot_edit_mode == LotEdit.ENTRANCE and _lot_edit.get("free_placement", false):
		var hints := ["Щёлкните по границе для нового положения входа.", "Щёлкните по границе, чтобы добавить вход.",
			"Щёлкните по маркеру калитки для удаления.", "Выберите калитку справа, затем щёлкните по дороге."]
		return hints[_lot_gate_mode] + " Enter применяет правку, Esc отменяет."
	var hints := ["Потяните точку границы.", "Щёлкните по ребру, чтобы добавить точку.",
		"Потяните метку в центре, чтобы перенести участок с постройками.",
		"Потяните метку или введите угол поворота участка с постройками.", "Щёлкните по месту для входа."]
	return hints[_lot_edit_mode] + " Enter применяет правку, Esc отменяет."


func _lot_with_frame(lot: Dictionary) -> Dictionary:
	var next := lot.duplicate(true)
	if not next.has("plot_frame"):
		var rect := Site.Math.plot_rect(lot)
		next.plot_frame = Transform2D(0.0, rect.position)
		next.plot_size_m = Vector2i(rect.size)
	return next


func _free_lot_edit() -> void:
	var road := _site.road_for_lot(_site.read_plan().regions, _lot_edit)
	var old_entry := Site.Math.street_frontage(road, _lot_edit)
	_lot_edit = _lot_with_frame(_lot_edit)
	_lot_edit.free_placement = true
	_lot_edit.frontage_road = ""
	if not old_entry.is_empty(): _lot_edit.merge(Site.Math.free_entrance_at(_lot_edit, old_entry.approach[0]), true)
	_check_lot_draft(true)
	_refresh_cards()
	if _lot_edit_error.is_empty():
		_message("Свободный контур подготовлен. Выберите место входа на границе и примените правку.")


func _cancel_lot_edit() -> void:
	if not _lot_edit_drag.is_empty():
		_lot_edit = _lot_edit_drag.before
		_lot_edit_motion = _lot_edit_drag.motion
		_lot_edit_drag.clear()
		_check_lot_draft(true)
		_refresh_cards()
		return
	var plan := _site.read_plan()
	var index: int = plan.index_of(_lot_edit.id)
	var saved: Dictionary = plan.regions[index] if index >= 0 else {}
	_select_lot_edit(saved if saved != _lot_edit else {})
	_plugin.update_overlays()


func _lot_handles() -> PackedVector2Array:
	var outline := Site.Math.plan_controls(_lot_edit)
	if _lot_edit_mode == LotEdit.POINTS: return outline
	var frame := Site.Math.plot_frame(_lot_edit)
	var bounds := Site.Math.outline_rect(Site.Math.plot_outline(_lot_edit))
	var center := frame * bounds.get_center()
	if _lot_edit_mode == LotEdit.ROTATE:
		return PackedVector2Array([center + frame.x * (bounds.size.x * 0.5 + 1.0)])
	return PackedVector2Array([center])


func _lot_handle(camera: Camera3D, pixel: Vector2) -> int:
	var positions := PackedVector3Array()
	for at in _lot_handles(): positions.append(_site.construction_global_surface(at) + Vector3.UP * 0.12)
	return _point_handle_at(camera, positions, pixel)


func _lot_insert_candidate(camera: Camera3D, pixel: Vector2, point: Vector2) -> Dictionary:
	var outline := Site.Math.plan_controls(_lot_edit)
	var distance := 13.0
	var hit := {}
	for edge in outline.size():
		var a := outline[edge]
		var b := outline[(edge + 1) % outline.size()]
		var first := _site.construction_global_surface(a)
		var last := _site.construction_global_surface(b)
		if not first.is_finite() or not last.is_finite() or camera.is_position_behind(first) or camera.is_position_behind(last): continue
		var near := Geometry2D.get_closest_point_to_segment(pixel, camera.unproject_position(first), camera.unproject_position(last))
		if near.distance_to(pixel) >= distance: continue
		var station := snappedf((point - a).dot(a.direction_to(b)), 0.25)
		if station < 1.0 or station > a.distance_to(b) - 1.0: continue
		distance = near.distance_to(pixel)
		hit = {"index": edge, "point": a.move_toward(b, station)}
	return hit


func _lot_edit_input(camera: Camera3D, event: InputEventMouse, point: Vector2) -> int:
	var stop := EditorPlugin.AFTER_GUI_INPUT_STOP
	var passthrough := EditorPlugin.AFTER_GUI_INPUT_PASS
	if event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE): return passthrough
	if _lot_edit_mode == LotEdit.INSERT and point.is_finite():
		_lot_edit_edge = _lot_insert_candidate(camera, event.position, point)
	if not _lot_edit_drag.is_empty():
		var at := point
		if _lot_edit_drag.has("plane_y"):
			at = _road_drag_ground(camera, event.position, null, _lot_edit_drag.plane_y)
		if at.is_finite(): _drag_lot_edit(at)
		if event is InputEventMouseButton and not event.pressed:
			_lot_edit_drag.clear()
			_check_lot_draft(true)
			_refresh_cards()
		return stop
	_plugin.update_overlays()
	if not event is InputEventMouseButton or not event.pressed or not point.is_finite(): return passthrough
	if event.shift_pressed or _lot_edit_mode == LotEdit.ENTRANCE:
		_pick_lot_entrance(point)
	elif _lot_edit_mode == LotEdit.INSERT:
		if not _lot_edit_edge.is_empty(): _insert_lot_point()
	else:
		var handle := _lot_handle(camera, event.position)
		if handle >= 0:
			_lot_edit_drag = {"before": _lot_edit.duplicate(true), "point": point, "handle": handle, "motion": _lot_edit_motion}
			if _lot_edit_mode == LotEdit.ROTATE:
				var height := _site.construction_global_surface(_lot_handles()[handle]).y + 0.12
				var at := _road_drag_ground(camera, event.position, null, height)
				if at.is_finite():
					_lot_edit_drag.point = at
					_lot_edit_drag.plane_y = height
		elif _lot_edit_source != null:
			var index: int = _lot_edit_source.index_of(_lot_edit.id)
			if index >= 0 and _lot_edit_source.regions[index] == _lot_edit:
				var target := _site.lot_at(_lot_edit_source.regions, point)
				if not target.is_empty() and target.id != _lot_edit.id: _select_lot_edit(target)
	return stop


func _drag_lot_edit(point: Vector2) -> void:
	var before: Dictionary = _lot_edit_drag.before
	var delta: Vector2 = point - _lot_edit_drag.point
	var next := _lot_with_frame(before)
	if _lot_edit_mode == LotEdit.ROTATE:
		var frame := Site.Math.plot_frame(before)
		var center := frame * Site.Math.outline_rect(Site.Math.plot_outline(before)).get_center()
		var angle := (Vector2(_lot_edit_drag.point) - center).angle_to(point - center) + frame.get_rotation()
		var degrees := wrapf(snappedf(rad_to_deg(angle), 1.0), -180.0, 180.0)
		next = Site.Math.rotate_plot(next, deg_to_rad(degrees))
	elif _lot_edit_mode == LotEdit.POINTS and before.get("free_placement", false):
		var local := Site.Math.plot_frame(next).basis_xform_inv(delta).snapped(Vector2.ONE)
		if local.is_zero_approx(): next = before
		else:
			var outline := Site.Math.plot_outline(next)
			outline[_lot_edit_drag.handle] += local
			Site.Math.set_plot_outline(next, outline)
	else:
		next = Site.Math.plan_edit(next, _lot_edit_drag.handle, delta, _lot_edit_mode == LotEdit.MOVE)
	if _lot_edit_mode in [LotEdit.MOVE, LotEdit.ROTATE]:
		_update_lot_motion(_lot_with_frame(before), next, _lot_edit_drag.motion)
	if next != _lot_edit:
		_lot_edit = next
		_check_lot_draft(false)


func _update_lot_motion(before: Dictionary, after: Dictionary, starting: Transform2D) -> void:
	var from := Site.Math.plot_frame(before)
	var to := Site.Math.plot_frame(after)
	_lot_edit_motion = to * from.affine_inverse() * starting if not from.is_equal_approx(to) else starting


func _insert_lot_point() -> void:
	var gates := Site.Math.free_plot_gates(_lot_edit)
	var positions := PackedVector2Array()
	for gate: Dictionary in gates: positions.append(Site.Math.free_gate_center(_lot_edit, gate))
	var draft := _lot_with_frame(_lot_edit)
	var points := Site.Math.plot_outline(draft)
	points.insert(_lot_edit_edge.index + 1, Site.Math.plot_frame(draft).affine_inverse() * Vector2(_lot_edit_edge.point))
	Site.Math.set_plot_outline(draft, points)
	var updated: Array[Dictionary] = []
	for point in positions:
		var entrance := Site.Math.free_entrance_at(draft, point)
		var gate := {"edge": entrance.get("entrance_edge", -1), "fraction": entrance.get("entrance_fraction", 0.5)}
		if Site.Math.free_gate_center(draft, gate).distance_to(point) > 0.1:
			_message("Точка делит проём калитки. Выберите другое место на ребре.")
			return
		updated.append(gate)
	_store_free_lot_gates(draft, updated)
	_lot_edit = draft
	_lot_edit_edge.clear()
	_check_lot_draft(true)


func _check_lot_draft(full: bool) -> void:
	var error := Site.Math.plot_outline_error(_lot_edit.plot_outline_m) if _lot_edit.has("plot_outline_m") else ""
	if full and error.is_empty() and _lot_edit_source != null:
		var regions: Array = _lot_edit_source.regions
		var index: int = _lot_edit_source.index_of(_lot_edit.id)
		if index >= 0:
			var road := _site.road_for_lot(regions, _lot_edit)
			error = _prepare_lot_edit(regions, regions[index], _lot_edit, road).get("error", "")
	_lot_edit_error = error
	_message(error if not error.is_empty() else _lot_edit_hint())
	_plugin.update_overlays()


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
		_pick_free_lot_entrance(point)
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
	_check_lot_draft(true)
	_refresh_cards()


func _pick_free_lot_entrance(point: Vector2) -> void:
	var gates := Site.Math.free_plot_gates(_lot_edit).duplicate(true)
	var mode := _lot_gate_mode if _lot_edit_mode == LotEdit.ENTRANCE else 0
	var index := clampi(_lot_gate_index, 0, maxi(0, gates.size() - 1))
	var road_id: String = _lot_edit.get("frontage_road", "")
	if mode == 2:
		var distance := 1.0
		var picked := -1
		for gate_index in gates.size():
			var candidate := point.distance_to(Site.Math.free_gate_center(_lot_edit, gates[gate_index]))
			if candidate < distance:
				distance = candidate
				picked = gate_index
		if picked < 0:
			_message("Щёлкните по маркеру входа.")
			return
		gates.remove_at(picked)
		if picked == 0: road_id = ""
	elif mode == 3:
		if gates.is_empty():
			_message("Сначала добавьте вход на границе участка.")
			return
		var plan := _site.read_plan()
		var road := _road_at(plan, point, [], true)
		if road.is_empty():
			_message("Щёлкните по покрытию нужной дороги.")
			return
		var center := Site.Math.free_gate_center(_lot_edit, gates[index])
		var curve := Site.Math.road_curve(road)
		var target := curve.get_closest_point(center)
		var test := _lot_edit.merged({"free_gates": [gates[index]]}, true)
		var frontage := Site.Math.street_frontage(road, test)
		if frontage.is_empty() or (target - center).length() > 12.0 \
				or center.direction_to(target).dot(frontage.gate_axis) <= 0.45:
			_message("Выберите дорогу перед калиткой, не дальше 12 м.")
			return
		var primary: Dictionary = gates.pop_at(index)
		gates.push_front(primary)
		_lot_gate_index = 0
		road_id = road.id
	else:
		var entrance := Site.Math.free_entrance_at(_lot_edit, point)
		if entrance.is_empty():
			_message("Выберите сторону, на которой помещается калитка.")
			return
		var gate := {"edge": entrance.entrance_edge, "fraction": entrance.entrance_fraction}
		if mode == 1 or gates.is_empty():
			if gates.size() >= 12:
				_message("На участке может быть до 12 входов.")
				return
			gates.append(gate)
			_lot_gate_index = gates.size() - 1
		else:
			gates[index] = gate
	_store_free_lot_gates(_lot_edit, gates)
	_lot_edit.frontage_road = road_id
	_check_lot_draft(true)
	_refresh_cards()


func _store_free_lot_gates(lot: Dictionary, gates: Array) -> void:
	lot.free_gates = gates
	if gates.is_empty():
		lot.erase("entrance_edge")
		lot.erase("entrance_fraction")
	else:
		lot.entrance_edge = gates[0].edge
		lot.entrance_fraction = gates[0].fraction


func _resize_lot_edit(value: float, axis: int) -> void:
	var rect := Site.Math.plot_rect(_lot_edit)
	var frame := Site.Math.plot_frame(_lot_edit)
	var size := Vector2i(rect.size)
	frame.origin = frame * rect.position
	if axis == 0: frame.origin += frame.x * (float(size.x) - value) * 0.5
	size[axis] = int(value)
	_lot_edit.plot_frame = frame
	_lot_edit.plot_size_m = size
	if not _lot_edit.has("free_gates") and not _lot_edit.has("entrance_fraction"): _lot_edit.entrance_fraction = 0.5
	_lot_edit.bounds = Site.Math.plot_bounds(frame, size)
	_check_lot_draft(true)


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
		_message(_lot_edit_hint())
		return
	var road := _site.road_for_lot(plan.regions, draft)
	var relocation := _prepare_lot_edit(plan.regions, saved, draft, road)
	var error: String = relocation.get("error", "")
	var changes: Array[Dictionary] = []
	var moving := not _lot_edit_motion.is_equal_approx(Transform2D.IDENTITY)
	var patch: Dictionary = relocation.get("patch", {})
	_site.restored_basement_ground = patch.get("before", {})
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
		if draft.has("free_gates") and draft.free_gates.is_empty():
			var approach := house.get_node_or_null("Подход")
			if approach != null: changes.append({"parent": house, "added": null, "removed": approach})
		elif moving:
			if relocation.rebuild_approach:
				error = _site.stage_lot_approach(house, draft, road, _lot_edit_motion, relocation, changes)
		else:
			var approach := _site.build_approach(house, road, draft)
			if approach == null: error = "От нового входа не получается провести сухой подход к двери."
			else:
				changes.append({"parent": house, "added": approach, "removed": house.get_node_or_null("Подход")})
				_site.stage_apron_connection(house, draft, approach, changes)
	_site.restored_basement_ground = {}
	if error.is_empty():
		plan.regions[index] = draft
		var errors: Array[String] = plan.validation_errors(_site.extent)
		if not errors.is_empty(): error = errors[0]
	_lot_edit_error = error
	if not error.is_empty():
		for change in changes:
			if change.added != null: change.added.free()
		_message(error)
	else:
		var records := _site.lot_motion_records(draft.id, _lot_edit_motion, relocation) if moving else {}
		var metadata: Array[Dictionary] = []
		metadata.assign(records.get("metadata", []))
		metadata.append({"node": _site.map, "key": Site.Plan.META, "value": plan})
		_commit_facade("Переместить участок с постройками" if moving else "Изменить участок",
			changes, metadata, [], moving, patch, {}, records.get("properties", []))
		_lot_edit_source = Site.Plan.read(_site.map)
		_lot_edit_motion = Transform2D.IDENTITY
		_message("Участок обновлён. Ctrl + Z отменяет правку.")
	_plugin.update_overlays()


func _prepare_lot_edit(regions: Array, saved: Dictionary, draft: Dictionary, road: Dictionary) -> Dictionary:
	var motion := _lot_edit_motion
	var moving := not motion.is_equal_approx(Transform2D.IDENTITY)
	var support := _site.lot_motion_support(saved, draft, motion) if moving else {}
	if support.has("error"): return support
	_site.restored_basement_ground = support.get("patch", {}).get("before", {})
	var error := _lot_edit_conflict(regions, saved, draft, road, motion)
	if error.is_empty() and moving:
		error = _site.lot_motion_ground_error(draft.id, motion, support.lift)
		if error.is_empty():
			var old_road := _site.road_for_lot(regions, saved)
			var old_gate := Site.Math.street_frontage(old_road, saved)
			var new_gate := Site.Math.street_frontage(road, draft)
			var gate_tracks := not old_gate.is_empty() and not new_gate.is_empty() \
				and (motion * Vector2(old_gate.approach[0])).distance_to(new_gate.approach[0]) < 0.12 \
				and (motion * Vector2(old_gate.approach[1])).distance_to(new_gate.approach[1]) < 0.12
			var house := _site.find_piece(Site.HOUSE, draft.id)
			var fence := _site.find_piece(Site.LOT_FENCE, draft.id)
			if not draft.get("free_placement", false) and (house != null or fence != null) and not gate_tracks:
				error = "В новом положении вход не совпадает с улицей. Для свободного переноса выберите «Свободный контур»."
			var approach := house.get_node_or_null("Подход") if house != null else null
			var route: PackedVector2Array = approach.get_meta("walk_points_m", PackedVector2Array()) if approach != null else PackedVector2Array()
			support.rebuild_approach = not gate_tracks or not _site.lot_route_supported(route, motion, support.lift)
	_site.restored_basement_ground = {}
	if not error.is_empty(): support.error = error
	return support


func _lot_edit_conflict(regions: Array, saved: Dictionary, draft: Dictionary, road: Dictionary, motion: Transform2D) -> String:
	if draft.has("plot_outline_m"):
		var shape_error := Site.Math.plot_outline_error(draft.plot_outline_m)
		if not shape_error.is_empty(): return shape_error
	if road.is_empty() and not draft.get("free_placement", false): return "Участку нужна улица для входа."
	if draft.has("free_gates"):
		var fence := _site.find_piece(Site.LOT_FENCE, draft.id)
		var stone := fence != null and int(fence.get_meta(Site.LOT_GATE_STYLE, 0)) == 2
		var perimeter := Site.Math.free_fence_layout(draft, Site.Math.STREET_GATE_WIDTH_M * 0.5 + (0.25 if stone else 0.16))
		if perimeter.has("error"): return perimeter.error
	if Site.Math.street_frontage(road, draft).is_empty() and not (draft.has("free_gates") and draft.free_gates.is_empty()):
		if not draft.get("free_placement", false) and not motion.is_equal_approx(Transform2D.IDENTITY):
			return "Улица недоступна из нового положения. Для свободного переноса выберите «Свободный контур»."
		return "Калитка не помещается. Выберите более длинную сторону или сдвиньте вход к её середине."
	var boundary := Site.Math.plan_controls(draft)
	var moving := not motion.is_equal_approx(Transform2D.IDENTITY)
	if not moving and boundary == Site.Math.plan_controls(saved): return ""
	var house := _site.find_piece(Site.HOUSE, draft.id)
	var yard := _site.open_contour_outlines(draft.id)
	if not Rect2i(Vector2i.ZERO, _site.extent).encloses(draft.bounds):
		return "Новая граница выходит за карту."
	for other: Dictionary in regions:
		if other.id == draft.id or not other.get("enabled", true): continue
		if not Rect2i(other.bounds).intersects(draft.bounds): continue
		if other.kind in ["road", "river"] and _road_crosses_lot(other, draft, regions):
			return "Новая граница пересекает «%s»." % other.name
		if other.kind in ["construction", "lake", "placement", "grove"] \
				and not Geometry2D.intersect_polygons(boundary, Site.Math.plan_controls(other)).is_empty():
			return "Новая граница пересекает «%s»." % other.name
	if not _site._quarter_lot_available(draft, _site._quarter_obstacles(draft.id, moving)):
		return "Новая граница заходит на объект или выходит за сухой рельеф."
	for outline in yard:
		if not Site.Math.plot_encloses(draft, motion * outline): return "Новая граница оставляет часть ограды за участком."
	if house != null and not _lot_contains_house(draft, house, motion):
		return "Дом вместе с крышей должен помещаться в новой границе."
	return ""


func _lot_contains_house(lot: Dictionary, house: Node3D, motion := Transform2D.IDENTITY) -> bool:
	var approach := house.get_node_or_null("Подход")
	var precise: bool = house.get_meta(Site.STYLES, {}).has(Site.CONTOUR)
	for mesh: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree(): continue
		if approach != null and approach.is_ancestor_of(mesh): continue
		var vertices := mesh.mesh.get_faces() if precise else PackedVector3Array()
		if vertices.is_empty():
			var box := mesh.get_aabb()
			for i in 8: vertices.append(box.get_endpoint(i))
		var projected := PackedVector2Array()
		for vertex in vertices:
			var point := motion * _site.coords(mesh.to_global(vertex))
			if not Site.Math.plot_has_point(lot, point, 0.01): return false
			if lot.has("plot_outline_m"): projected.append(point)
		if projected.size() >= 3:
			var hull := Geometry2D.convex_hull(projected)
			if hull.size() > 3 and not Site.Math.plot_encloses(lot, hull.slice(0, -1), 0.01): return false
	return true


func _draw_lot_edit(overlay: Control, camera: Camera3D) -> void:
	var road := _site.road_for_lot(_site.read_plan().regions, _lot_edit)
	var frontage := Site.Math.street_frontage(road, _lot_edit)
	var color := SELECTED if _lot_edit_error.is_empty() else Color("f18b78")
	_outline(overlay, camera, Site.Math.plan_controls(_lot_edit), color)
	var frame := Site.Math.plot_frame(_lot_edit)
	var outline := Site.Math.plot_outline(_lot_edit)
	if _lot_edit_error.is_empty():
		var world_at := func(point: Vector2) -> Vector3: return _site.construction_global_surface(frame * point) + Vector3.UP * 0.08
		_draw_build_grid(overlay, camera, Site.Math.outline_rect(outline), 1.0, world_at, outline)
	if _lot_edit_mode in [LotEdit.POINTS, LotEdit.MOVE, LotEdit.ROTATE]:
		for point in _lot_handles():
			var handle := _site.construction_global_surface(point) + Vector3.UP * 0.12
			if not handle.is_finite() or camera.is_position_behind(handle): continue
			if _lot_edit_mode == LotEdit.ROTATE:
				_draw_overlay_marker(overlay, camera.unproject_position(handle), color, "%.0f°" % rad_to_deg(frame.get_rotation()))
			else:
				_draw_wall_handle(overlay, camera, handle, color)
	if _lot_edit_mode == LotEdit.INSERT and not _lot_edit_edge.is_empty():
		var handle := _site.construction_global_surface(_lot_edit_edge.point) + Vector3.UP * 0.12
		if handle.is_finite(): _draw_wall_handle(overlay, camera, handle, SELECTED)
	var gate := Vector2.INF
	if not frontage.is_empty():
		gate = frontage.approach[0]
		_segment(overlay, camera, gate, frontage.approach[1], color, 0.0, 0.0, true)
	var house := _site.find_piece(Site.HOUSE, _lot_edit.id)
	if house != null:
		if not _lot_edit_motion.is_equal_approx(Transform2D.IDENTITY) and _lot_edit_source != null:
			var index: int = _lot_edit_source.index_of(_lot_edit.id)
			if index >= 0:
				var before: Dictionary = _lot_edit_source.regions[index]
				_outline(overlay, camera, _lot_edit_motion * _site.lot_house_outline(before, house), color)
		var door := _site.entrance_frame(house)
		if door != Transform3D.IDENTITY and gate.is_finite():
			var point := _lot_edit_motion * _site.coords(_site.props.to_global(door.origin))
			_segment(overlay, camera, gate, point, color)
	if not _lot_edit_motion.is_equal_approx(Transform2D.IDENTITY):
		for wall in _site.open_contour_outlines(_lot_edit.id):
			_outline(overlay, camera, _lot_edit_motion * wall, color)
	if _lot_edit.has("free_gates"):
		for index in _lot_edit.free_gates.size():
			var at := Site.Math.free_gate_center(_lot_edit, _lot_edit.free_gates[index])
			var tint := OUTLINE if index == _lot_gate_index and _lot_edit_mode == LotEdit.ENTRANCE else color
			_draw_lot_entrance_marker(overlay, camera, at, tint, "Вход %d" % (index + 1))
	elif gate.is_finite():
		_draw_lot_entrance_marker(overlay, camera, gate, color)


func _draw_lot_entrance_marker(overlay: Control, camera: Camera3D, gate: Vector2, color: Color, label := "Вход") -> void:
	if not gate.is_finite(): return
	var at := _site.construction_global_surface(gate)
	if at.is_finite() and not camera.is_position_behind(at):
		_draw_overlay_marker(overlay, camera.unproject_position(at), color, label)


func _draw_lot_corners(overlay: Control, camera: Camera3D) -> void:
	_draw_ground_handles(overlay, camera, PackedVector2Array([_lot_corner]), OUTLINE, 0)
	if not _pointer.is_finite() or _pointer == _lot_corner: return
	var bounds := Rect2(_lot_corner.min(_pointer), (_pointer - _lot_corner).abs())
	var color := SELECTED if _lot_corner_error.is_empty() else Color("f18b78")
	_outline(overlay, camera, Site.Math.rectangle_points(bounds), color)


func _load_lot_fence_options() -> void:
	var fence := _site.find_piece(Site.LOT_FENCE, _selected)
	_choices.lot_fence = int(fence.get_meta(Site.LOT_FENCE_STYLE, 0)) if fence != null else 0
	_choices.lot_gate = int(fence.get_meta(Site.LOT_GATE_STYLE, 0)) if fence != null else 0
	if fence == null: return
	var asset: String = fence.get_meta(Site.LOT_FENCE_ASSET, "")
	if asset.is_empty(): return
	var parts: Array = _library_parts.get("lot_fence", [])
	var index := parts.find_custom(func(part: Dictionary): return part.previewPath == asset)
	_choices.lot_fence = CARDS.lot_fence.size() + index if index >= 0 else -1


func _apply_selected_lot_fence() -> void:
	var plan := _site.read_plan()
	var lot := _selected_lot(plan)
	if not lot.is_empty(): _edit_lot_fence(plan, lot)


func _edit_lot_fence(plan: Resource, lot: Dictionary) -> void:
	var old := _site.find_piece(Site.LOT_FENCE, lot.id)
	var fence: Node3D
	var style := int(_choices.get("lot_fence", 0))
	var asset: String = _library_part(style).get("previewPath", "")
	if style < 0:
		_message("Выберите секцию ограды во вкладке «Варианты».")
		return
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
	var shape := _choice_card("Граница", ["Два угла", "Свободный контур по точкам", "Набережная", "По линии"],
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
	var reset := _button("Новая площадка", "WorkshopSegmentButton", "Add")
	reset.name = "NewLevelDraft"
	reset.pressed.connect(_start_new_level)
	_cards.add_child(reset)


func _start_new_level() -> void:
	var contour := _level_by_contour
	var style := {}
	if not _level_quay.is_empty():
		style = {"paving": _level_quay.paving, "masonry": _level_quay.masonry, "rail": _level_quay.rail, "gates": []}
		if _level_quay.has("line"): style.line = {"width": _level_quay.line.width}
	_reset_pointer()
	_level_by_contour = contour
	_level_quay = style
	_refresh_cards()
	_message(_level_hint())
	_plugin.update_overlays()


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
	return "Поставьте углы. Щёлкните по первой точке или нажмите Enter, чтобы замкнуть площадку." if _level_by_contour else INSTRUCTIONS.level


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
		if event.keycode == KEY_BACKSPACE and _level_loop_draft():
			_level_corners.resize(_level_corners.size() - 1)
			_level_error = ""
			_refresh_cards()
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
	if _plain_point_click(event) and _level_loop_draft() and _level_corners.size() >= 3 \
			and not _level_gate_mode and _loop_start_hit(camera, event.position, _level_corner(_level_corners[0])):
		_commit_level()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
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


func _level_loop_draft() -> bool:
	return _level_by_contour and _level_id.is_empty() and not _level_corners.is_empty() and not _level_quay.has("line")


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
	for node in _site.props.get_children():
		var level: Variant = node.get_meta(Levels.TAG, {})
		if not level is Dictionary or level.is_empty(): continue
		if not Levels.contains(level, point, 0.1): continue
		_open_level_edit(level)
		return
	_message("Щёлкните по готовой площадке или набережной.")


func _open_level_edit(level: Dictionary) -> void:
	_reset_pointer()
	var rect: Rect2 = level.rect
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
	_refresh_cards()
	_message("Перетащите угол или измените высоту. Enter применяет.")


func _level_corner(point: Vector2) -> Vector3:
	var at := point + _site.origin
	return Vector3(at.x, _level_height + 0.10, at.y)


func _level_rect() -> Rect2:
	return Levels.bounds(_level_corners)


func _draw_level(overlay: Control, camera: Camera3D) -> void:
	if _level_corners.is_empty() or not is_finite(_level_height): return
	var color := SELECTED if _level_error.is_empty() else Color("f18b78")
	if not _level_error.is_empty() and _level_blocker.get("error") == _level_error:
		_draw_construction_blocker(overlay, camera, _level_blocker)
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
	if _level_loop_draft() and _level_corners.size() >= 3 and not _level_gate_mode:
		_draw_loop_start(overlay, camera, _level_corner(_level_corners[0]), OUTLINE)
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
	_level_blocker.clear()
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
		if data.kind == "retaining_wall" and not data.has("wall_height_m") \
				and record.points.is_empty() and Levels.wall_follows(points, old_rect, _site.terrain.vertex_spacing):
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
		var rebuilt: Dictionary
		if data.has("wall_height_m"):
			var authored := _site.retaining_path(points, data.variant, data.wall_height_m, data.closed)
			rebuilt = authored if authored.has("error") else {"node": _site.make_retaining_path(authored)}
		elif data.has("point_lifts"):
			var authored := _site.stair_route_profile(points, data.point_lifts, data.variant)
			rebuilt = authored if authored.has("error") else {"node": _site.make_stair_route(authored)}
		elif coastal_stair:
			rebuilt = _quay_stair({"points": points, "variant": data.variant}, record)
		else:
			rebuilt = _site.make_terrace_piece(data.kind, points[0], points[-1], data.variant, landing, exit_length)
		if rebuilt.has("error"):
			var error := "%s — %s" % [piece.name, rebuilt.error]
			_level_blocker = {"error": error, "blocker": piece}
			return error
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
		if _canal_bank_street(road.id):
			var error := "Площадка затрагивает береговую улицу канала."
			_level_blocker = {"error": error, "outline": outline, "label": road.name}
			return error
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
		elif not _retaining_road.is_empty(): finish = _retaining_street_edge(finish, _retaining_road_side)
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
	elif _tool == "retaining_wall" and not _retaining_road.is_empty():
		if _path_points.is_empty():
			var curve := Site.Math.road_curve(_retaining_road)
			var frame := Site.Math.road_frame(curve, curve.get_closest_offset(point))
			_retaining_road_side = -1.0 if (point - frame.origin).dot(frame.x) < 0.0 else 1.0
		point = _retaining_street_edge(point, _retaining_road_side)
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


func _start_retaining_at_road(road: Dictionary) -> void:
	_choices.free_retaining_wall = false
	_set_tool("retaining_wall")
	_retaining_road = road.duplicate(true)
	_refresh_cards()
	_message("Выберите сторону дороги и поставьте две точки вдоль уступа.")


func _retaining_street_edge(point: Vector2, side: float) -> Vector2:
	var curve := Site.Math.road_curve(_retaining_road)
	var station := curve.get_closest_offset(point)
	var frame := Site.Math.road_frame(curve, station)
	var fraction := station / maxf(0.001, curve.get_baked_length())
	var variant: int = _choices.get("retaining_wall", 0)
	var width := Site.Math.road_width_on_line(_retaining_road, fraction) + float(Site.TERRACE_WIDTHS.retaining_wall[variant])
	var direction := side if side != 0.0 else (-1.0 if (point - frame.origin).dot(frame.x) < 0.0 else 1.0)
	return frame.origin + frame.x * direction * width * 0.5


func _retaining_path_cards() -> void:
	var free: bool = _choices.get("free_retaining_wall", false)
	var mode := _choice_card("Опора кладки", ["Следовать уступу", "Задать высоту по точкам"], int(free))
	mode.disabled = not _retaining_road.is_empty()
	mode.item_selected.connect(func(index: int):
		_choices.free_retaining_wall = index == 1
		_set_tool("retaining_wall")
		if index == 1: _message("Поставьте точки на сухой земле. Задайте высоту справа."))
	if not free: return
	var height := _numeric_card("Высота кладки", _retaining_height, 0.35, 5.0, 0.05, "м")
	height.value_changed.connect(func(value: float):
		_retaining_height = value
		_refresh_retaining_path(_terrace_preview.get("closed", false)))
	var apply := _button("Применить кладку · Enter", "WorkshopPrimaryButton", "CheckBox")
	apply.disabled = _path_points.size() < 2
	apply.pressed.connect(func(): _commit_retaining_path(_terrace_preview.get("closed", false)))
	_cards.add_child(apply)


func _retaining_path_input(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and not event.echo and not event.is_command_or_control_pressed():
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _path_points.size() >= 2:
			_commit_retaining_path(_terrace_preview.get("closed", false))
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode == KEY_BACKSPACE and not _path_points.is_empty() and not is_instance_valid(_terrace_selected):
			_path_points.resize(_path_points.size() - 1)
			_refresh_cards()
			_refresh_retaining_path(false)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode == KEY_ESCAPE:
			_set_tool("retaining_wall")
			return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not event is InputEventMouse or event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	_camera = camera
	if _plain_point_click(event) and not is_instance_valid(_terrace_selected) and _path_points.size() >= 3 \
			and _loop_start_hit(camera, event.position, _lot_control_position(_path_points[0])):
		_commit_retaining_path(true)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion and _path_points.is_empty(): return EditorPlugin.AFTER_GUI_INPUT_PASS
	var point := _terrain_mouse_ground(camera, event.position)
	_pointer = point.snapped(Vector2.ONE * 0.5) if point.is_finite() and _snap_map_grid else point
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.shift_pressed and point.is_finite(): _select_terrace(point)
		elif not is_instance_valid(_terrace_selected) and point.is_finite() and _path_points.size() < 32:
			if _path_points.is_empty() or _path_points[-1].distance_to(_pointer) >= 1.0:
				_path_points.append(_pointer)
				_refresh_cards()
				_refresh_retaining_path(false)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	_plugin.update_overlays()
	return EditorPlugin.AFTER_GUI_INPUT_PASS


func _refresh_retaining_path(closed: bool) -> void:
	_terrace_preview = _site.retaining_path(_path_points, _choices.get("retaining_wall", 0),
		_retaining_height, closed) if _path_points.size() >= 2 else {}
	# Keep the intended topology if validation fails while changing the height.
	_terrace_preview.closed = closed
	_message(_terrace_preview.get("error", "Enter применяет линию. Щелчок по первой точке замыкает контур."))
	_plugin.update_overlays()


func _commit_retaining_path(closed: bool) -> void:
	_refresh_retaining_path(closed)
	if not _terrace_preview.has("edge"): return
	var wall := _site.make_retaining_path(_terrace_preview)
	var replaced := _terrace_selected if is_instance_valid(_terrace_selected) and _terrace_selected.is_inside_tree() else null
	if replaced != null: wall.name = replaced.name
	_commit_facade("Применить кладку по точкам", [{"parent": _site.props, "added": wall, "removed": replaced}])
	_terrace_selected = wall
	_refresh_cards()
	_message("Кладка готова. Можно изменить высоту или начать новую стену.")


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


func _stair_route_cards() -> void:
	var route := CheckBox.new()
	route.name = "StairRouteMode"
	route.text = "Задавать высоту каждой точки"
	route.tooltip_text = "Поставьте точки на любом сухом месте, затем поднимите их квадратными ручками."
	route.button_pressed = _choices.get("stair_route", false)
	route.toggled.connect(func(enabled: bool):
		_choices.stair_route = enabled
		_set_tool("stairs"))
	_cards.add_child(route)
	if not route.button_pressed: return
	_add_path_point_choice(_path_points.size(), _stair_route_point, _select_stair_route_point)
	if _stair_route_point >= 0 and _stair_route_point < _stair_route_lifts.size():
		var field := _numeric_card("Подъём точки над землёй", _stair_route_lifts[_stair_route_point], 0.0, 12.0, 0.05, "м")
		field.name = "StairRouteLift"
		field.value_changed.connect(_set_stair_route_lift)
	var apply := _button("Применить лестницу · Enter", "WorkshopPrimaryButton", "CheckBox")
	apply.disabled = _path_points.size() < 2
	apply.pressed.connect(_commit_stair_route)
	_cards.add_child(apply)
	if not _path_points.is_empty():
		var fresh := _button("Новая лестница", "WorkshopSegmentButton", "Add")
		fresh.pressed.connect(_set_tool.bind("stairs"))
		_cards.add_child(fresh)


func _select_stair_route_point(index: int) -> void:
	_stair_route_point = index
	_refresh_cards()
	_plugin.update_overlays()


func _set_stair_route_lift(value: float) -> void:
	if _stair_route_point < 0 or is_equal_approx(_stair_route_lifts[_stair_route_point], value): return
	_stair_route_lifts[_stair_route_point] = value
	var field := _cards.find_child("StairRouteLift", true, false) as SpinBox
	if field != null: field.set_value_no_signal(value)
	if _stair_route_drag.is_empty(): _refresh_stair_route()
	else: _plugin.update_overlays()


func _refresh_stair_route() -> void:
	_terrace_preview = _site.stair_route_profile(_path_points, _stair_route_lifts, int(_choices.get("stairs", 0))) if _path_points.size() >= 2 else {}
	var hint := "Щёлкните по любой точке для выбора. Тяните квадрат для высоты. Enter применяет."
	if _path_points.size() >= 2 and _stair_route_lifts.count(0.0) == _path_points.size() \
			and str(_terrace_preview.get("error", "")).begins_with("Поднимите одну"):
		hint = "Поднимите любую точку за квадратную ручку или задайте подъём справа."
	else: hint = _terrace_preview.get("error", hint)
	_message(hint)
	_plugin.update_overlays()


func _stair_route_handles() -> PackedVector3Array:
	var handles := PackedVector3Array()
	for index in _path_points.size():
		var at := _site.global_surface(_path_points[index])
		handles.append(at + Vector3.UP * (_stair_route_lifts[index] + 0.08))
	return handles


func _stair_route_input(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ENTER, KEY_KP_ENTER: _commit_stair_route()
			KEY_ESCAPE:
				if not _stair_route_drag.is_empty():
					_path_points[_stair_route_point] = _stair_route_drag.point
					_stair_route_lifts[_stair_route_point] = _stair_route_drag.lift
					_stair_route_drag = {}
					_refresh_cards()
					_refresh_stair_route()
				else: _set_tool("stairs")
			KEY_BACKSPACE:
				if _path_points.is_empty() or is_instance_valid(_terrace_selected): return EditorPlugin.AFTER_GUI_INPUT_PASS
				_path_points.resize(_path_points.size() - 1)
				_stair_route_lifts.resize(_path_points.size())
				_stair_route_point = _path_points.size() - 1
				_refresh_cards()
				_refresh_stair_route()
			_: return EditorPlugin.AFTER_GUI_INPUT_PASS
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not event is InputEventMouse or event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	_camera = camera
	if event is InputEventMouseMotion:
		if _stair_route_drag.is_empty(): return EditorPlugin.AFTER_GUI_INPUT_PASS
		var vertical: Vector2 = _stair_route_drag.get("axis", Vector2.ZERO)
		if not vertical.is_zero_approx():
			var delta: Vector2 = event.position - _stair_route_drag.pixel
			_set_stair_route_lift(clampf(snappedf(_stair_route_drag.lift + delta.dot(vertical) / vertical.length_squared(), 0.05), 0.0, 12.0))
		elif not _stair_route_drag.has("axis"):
			var at := _road_drag_ground(camera, event.position, null, _stair_route_drag.height)
			if at.is_finite() and Vector2(_stair_route_drag.ground).is_finite():
				var next: Vector2 = Vector2(_stair_route_drag.point) + at - Vector2(_stair_route_drag.ground)
				_path_points[_stair_route_point] = next.snapped(Vector2.ONE * 0.5) if _snap_map_grid else next
				_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT: return EditorPlugin.AFTER_GUI_INPUT_PASS
	if not event.pressed:
		if _stair_route_drag.is_empty(): return EditorPlugin.AFTER_GUI_INPUT_PASS
		_stair_route_drag = {}
		_refresh_stair_route()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not event.shift_pressed and _begin_stair_point_drag(camera, event.position):
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _path_points.is_empty() or event.shift_pressed:
		var ray := camera.project_ray_origin(event.position)
		var direction := camera.project_ray_normal(event.position)
		for item in _map_selection_hits(ray, direction, camera.far):
			if item.kind == "stairs":
				_open_terrace_edit(item.node)
				return EditorPlugin.AFTER_GUI_INPUT_STOP
	var ground := _terrain_mouse_ground(camera, event.position)
	if not ground.is_finite(): return EditorPlugin.AFTER_GUI_INPUT_STOP
	if event.shift_pressed:
		_select_terrace(ground)
	elif not is_instance_valid(_terrace_selected) and _path_points.size() < 16:
		var at := ground.snapped(Vector2.ONE * 0.5) if _snap_map_grid else ground
		if _path_points.is_empty() or at.distance_to(_path_points[-1]) >= 1.0:
			_path_points.append(at)
			_stair_route_lifts.append(0.0)
			_select_stair_route_point(_path_points.size() - 1)
			_refresh_stair_route()
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _begin_stair_point_drag(camera: Camera3D, pixel: Vector2) -> bool:
	var handles := _stair_route_handles()
	var picks := handles.duplicate()
	for at in handles: picks.append(at + Vector3.UP * 0.7)
	var hit := _point_handle_at(camera, picks, pixel)
	if hit < 0: return false
	var lift := hit >= handles.size()
	var index := hit % handles.size()
	var height := handles[index].y
	_stair_route_drag = {"point": _path_points[index], "lift": _stair_route_lifts[index],
		"pixel": pixel, "height": height, "ground": _road_drag_ground(camera, pixel, null, height)}
	if lift:
		var at := picks[hit]
		_stair_route_drag.axis = camera.unproject_position(at + Vector3.UP) - camera.unproject_position(at)
	_select_stair_route_point(index)
	return true


func _commit_stair_route() -> void:
	_refresh_stair_route()
	if _terrace_preview.is_empty() or _terrace_preview.has("error"): return
	var stair := _site.make_stair_route(_terrace_preview)
	var old := _terrace_selected if is_instance_valid(_terrace_selected) and _terrace_selected.is_inside_tree() else null
	if old != null: stair.name = old.name
	_commit_facade("Изменить лестницу" if old != null else "Поставить лестницу",
		[{"parent": _site.props, "added": stair, "removed": old}])
	_terrace_selected = stair
	_refresh_cards()
	_message("Лестница готова. Продолжите правку точек или начните новую.")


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
	var selected: Node3D
	var distance := INF
	for piece in _site.props.get_children():
		var data: Dictionary = piece.get_meta(Site.TERRACE, {})
		if data.get("kind") != _tool: continue
		var offset := INF
		for index in range(data.points.size() - 1):
			var nearest := Geometry2D.get_closest_point_to_segment(point, data.points[index], data.points[index+1])
			offset = minf(offset, point.distance_to(nearest))
		if offset < distance and offset <= float(Site.TERRACE_WIDTHS[_tool][data.variant]) * 0.5 + 0.35:
			selected = piece as Node3D
			distance = offset
	if selected == null:
		_message("Щёлкните ближе к сооружению выбранного типа.")
		return
	_open_terrace_edit(selected)


func _open_terrace_edit(piece: Node3D) -> void:
	_reset_pointer()
	_terrace_selected = piece
	var data: Dictionary = piece.get_meta(Site.TERRACE)
	_choices[_tool] = data.variant
	if _tool == "retaining_wall":
		_choices.free_retaining_wall = data.has("wall_height_m")
		if _choices.free_retaining_wall:
			_path_points = data.points.duplicate()
			_retaining_height = data.wall_height_m
			_terrace_preview = data
			_refresh_cards()
			_message("Высота кладки доступна справа. Enter применяет правку.")
			return
	if _tool == "stairs":
		_choices.stair_route = data.has("point_lifts")
		if _choices.stair_route:
			_path_points = data.points.duplicate()
			_stair_route_lifts = data.point_lifts.duplicate()
			_stair_route_point = 0
			_refresh_cards()
			_refresh_stair_route()
			return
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
	if _tool == "stairs" and _choices.get("stair_route", false):
		_commit_stair_route()
		return
	if _tool == "stairs": _selected_turn_stair()
	if not is_instance_valid(_terrace_selected) or not _terrace_selected.is_inside_tree(): return
	var data: Dictionary = _terrace_selected.get_meta(Site.TERRACE)
	if data.has("wall_height_m"):
		_commit_retaining_path(data.closed)
		return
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
	var half := float(settings.width) * 0.5 + Site.BALCONY_END_MARGIN
	var run := Site.balcony_wall_run(wall)
	var span := run.y - run.x
	var center := span * float(settings.station)
	_balcony_fits = center >= half - 0.001 and center <= span - half + 0.001
	var outline := PackedVector2Array()
	for point in _balcony_outline: outline.append(_site.coords(point))
	_balcony_fits = _balcony_fits and Site.Math.plot_encloses(lot, outline)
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
	var has_saved := false
	for file in DirAccess.get_files_at(_house_variant_dir):
		if file.get_extension() != "tres": continue
		var recipe := ResourceLoader.load(_house_variant_dir.path_join(file), "Resource", ResourceLoader.CACHE_MODE_IGNORE)
		if recipe == null or not recipe.has_meta(&"house_styles"): continue
		if not has_saved:
			_tool_dock.add_variant_section("Сохранённые дома")
			has_saved = true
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
	if _house_moving: return
	var embedded := house.has_meta(Rooms.SHELL_META)
	_tool_dock.actions.text = "Действия с домом"
	_tool_dock.add_action("Перенести дом", _set_house_moving.bind(true))
	if house.has_meta(Site.STYLES):
		_tool_dock.add_action("Сохранить как вариант", _ask_house_variant_name.bind(house))
	_tool_dock.add_action("Меши дома…", _open_house_mesh.bind(house))
	if house.has_node("PlotRoof"): _house_contour_card(house)
	if embedded:
		_tool_dock.add_action("Редактировать внутри", _open_house_interior)
		return
	var door := house.get_node_or_null(NodePath(Rooms.ENTRY)) as EmberInteract
	if door == null:
		_tool_dock.add_action("Подключить комнаты в этом доме", _create_shared_interior.bind(house))
	_tool_dock.add_action("Открыть интерьер" if door != null else "Создать отдельный интерьер…", _open_house_interior)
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
	if styles.has(Site.CONTOUR):
		var shape := Site.contour_geometry(styles[Site.CONTOUR])
		var rectangle := Site.rectangular_contour_bounds(shape.get("outline", PackedVector2Array()))
		_contour_house_dimensions_cards(house, styles, rectangle)
		if int(styles.get("wing_side", 0)) > 0 or rectangle.has_area():
			_contour_wing_cards(house, styles, _house_parameter_fold("Пристройка"))
	if not styles.has(Site.CONTOUR):
		var floors := _numeric_card("Этажи фасада", _house_floors(styles), 1, 2, 1, "")
		var apply := _button("Применить этажность", "WorkshopCardButton")
		apply.pressed.connect(func(): _set_house_floors(int(floors.value)))
		_cards.add_child(apply)
		_house_storey_height_cards(house, styles)


func _clear_compound_draft() -> void:
	_compound_corner = Vector2.INF
	_compound_start.clear()
	_compound_preview.clear()
	_compound_edit = 0


func _rampart_cards(free: bool) -> void:
	var width := _numeric_card("Ширина стены", _rampart_width, 2.0, 4.0, 0.25, "м")
	width.name = "RampartWidth"
	width.value_changed.connect(func(value: float):
		_rampart_width = value
		_compound_preview.clear()
		_plugin.update_overlays())
	if not free: return
	var height := _numeric_card("Высота настила над землёй", _rampart_height, 1.5, 12.0, 0.25, "м")
	height.name = "RampartHeight"
	height.value_changed.connect(func(value: float):
		_rampart_height = value
		_compound_preview.clear()
		_plugin.update_overlays())


func _rampart_gate_cards(wall: Node3D, saved: Dictionary, commit: Callable) -> void:
	var layout := _site.existing_rampart_layout(wall)
	if layout.is_empty() or layout.span < 2.5: return
	var label := Label.new()
	label.text = "Ворота"
	_cards.add_child(label)
	var center := _numeric_card("От начала стены", saved.get("center", float(layout.span) * 0.5), 0.0, layout.span, 0.05, "м")
	var width := _numeric_card("Ширина ворот", saved.get("width", minf(2.2, float(layout.span) - 1.0)),
		1.5, minf(6.0, float(layout.span) - 1.0), 0.05, "м")
	var height := _numeric_card("Высота арки", saved.get("height", 2.55), 2.3, 6.0, 0.05, "м")
	center.name = "RampartGateCenter"
	width.name = "RampartGateWidth"
	height.name = "RampartGateHeight"
	var read_gate := func() -> Dictionary: return {"center": center.value, "width": width.value, "height": height.value}
	var preview := func(_value: float):
		var gate: Dictionary = read_gate.call()
		_rampart_gate_preview = {"layout": layout, "gate": gate, "opening": _site.rampart_gate_opening(layout, gate), "dirty": true}
		_plugin.update_overlays()
	for field: SpinBox in [center, width, height]: field.value_changed.connect(preview)
	var apply := _button("Поставить ворота" if saved.is_empty() else "Обновить ворота", "WorkshopCardButton")
	apply.name = "ApplyRampartGate"
	apply.mouse_entered.connect(preview.bind(0.0))
	apply.pressed.connect(func():
		center.apply()
		width.apply()
		height.apply()
		var gate: Dictionary = read_gate.call()
		var opening := _site.rampart_gate_opening(layout, gate)
		if opening.has("error"):
			_message(opening.error)
			return
		commit.call(gate))
	_cards.add_child(apply)
	if not saved.is_empty():
		var remove := _button("Заложить ворота", "WorkshopCardButton")
		remove.name = "RemoveRampartGate"
		remove.pressed.connect(func(): commit.call({}))
		_cards.add_child(remove)


func _apply_free_rampart_gate(gate: Dictionary, wall: Node3D) -> void:
	var layout := _site.existing_rampart_layout(wall)
	if layout.is_empty(): return
	var opening := {} if gate.is_empty() else _site.rampart_gate_opening(layout, gate)
	if opening.has("error"):
		_message(opening.error)
		return
	var replacement := _site.make_free_rampart(layout, gate, opening)
	if replacement == null:
		_message("Не удалось собрать крепостную стену с этой аркой.")
		return
	replacement.name = wall.name
	replacement.set_meta(Site.RAMPART, true)
	_commit_facade("Заложить ворота" if gate.is_empty() else "Настроить ворота",
		[{"parent": _site.props, "removed": wall, "added": replacement}])
	_selection_target.node = replacement
	_refresh_cards()
	_plugin.update_overlays()


func _draw_rampart_gate(overlay: Control, camera: Camera3D) -> void:
	var preview := _rampart_gate_preview
	if preview.is_empty(): return
	var layout: Dictionary = preview.layout
	var gate: Dictionary = preview.gate
	var opening: Dictionary = preview.opening
	var strip: Dictionary = layout.strip
	var a: Vector2 = strip.left[0].lerp(strip.right[0], 0.5)
	var b: Vector2 = strip.left[1].lerp(strip.right[1], 0.5)
	var normal: Vector2 = strip.left[0] - a
	var axis := a.direction_to(b)
	var color := Color("f18b78") if opening.has("error") else SELECTED
	var top := float(opening.get("height", gate.height))
	var rise := minf(float(gate.width) * 0.5, top * 0.45)
	var outline := Site.Plot.opening_cap(gate.center, top - rise, float(gate.width) * 0.5, rise, Site.Plot.TOP_ARCH)
	outline.insert(0, Vector2(outline[0].x, 0.0))
	outline.append(Vector2(outline[-1].x, 0.0))
	var y := _site.props.global_position.y + float(layout.base)
	for side: float in [-1.0, 1.0]:
		var origin: Vector2 = a + _site.origin + normal * side * 1.005
		for i in outline.size():
			var from := outline[i]
			var to := outline[(i + 1) % outline.size()]
			var p := origin + axis * from.x
			var q := origin + axis * to.x
			_draw_grid_segment(overlay, camera, Vector3(p.x, y + from.y, p.y), Vector3(q.x, y + to.y, q.y), color, 2.5)


func _free_rampart_input(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]:
		_clear_compound_draft()
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _compound_corner.is_finite():
			_clear_compound_draft()
			_message(INSTRUCTIONS.rampart)
		else: _set_tool("select")
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	var click := _plain_point_click(event)
	if not (click or event is InputEventMouseMotion) or event.alt_pressed:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	_camera = camera
	var point := _terrain_mouse_ground(camera, event.position)
	if point.is_finite() and _snap_map_grid: point = point.snapped(Vector2.ONE * BUILD_GRID_FINE)
	_free_rampart_point(point, click)
	_plugin.update_overlays()
	return EditorPlugin.AFTER_GUI_INPUT_STOP if click else EditorPlugin.AFTER_GUI_INPUT_PASS


func _free_rampart_point(point: Vector2, click: bool) -> void:
	_compound_preview.clear()
	if not point.is_finite(): return
	if not _compound_corner.is_finite():
		if click:
			_compound_corner = point
			_message("Поставь конец крепостной стены.")
		return
	_compound_preview = _site.rampart_layout(_compound_corner, point, _rampart_width, _rampart_height)
	if not click: return
	if _compound_preview.has("error"):
		_message(_compound_preview.error)
		return
	var wall := _site.make_free_rampart(_compound_preview)
	if wall == null:
		_message("Не удалось собрать крепостную стену.")
		return
	wall.set_meta(Site.RAMPART, true)
	_commit_facade("Поставить крепостную стену", [{"parent": _site.props, "added": wall}])
	_clear_compound_draft()
	_message("Стена готова. Поставь следующую или нажми Esc.")


func _draw_free_rampart(overlay: Control, camera: Camera3D) -> void:
	if _compound_corner.is_finite():
		var at := _site.construction_global_surface(_compound_corner)
		if at.is_finite(): _draw_wall_handle(overlay, camera, at + Vector3.UP * 0.05, SELECTED)
	var outline: PackedVector2Array = _compound_preview.get("outline", PackedVector2Array())
	var y := _site.props.global_position.y + float(_compound_preview.get("deck", _compound_preview.get("base", 0.0)))
	var color := Color("f18b78") if _compound_preview.has("error") else SELECTED
	for i in outline.size():
		var a := outline[i] + _site.origin
		var b := outline[(i + 1) % outline.size()] + _site.origin
		_draw_grid_segment(overlay, camera, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), color, 2.0)


func _compound_supported(house: Node3D) -> bool:
	return house != null and house.has_meta(Rooms.SHELL_META) \
		and int(house.get_meta(Site.STYLES, {}).get(Site.HOUSE_PHASE, -1)) >= Site.HousePhase.WALLS


func _compound_cards(house: Node3D) -> void:
	if not _compound_supported(house):
		var hint := Label.new()
		hint.text = "Сначала поднимите стены основного корпуса."
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_cards.add_child(hint)
		return
	var action := _choice_card("Действие", ["Выбрать корпус", "Поставить крыло", "Поставить башню",
		"Соединить стены", "Поставить круглую башню", "Соединить площадки стеной"], _compound_mode)
	action.name = "CompoundAction"
	action.item_selected.connect(func(index: int):
		_clear_compound_draft()
		_compound_mode = index
		_refresh_cards()
		match index:
			0: _message(INSTRUCTIONS.house_compound)
			3: _message("Выбери первую наружную стену перехода.")
			COMPOUND_ROUND_MODE: _message("Поставь центр башни. Второй щелчок задаст радиус и сторону проёма.")
			COMPOUND_RAMPART_MODE:
				_house_section = false
				_sync_construction_view()
				_message("Щёлкни по открытой площадке первой башни, затем второй.")
			_: _message("Поставь два противоположных угла корпуса.")
		_plugin.update_overlays())
	var plan := Site.compound_plan(house)
	if _compound_mode == COMPOUND_RAMPART_MODE:
		_rampart_cards(false)
		return
	if _compound_mode == 3:
		var shape := _choice_card("Форма перехода", ["Прямой", "С поворотом"], int(_compound_turn))
		shape.name = "CompoundLinkShape"
		shape.item_selected.connect(func(index: int):
			_compound_turn = index == 1
			_compound_preview.clear()
			_refresh_cards()
			_plugin.update_overlays())
		var hint := Label.new()
		hint.text = "Щёлкни по месту каждого проёма на выбранном этаже." if _compound_turn else \
			"Переход соединяет стены этажа, выбранного слева."
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_cards.add_child(hint)
		var width := _numeric_card("Ширина перехода", _compound_width, 1.25, 2.5, 0.05, "м")
		width.name = "CompoundWidth"
		width.value_changed.connect(func(value: float):
			_compound_width = value
			_compound_preview.clear()
			_plugin.update_overlays())
	if _compound_mode != 0: return
	var ids: Array = [0] + plan.volumes.keys()
	var labels := _compound_body_labels(plan)
	if _compound_selected not in ids: _compound_selected = 0
	var body := _choice_card("Активный корпус", labels, ids.find(_compound_selected))
	body.name = "CompoundSelection"
	body.item_selected.connect(func(index: int):
		_compound_selected = ids[index]
		_refresh_cards()
		_plugin.update_overlays())
	var interior := _button("Комнаты корпуса", "WorkshopCardButton")
	interior.name = "EditCompoundRooms"
	interior.pressed.connect(func(): _select_room_body(_compound_selected))
	_cards.add_child(interior)
	if _compound_selected != 0:
		var volume: Dictionary = plan.volumes[_compound_selected]
		var styles: Dictionary = house.get_meta(Site.STYLES)
		var round_tower: bool = volume.has("round_facing")
		var levels := Site.compound_volume_levels(volume)
		if levels == 1 or round_tower:
			var upper := _button("Добавить второй этаж" if levels == 1 else "Добавить этаж сверху", "WorkshopCardButton")
			upper.name = "AddCompoundUpperFloor"
			upper.disabled = not round_tower and Site.contour_wall_storeys(styles) < 2
			upper.tooltip_text = "Сначала построй второй этаж основного корпуса." if upper.disabled else ""
			upper.pressed.connect(func():
				var height := Site.compound_volume_height(volume)
				if levels == 1:
					var elevation := Site.Plot.storey_elevation(styles, 1)
					volume.upper_floor_m = elevation
					volume.height_m = maxf(height, elevation + Site.COMPOUND_UPPER_MIN_M)
				else:
					var rise := (height - float(volume.upper_floor_m)) / (levels - 1)
					volume.height_m = height + rise
					volume[Site.TOWER_LEVELS] = levels + 1
				if _rebuild_house(house, {Site.COMPOUND: plan}, "Добавить второй этаж корпуса"):
					_message("Этаж добавлен. Винтовая лестница доходит до нового этажа." if volume.has("spiral_radius") else "Этаж добавлен."))
			_cards.add_child(upper)
		if round_tower: _tower_interior_cards(house, plan, volume)
		var edit := _button("Переразметить корпус", "WorkshopCardButton")
		edit.name = "RedrawCompoundVolume"
		edit.pressed.connect(func():
			_compound_edit = _compound_selected
			_compound_mode = COMPOUND_ROUND_MODE if volume.has("round_facing") else (2 if volume.tower else 1)
			_refresh_cards()
			_message("Поставь новый центр, затем край со стороны проёма." if _compound_mode == COMPOUND_ROUND_MODE
				else "Поставь два новых угла корпуса."))
		_cards.add_child(edit)
		var remove := _button("Убрать корпус и его переходы", "WorkshopCardButton")
		remove.name = "RemoveCompoundVolume"
		remove.pressed.connect(func():
			plan.volumes.erase(_compound_selected)
			plan.links = plan.links.filter(func(link: Dictionary): return link.from.id != _compound_selected and link.to.id != _compound_selected)
			if _rebuild_house(house, {Site.COMPOUND: plan}, "Убрать корпус"): _compound_selected = 0)
		_cards.add_child(remove)
	if not plan.links.is_empty():
		var names: Array[String] = []
		for link: Dictionary in plan.links:
			var level := "крепостная стена" if link.get("kind", "") == Site.RAMPART else "этаж %d" % (int(link.get("level", 0)) + 1)
			names.append("%s — %s · %s" % [labels[ids.find(link.from.id)], labels[ids.find(link.to.id)], level])
		_compound_link_index = clampi(_compound_link_index, 0, names.size() - 1)
		var links := _choice_card("Переход", names, _compound_link_index)
		links.name = "CompoundLinkSelection"
		links.item_selected.connect(func(index: int):
			_compound_link_index = index
			_refresh_cards()
			_plugin.update_overlays())
		var link: Dictionary = plan.links[_compound_link_index]
		if link.get("kind", "") == Site.RAMPART:
			var ordinal := 0
			for i in _compound_link_index:
				if plan.links[i].get("kind", "") == Site.RAMPART: ordinal += 1
			var walls := house.get_node(NodePath(Site.COMPOUND_ROOT)).find_children("КрепостнаяСтена*", "Node3D", false, false)
			if ordinal < walls.size():
				var index := _compound_link_index
				_rampart_gate_cards(walls[ordinal], link.get(Site.RAMPART_GATE, {}), func(gate: Dictionary):
					var draft := Site.compound_plan(house)
					if gate.is_empty(): draft.links[index].erase(Site.RAMPART_GATE)
					else: draft.links[index][Site.RAMPART_GATE] = gate
					_rebuild_house(house, {Site.COMPOUND: draft}, "Заложить ворота" if gate.is_empty() else "Настроить ворота"))
		var remove_link := _button("Убрать переход", "WorkshopCardButton")
		remove_link.name = "RemoveCompoundLink"
		remove_link.name = "RemoveCompoundLink"
		remove_link.pressed.connect(func():
			plan.links.remove_at(links.selected)
			_rebuild_house(house, {Site.COMPOUND: plan}, "Убрать переход"))
		_cards.add_child(remove_link)


func _tower_interior_cards(house: Node3D, plan: Dictionary, volume: Dictionary) -> void:
	var installed: bool = volume.has("spiral_radius")
	var current := float(volume.get("spiral_radius", Rooms.TowerStair.DEFAULT_RADIUS))
	if Site.compound_volume_levels(volume) > 1:
		var radius := _numeric_card("Радиус винтовой лестницы", current, 1.75, 4.15, 0.05, "м")
		radius.name = "TowerSpiralRadius"
		radius.value_changed.connect(func(value: float):
			_compound_preview = {"outline": Rooms.TowerStair.opening(Site.compound_spiral_profile(volume, value))}
			var issue := Site.compound_spiral_error(volume, value)
			if not issue.is_empty(): _compound_preview.error = issue
			_plugin.update_overlays())
		var stair := _button("Применить радиус" if installed else "Поставить винтовую лестницу", "WorkshopCardButton")
		stair.name = "ApplyTowerSpiral"
		stair.pressed.connect(func():
			radius.apply()
			volume.spiral_radius = radius.value
			if _rebuild_house(house, {Site.COMPOUND: plan}, "Настроить винтовую лестницу"):
				_compound_preview.clear()
			else:
				_refresh_cards()
			_plugin.update_overlays())
		_cards.add_child(stair)
		if installed:
			var remove := _button("Убрать винтовую лестницу", "WorkshopCardButton")
			remove.name = "RemoveTowerSpiral"
			remove.disabled = volume.get("roof", {}).get(Site.ROOF_LANDING, false)
			if remove.disabled: remove.tooltip_text = "Сначала закрой выход на площадку в настройках крыши."
			remove.pressed.connect(func():
				volume.erase("spiral_radius")
				_rebuild_house(house, {Site.COMPOUND: plan}, "Убрать винтовую лестницу"))
			_cards.add_child(remove)
	var box: Rect2 = volume.rect
	if box.size.x * 0.5 >= current + 3.05 and not volume.has("interior"):
		var rooms := _choice_card("План башни", ["Общий зал", "Боковые комнаты с проёмами", "Боковые комнаты с дверями"],
			int(volume.get("tower_rooms", 0)))
		rooms.name = "TowerRoomLayout"
		rooms.item_selected.connect(func(index: int):
			volume.tower_rooms = index
			if not _rebuild_house(house, {Site.COMPOUND: plan}, "Изменить комнаты башни"):
				_refresh_cards())


func _compound_body_labels(plan: Dictionary) -> Array[String]:
	var labels: Array[String] = ["Основной корпус"]
	for id: int in plan.volumes:
		var volume: Dictionary = plan.volumes[id]
		var title := "Круглая башня" if volume.has("round_facing") else ("Башня" if volume.tower else "Крыло")
		labels.append("%s %d" % [title, id])
	return labels


func _contour_main_roof_cards(house: Node3D, styles: Dictionary) -> void:
	var edit := _button("Править точки крыши", "WorkshopPrimaryButton", "Curve3D")
	edit.name = "EditRoofOutline"
	edit.pressed.connect(func():
		_set_tool("contour")
		_set_contour_storey(CONTOUR_ROOF_LEVEL))
	_cards.add_child(edit)
	_contour_eave_cards(house, styles)


func _roof_profile_action(body: Node3D, compound: Node3D) -> Callable:
	var id := _compound_selected
	return func(profile: Dictionary, action: String):
		_clear_dormer_draft()
		if compound == null or body == compound:
			_edit_contour_roof(body, {Site.CONTOUR_ROOF: profile}, action)
		else:
			var plan := Site.compound_plan(compound)
			profile.erase(Site.ROOF_RAMPART_PORTS)
			plan.volumes[id].roof = profile
			_rebuild_house(compound, {Site.COMPOUND: plan}, action)
		_refresh_cards()
		_plugin.update_overlays()


func _compound_roof_cards(house: Node3D, body: Node3D) -> void:
	var plan := Site.compound_plan(house)
	var ids: Array = [0] + plan.volumes.keys()
	var select := _choice_card("Крыша корпуса", _compound_body_labels(plan), ids.find(_compound_selected))
	select.name = "CompoundRoofBody"
	select.item_selected.connect(func(index: int):
		_compound_selected = ids[index]
		_clear_dormer_draft()
		_refresh_cards()
		_plugin.update_overlays())
	var styles: Dictionary = body.get_meta(Site.STYLES)
	var profile: Dictionary = styles.get(Site.CONTOUR_ROOF, {})
	if body != house:
		var id := _compound_selected
		var volume: Dictionary = plan.volumes[id]
		var minimum := Site.compound_min_height(volume)
		var maximum := 12.0
		if volume.has("round_facing"): maximum = maxf(maximum, 4.5 * Site.compound_volume_levels(volume))
		var height := _numeric_card("Высота стен до крыши", Site.compound_volume_height(volume), minimum, maximum, 0.05, "м")
		height.name = "CompoundRoofWallHeight"
		var apply_height := _button("Применить высоту стен", "WorkshopCardButton")
		apply_height.name = "ApplyCompoundRoofWallHeight"
		apply_height.pressed.connect(func():
			height.apply()
			_clear_dormer_draft()
			plan.volumes[id].height_m = height.value
			_rebuild_house(house, {Site.COMPOUND: plan}, "Изменить высоту корпуса"))
		_cards.add_child(apply_height)
		if volume.has("round_facing") and int(profile.get("form", Site.Plot.ContourRoof.FLAT)) == Site.Plot.ContourRoof.FLAT:
			var open := bool(profile.get(Site.ROOF_LANDING, false))
			var landing := _button("Закрыть выход на крышу" if open else "Открыть площадку на крыше", "WorkshopCardButton")
			landing.name = "ToggleRoofLanding"
			landing.disabled = not volume.has("spiral_radius")
			landing.tooltip_text = ("Добавь винтовую лестницу в «Корпуса и переходы»." if landing.disabled else
				"Продлевает лестницу до плоской крыши. Ограждения ставятся по краю крыши и вокруг проёма.")
			landing.pressed.connect(func():
				var next := profile.duplicate()
				if open: next.erase(Site.ROOF_LANDING)
				else:
					next[Site.ROOF_LANDING] = true
					_house_section = false
					_sync_construction_view()
				_roof_profile_action(body, house).call(next, "Закрыть выход на крышу" if open else "Открыть площадку на крыше"))
			_cards.add_child(landing)
			if open:
				var edge := _choice_card("Ограждение края", ["Перила", "Каменный парапет с зубцами"],
					int(profile.get(Site.ROOF_LANDING_EDGE, Site.Plot.RAIL_METAL) == Site.Plot.RAIL_CRENEL))
				edge.name = "RoofLandingEdge"
				var apply := _roof_profile_action(body, house)
				edge.item_selected.connect(func(index: int):
					var next := profile.duplicate()
					if index == 1: next[Site.ROOF_LANDING_EDGE] = Site.Plot.RAIL_CRENEL
					else: next.erase(Site.ROOF_LANDING_EDGE)
					apply.call(next, "Изменить ограждение площадки"))
	if int(profile.get("form", Site.Plot.ContourRoof.FLAT)) == Site.Plot.ContourRoof.FLAT: return
	var update_profile := _roof_profile_action(body, house)
	var installed := profile.has("dormer_at")
	var placing := not _dormer_target.is_empty()
	var place := _button("Отменить примерку" if placing else
		("Переставить слуховое окно" if installed else "Поставить слуховое окно"), "WorkshopCardButton")
	place.name = "PlaceCompoundDormer"
	place.pressed.connect(func():
		if not _dormer_target.is_empty():
			_cancel_dormer()
			return
		var target := _site.contour_dormer_target(body)
		if target.has("error"):
			_message(target.error)
			return
		_house_section = false
		_sync_construction_view()
		target["commit"] = func(at: Vector2):
			update_profile.call(profile.merged({"dormer_at": at}, true), "Поставить слуховое окно")
		_dormer_target = target
		_refresh_cards()
		_message("Наведи на скат выбранной крыши и щёлкни, когда окно помещается. Esc отменяет примерку.")
		_plugin.update_overlays())
	_cards.add_child(place)
	if installed and not placing:
		var remove := _button("Убрать слуховое окно", "WorkshopCardButton")
		remove.name = "RemoveCompoundDormer"
		remove.pressed.connect(func():
			var next := profile.duplicate()
			next.erase("dormer_at")
			update_profile.call(next, "Убрать слуховое окно"))
		_cards.add_child(remove)


func _clear_dormer_draft() -> void:
	_dormer_target = {}
	_dormer_preview = {}


func _cancel_dormer() -> void:
	_clear_dormer_draft()
	_refresh_cards()
	_message("Примерка слухового окна отменена.")
	_plugin.update_overlays()


func _dormer_input(camera: Camera3D, event: InputEvent) -> int:
	var roof := _dormer_target.roof as Node3D
	if not is_instance_valid(roof) or not roof.is_inside_tree():
		_cancel_dormer()
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_cancel_dormer()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]: _cancel_dormer()
	if not (event is InputEventMouseMotion or _plain_point_click(event)) or event.alt_pressed:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	_camera = camera
	var direction := camera.project_ray_normal(event.position)
	var origin := camera.project_ray_origin(event.position)
	_dormer_preview = Site.pick_contour_dormer(_dormer_target, origin, direction, camera.far)
	_plugin.update_overlays()
	if not _plain_point_click(event): return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _dormer_preview.has("points"):
		_dormer_target.commit.call(_dormer_preview.center)
	else:
		_message("Нужен свободный участок одного ската, в стороне от карниза и конька.")
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _draw_dormer_preview(overlay: Control, camera: Camera3D) -> void:
	if _dormer_preview.has("blocked"):
		_draw_wall_handle(overlay, camera, _dormer_preview.blocked, Color("f18b78"))
	if not _dormer_preview.has("points"): return
	var points: PackedVector3Array = _dormer_preview.points
	var screen := PackedVector2Array()
	for point in points:
		if camera.is_position_behind(point): return
		screen.append(camera.unproject_position(point))
	overlay.draw_colored_polygon(screen, Color(SELECTED, 0.2))
	screen.append(screen[0])
	overlay.draw_polyline(screen, SELECTED, 2.5, true)


func _compound_pick(house: Node3D, eye: Vector3, ray: Vector3, far: float) -> Dictionary:
	var origin := Vector2(eye.x, eye.z)
	var direction := Vector2(ray.x, ray.z)
	var nearest := far
	var result := {}
	var ids: Array = [0] + Site.compound_plan(house).volumes.keys()
	for id: int in ids:
		var body := Site.compound_body(house, id)
		if body == null: continue
		for wall: Node in body.get_children():
			if not wall.has_meta(Facade.WALL_SECTION) or not wall.has_node("Wall") \
					or int(wall.get_meta(Site.Plot.LEVEL_META, 0)) != _house_level: continue
			var edge := Site._compound_wall_outline(house, wall)
			var at: Variant = Geometry2D.segment_intersects_segment(origin, origin + direction * far, edge[0], edge[1])
			if at == null: continue
			var distance := origin.distance_to(at) / direction.length()
			var y := eye.y + ray.y * distance
			var floor_y := Rooms.node_under(wall, house).origin.y
			if distance >= nearest or y < floor_y or y > floor_y + Site.Plot.wall_height(wall): continue
			nearest = distance
			result = {"id": id, "wall": wall.name, "station": snappedf(edge[0].distance_to(at), BUILD_GRID_FINE)}
	return result


func _compound_roof_pick(house: Node3D, plan: Dictionary, ray: Vector3, direction: Vector3, limit: float) -> Dictionary:
	if is_zero_approx(direction.y): return {}
	var result := {}
	for id: int in plan.volumes:
		var dock := Site.compound_roof_dock(Site.compound_body(house, id))
		if dock.is_empty(): continue
		var distance := (float(dock.y) - ray.y) / direction.y
		if distance < 0.0 or distance >= limit: continue
		var point := ray + direction * distance
		if Geometry2D.is_point_in_polygon(Vector2(point.x, point.z), dock.outline):
			result = {"id": id}
			limit = distance
	return result


func _compound_input(event: InputEvent, ray: Vector3, direction: Vector3, far: float) -> int:
	if _site == null: return EditorPlugin.AFTER_GUI_INPUT_PASS
	var house := _site.find_piece(Site.HOUSE, _selected)
	if not _compound_supported(house): return EditorPlugin.AFTER_GUI_INPUT_PASS
	var local := house.to_local(ray)
	var line := house.global_basis.inverse() * direction
	var click := _plain_point_click(event)
	var plan := Site.compound_plan(house)
	var lot := _selected_lot(_site.read_plan())
	_compound_preview.clear()
	if _compound_mode == COMPOUND_RAMPART_MODE:
		var port := _compound_roof_pick(house, plan, local, line, far)
		if not port.is_empty():
			if _compound_start.is_empty():
				if click:
					_compound_start = port
					_message("Выбери площадку второй башни на той же высоте.")
			else:
				var link := {"kind": Site.RAMPART, "from": _compound_start.duplicate(), "to": port, "width": _rampart_width}
				_compound_preview = _site.compound_rampart_layout(lot, house, link)
				if click and not _compound_preview.has("error"):
					plan.links.append(link)
					if _rebuild_house(house, {Site.COMPOUND: plan}, "Соединить площадки крепостной стеной"):
						_clear_compound_draft()
	elif _compound_mode == 3:
		var port := _compound_pick(house, local, line, far)
		if not port.is_empty():
			if _compound_start.is_empty():
				var wall := Site.compound_wall(house, port)
				_compound_preview.outline = Site._compound_wall_outline(house, wall)
				_compound_preview.elevation = Rooms.node_under(wall, house).origin.y
				if wall.has_meta(Site.COMPOUND_PORT) or Site.Plot.placed_opening_kind(wall) != Site.Plot.WALL_SOLID:
					_compound_preview.error = "Выбери свободную стену на выбранном этаже."
				elif click:
					_compound_start = port
					_message("Выбери место второго проёма." if _compound_turn else "Выбери обращённую к ней стену другого корпуса.")
			else:
				var target := port.duplicate() if _compound_turn else {"id": port.id, "wall": port.wall}
				var link := {"from": _compound_start.duplicate(), "to": target, "width": _compound_width, "level": _house_level}
				_compound_preview = _site.compound_link_layout(lot, house, link)
				if click and not _compound_preview.has("error"):
					plan.links.append(link)
					if _rebuild_house(house, {Site.COMPOUND: plan}, "Соединить корпуса"):
						_clear_compound_draft()
	else:
		var distance := -local.y / line.y if not is_zero_approx(line.y) else INF
		if distance >= 0.0 and distance < far:
			var point := local + line * distance
			var at := Vector2(point.x, point.z).snapped(Vector2.ONE * 0.5)
			if _compound_mode == 0 and click:
				_compound_selected = 0
				for volume: Dictionary in plan.volumes.values():
					if Geometry2D.is_point_in_polygon(at, Site.compound_outline(volume)): _compound_selected = volume.id
				_refresh_cards()
			elif _compound_mode in [1, 2, COMPOUND_ROUND_MODE]:
				var round_tower := _compound_mode == COMPOUND_ROUND_MODE
				if _compound_corner.is_finite():
					var id := _compound_edit if _compound_edit > 0 else int(plan.next_id)
					var rect := Rect2(_compound_corner, at - _compound_corner).abs()
					if round_tower:
						var radius := snappedf(_compound_corner.distance_to(at), 0.25)
						rect = Rect2(_compound_corner - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
					var previous: Dictionary = plan.volumes.get(id, {})
					var volume := previous.merged({"id": id, "tower": _compound_mode != 1, "rect": rect}, true)
					if round_tower: volume.round_facing = at - _compound_corner
					var roof: Dictionary = volume.get("roof", {})
					if roof.has("dormer_at"):
						var before: Rect2 = previous.rect
						roof.dormer_at = rect.position + (Vector2(roof.dormer_at) - before.position) / before.size * rect.size
					_compound_preview.outline = Site.compound_outline(volume)
					if round_tower and _compound_preview.outline.size() > 2:
						_compound_preview.dock = PackedVector2Array([_compound_preview.outline[-1], _compound_preview.outline[0]])
					var issue := _site.compound_volume_error(lot, house, volume)
					if not issue.is_empty(): _compound_preview.error = issue
					elif click:
						plan.volumes[id] = volume
						if _compound_edit == 0: plan.next_id += 1
						if _rebuild_house(house, {Site.COMPOUND: plan}, "Поставить корпус"):
							_compound_selected = id
							_clear_compound_draft()
				elif click:
					_compound_corner = at
					_message("Поставь край башни со стороны будущего проёма." if round_tower
						else "Поставь противоположный угол корпуса.")
	if click and _compound_preview.has("error"): _message(_compound_preview.error)
	_plugin.update_overlays()
	return EditorPlugin.AFTER_GUI_INPUT_STOP if click else EditorPlugin.AFTER_GUI_INPUT_PASS


func _draw_compound(overlay: Control, camera: Camera3D) -> void:
	var house := _site.find_piece(Site.HOUSE, _selected)
	if not _compound_supported(house): return
	var plan := Site.compound_plan(house)
	for volume: Dictionary in plan.volumes.values():
		if _compound_mode == COMPOUND_RAMPART_MODE:
			var dock := Site.compound_roof_dock(Site.compound_body(house, volume.id))
			if not dock.is_empty():
				var color := SELECTED if int(_compound_start.get("id", -1)) == int(volume.id) else OUTLINE
				_draw_compound_outline(overlay, camera, house, dock.outline, color, dock.y)
			continue
		var color := SELECTED if volume.id == _compound_selected else OUTLINE
		_draw_compound_outline(overlay, camera, house, Site.compound_outline(volume), color)
	if _compound_selected == 0 and _compound_mode == 0:
		_draw_compound_outline(overlay, camera, house, house.get_meta(Rooms.SHELL_META), SELECTED)
	if _compound_corner.is_finite():
		var a := _compound_corner
		_draw_wall_handle(overlay, camera, house.to_global(Vector3(a.x, 0.06, a.y)), SELECTED)
	if not _compound_start.is_empty() and _compound_mode != COMPOUND_RAMPART_MODE:
		var wall := Site.compound_wall(house, _compound_start)
		if wall != null:
			_draw_compound_outline(overlay, camera, house, Site._compound_wall_outline(house, wall), SELECTED,
				Rooms.node_under(wall, house).origin.y)
	if _compound_preview.has("outline"):
		var color := Color("f18b78") if _compound_preview.has("error") else SELECTED
		_draw_compound_outline(overlay, camera, house, _compound_preview.outline, color, _compound_preview.get("elevation", 0.0))
		if _compound_preview.has("dock"):
			var ends: PackedVector2Array = _compound_preview.dock
			_draw_grid_segment(overlay, camera, house.to_global(Vector3(ends[0].x, 0.09, ends[0].y)),
				house.to_global(Vector3(ends[1].x, 0.09, ends[1].y)), color, 5.0)


func _draw_compound_outline(overlay: Control, camera: Camera3D, house: Node3D, outline: PackedVector2Array,
		color: Color, elevation := 0.0) -> void:
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		_draw_grid_segment(overlay, camera, house.to_global(Vector3(a.x, elevation + 0.06, a.y)),
			house.to_global(Vector3(b.x, elevation + 0.06, b.y)), color, 2.5)


func _house_storey_height_cards(house: Node3D, styles: Dictionary) -> void:
	var heights_panel := _house_parameter_fold("Высоты этажей")
	var heights: Array[SpinBox] = []
	for level in _house_floors(styles):
		var field := _storey_height_card("Высота %d-го этажа" % (level + 1), Site.Plot.storey_height(styles, level), heights_panel)
		field.name = "StoreyHeight%d" % (level + 1)
		heights.append(field)
	var apply_heights := _button("Применить высоты этажей", "WorkshopCardButton")
	apply_heights.name = "ApplyStoreyHeights"
	apply_heights.tooltip_text = "Изменяет высоту от пола до пола и перестраивает детали, связанные с этим этажом."
	apply_heights.pressed.connect(func():
		var values := PackedFloat32Array()
		for field in heights:
			field.apply()
			values.append(field.value)
		if _rebuild_house(house, {"floor_heights_m": values}, "Изменить высоты этажей"):
			_message("Высоты этажей обновлены · Ctrl + Z отменяет."))
	heights_panel.add_child(apply_heights)


func _storey_height_card(label: String, value: float, panel: Container = null) -> SpinBox:
	var field := _numeric_card(label, value, 2.5, 4.5, 0.001, "м", panel)
	field.custom_arrow_step = 0.125
	return field


func _house_parameter_fold(title: String) -> VBoxContainer:
	var toggle := _button(title, "WorkshopDisclosureButton")
	toggle.toggle_mode = true
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var body := VBoxContainer.new()
	body.visible = _house_parameter_folds.get(title, false)
	toggle.set_pressed_no_signal(body.visible)
	toggle.toggled.connect(func(open: bool):
		_house_parameter_folds[title] = open
		body.visible = open)
	_cards.add_child(toggle)
	_cards.add_child(body)
	return body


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


func _contour_wing_cards(house: Node3D, styles: Dictionary, panel: VBoxContainer) -> void:
	var index := int(styles.get("wing_side", 0))
	if index > 0 and styles.get("wing_on_side", false): index += 2
	var side := _choice_card("Расположение", ["Нет", "Сзади справа", "Сзади слева", "Справа", "Слева"], index, panel)
	side.name = "HouseWingSide"
	var width := _numeric_card("Ширина пристройки", styles.get("wing_width_m", 2.0), 1.5, 3.0, 0.25, "м", panel)
	width.name = "HouseWingWidth"
	var length := _numeric_card("Вылет пристройки", styles.get("wing_length_m", 2.0), 1.0, 3.0, 0.25, "м", panel)
	length.name = "HouseWingDepth"
	var apply := _button("Применить пристройку", "WorkshopCardButton")
	apply.name = "ApplyContourWing"
	apply.pressed.connect(func():
		width.apply()
		length.apply()
		_rebuild_house(house, {"wing_side": 1 + (side.selected - 1) % 2 if side.selected > 0 else 0,
			"wing_on_side": side.selected >= 3, "wing_width_m": width.value, "wing_length_m": length.value},
			"Изменить пристройку дома"))
	panel.add_child(apply)


func _draw_room_shell_wall(overlay: Control, camera: Camera3D, layout: Dictionary) -> void:
	var motion: Dictionary = _contour_wall_drag.get("move", {})
	var points: PackedVector2Array = motion.get("points", layout.points)
	var selected: int = _contour_wall_drag.get("edge", _contour_edge.get("index", -1))
	for i in points.size():
		var a := _contour_world(layout, points[i])
		var b := _contour_world(layout, points[(i + 1) % points.size()])
		var color := Color("f18b78") if motion.has("error") else SELECTED if i == selected else OUTLINE
		_draw_grid_segment(overlay, camera, a, b, color, 3.2 if i == selected else 1.8)
		if _contour_operation != 1: _draw_wall_handle(overlay, camera, (a + b) * 0.5, color)
	if _contour_operation == 1 and not _contour_edge.is_empty():
		var color := SELECTED if _contour_edge.get("error", "").is_empty() else Color("f18b78")
		_draw_wall_handle(overlay, camera, _contour_world(layout, _contour_edge.point), color)


func _house_contour_card(house: Node3D) -> void:
	var edit := _button("Изменить контур", "WorkshopPrimaryButton", "GridMap")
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
	_message("Потяните стену в 3D." if house.has_meta(Rooms.SHELL_META) else "Потяните угол в 3D. Отпустите, чтобы применить контур.")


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
	if styles.has(Site.CONTOUR): return Site.contour_wall_storeys(styles)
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
	var overhang: Vector2 = data.get("overhang_axes", Vector2.ONE * float(data.get("overhang", Facade.Plot.ROOF_OVERHANG)))
	var width := _numeric_card("Свес по ширине", overhang.x, 0.125, 1.25, 0.025, "м")
	var depth := _numeric_card("Свес по длине", overhang.y, 0.125, 1.25, 0.025, "м")
	var height := _numeric_card("Высота крыши", data.get("height", 1.25), 0.25, 3.0, 0.05, "м")
	width.tooltip_text = "Дополнительная ширина с каждой стороны дома."
	depth.tooltip_text = "Дополнительная длина спереди и сзади дома."
	var apply := _button("Изменить высоту и свесы", "WorkshopCardButton")
	apply.pressed.connect(func():
		for field in [width, depth, height]: field.apply()
		_edit_house_style(Site.roof_color_index(styles), {
			"roof_overhang_axes": Vector2(width.value, depth.value), "roof_rise_m": height.value}))
	_cards.add_child(apply)


func _legacy_roof_details_cards(house: Node3D, styles: Dictionary) -> void:
	var selected_shape := Site.roof_shape(styles)
	var color := _choice_card("Цвет кровли", Site.ROOF_TINTS, Site.roof_color_index(styles))
	color.item_selected.connect(func(index: int): _edit_house_style(index))
	_roof_texture_card(styles, int(styles.get("roof_texture", 0)))
	if selected_shape != Site.Layout.ROOF_FLAT:
		_roof_detail_card(_cards, "Цвет парапета" if selected_shape == Site.Layout.ROOF_PARAPET else "Цвет карниза", "roof_eave",
			["По умолчанию", "Тёплый коричневый", "Тёмный коричневый", "Светлый серо-бежевый"], styles)
	if selected_shape in [Site.Layout.ROOF_GABLE, Site.Layout.ROOF_HIP]:
		_roof_detail_card(_cards, "Профиль карниза", "roof_eave_profile", Site.Plot.EAVE_PROFILES, styles)
	if selected_shape == Site.Layout.ROOF_GABLE:
		_roof_detail_card(_cards, "Цвет фронтона", "roof_gable", ["В цвет стены"] + CARDS.wall, styles)
		var ridge_default := "Как кровля" if int(styles.get("roof_texture", 0)) > 0 else "Без накладки"
		_roof_detail_card(_cards, "Конёк", "roof_ridge", [ridge_default] + Site.ROOF_TINTS, styles)
		if styles.get("corner_offsets_m", PackedVector2Array()).is_empty():
			_roof_detail_card(_cards, "Дымоход", "chimney", ["Без дымохода", "Каменный"], styles)
			if styles.get("chimney", false):
				_roof_detail_card(_cards, "Колпак дымохода", "chimney_cap", ["Открытый", "Плоский металлический", "Двускатный"], styles)
			_roof_detail_card(_cards, "Балки фронтона", "braces", ["Только обводка", "С раскосами"], styles)
			_roof_detail_card(_cards, "Слуховое окно", "dormer", ["Без окна", "Правый скат", "Левый скат"], styles)
			_roof_detail_card(_cards, "Окно во фронтоне", "gable_window", ["Без окна", "Переднее"], styles)
	if house.has_node("WingRoof"):
		_roof_detail_card(_cards, "Цвет кровли пристройки", "wing_roof_color", ["Как основная"] + Site.ROOF_TINTS, styles)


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
			field.name = "NewHouse" + key.to_pascal_case()
			field.value_changed.connect(_set_house_size.bind(key))
	else:
		for axis in 2:
			var field := _numeric_card("Ширина участка" if axis == 0 else "Глубина участка",
				_custom_lot[axis], Site.LOT_MIN_SIZE, Site.LOT_MAX_SIZE, 1.0, "м")
			field.value_changed.connect(_set_lot_size.bind(axis))


func _set_house_size(value: float, key: String) -> void:
	_custom_house[key] = value
	_preview_new_house()
	_plugin.update_overlays()


func _set_lot_size(value: float, axis: int) -> void:
	_custom_lot[axis] = int(value)
	if _tool == "quarter":
		_preview_quarter()
	elif _pointer.is_finite():
		var result := _draft_lot("preview", _site.read_plan().regions, _pointer, 2)
		_lot_preview = result.get("region", {})
		_plugin.update_overlays()


func _river_cards() -> void:
	var connected := _scene.get_node_or_null("ConnectedWater") as ConnectedWater
	var bake_path := ""
	if connected != null:
		bake_path = connected.runoff_prepared_path if connected.water_mode == ConnectedWater.WaterMode.GRID else connected.prepared_water_path
	if not bake_path.is_empty():
		var bake := _button("Сохранить и запечь воду", "WorkshopCardButton", "Save")
		bake.name = "BakeNativeWater"
		bake.tooltip_text = "Сохраняет карту и готовит данные течения и волн в фоне."
		bake.disabled = _water_bake_pid > 0
		bake.pressed.connect(_bake_native_water)
		_cards.add_child(bake)
	if _path_points.size() >= 2:
		var fit := _button("Подогнать уровень по берегам", "WorkshopSegmentButton")
		fit.name = "FitRiverBanks"
		fit.tooltip_text = "Показывает понижение воды до применения русла. Стыки с озером и каналом сохраняют свой уровень."
		fit.disabled = not _river_preview.has("axis") or _river_point >= 0
		fit.pressed.connect(_fit_river_banks)
		_cards.add_child(fit)
	var authored_lakes: bool = _river_settings.get("authored_lake_ends", false)
	var lake := Watercourse.lake_at(_site, _path_points[0], authored_lakes) if not _path_points.is_empty() else {}
	var receiving := Watercourse.lake_at(_site, _path_points[-1], authored_lakes) if _path_points.size() >= 2 and _river_link.is_empty() else {}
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
		if not _river_id.is_empty():
			var move := _button("Переместить выбранную точку", "WorkshopSegmentButton")
			move.pressed.connect(func(): _begin_river_point_move(_river_width_point))
			_cards.add_child(move)
		var insert := _button("Вставить точку на русле", "WorkshopSegmentButton", "Add")
		insert.name = "InsertRiverPoint"
		insert.toggle_mode = true
		insert.set_pressed_no_signal(_river_inserting)
		insert.toggled.connect(func(enabled: bool):
			_river_inserting = enabled
			_river_point = -1
			_message("Щёлкните по линии русла между соседними точками." if enabled else INSTRUCTIONS.river)
			_plugin.update_overlays())
		_cards.add_child(insert)
		if _river_preview.has("point"):
			var station: Vector2 = _river_preview.point
			var closest := 0
			for index in range(1, _path_points.size()):
				if station.distance_squared_to(_path_points[index]) < station.distance_squared_to(_path_points[closest]):
					closest = index
			var select_issue := _button("Выбрать точку у ошибки", "WorkshopSegmentButton")
			select_issue.pressed.connect(_select_river_width_point.bind(closest))
			_cards.add_child(select_issue)
		_add_river_point_width_cards()
		_add_river_point_level_cards()
		_add_river_section_cards()
		_add_starting_water_cards()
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


func _add_starting_water_cards() -> void:
	var controller := _scene.get_node_or_null("ConnectedWater")
	if _river_id.is_empty() or controller == null or (controller.get("runoff_source") as NodePath).is_empty(): return
	var preview := _button("Стартовая вода", "WorkshopCardButton", "PlaneMesh")
	preview.toggle_mode = true
	preview.set_pressed_no_signal(_starting_water_enabled)
	preview.toggled.connect(func(enabled: bool):
		if enabled:
			_starting_water_enabled = true
			_refresh_starting_water()
		else:
			_close_starting_water()
		_refresh_cards())
	_cards.add_child(preview)
	if not _starting_water_enabled: return
	var caustics := _button("Настроить каустики", "WorkshopCardButton")
	caustics.tooltip_text = "Открывает параметры дна у узла ConnectedWater в инспекторе."
	caustics.pressed.connect(func() -> void:
		EditorInterface.edit_node(controller)
		EditorInterface.inspect_object.call_deferred(controller, "runoff_caustic_enabled", true))
	_cards.add_child(caustics)
	var ripples := _button("Настроить рябь", "WorkshopCardButton")
	ripples.tooltip_text = "Открывает рисунки и настройки ряби у узла ConnectedWater в инспекторе."
	ripples.pressed.connect(func() -> void:
		EditorInterface.edit_node(controller)
		EditorInterface.inspect_object.call_deferred(controller, "runoff_normal_ripple_pattern", true))
	_cards.add_child(ripples)
	var save := _button("Сохранить профиль", "WorkshopCardButton")
	save.disabled = not _river_fit_preview.is_empty()
	if save.disabled: save.tooltip_text = "Подгонка уровня сохраняется через «Применить русло» вместе с выемкой."
	save.pressed.connect(_save_starting_water)
	_cards.add_child(save)
	_starting_water_flow_button = _button("Вернуть профиль" if is_instance_valid(_starting_water) and _starting_water.active else "Пустить течение", "WorkshopCardButton")
	_starting_water_flow_button.pressed.connect(_toggle_starting_water_flow)
	_cards.add_child(_starting_water_flow_button)


func _close_starting_water() -> void:
	_starting_water_enabled = false
	if is_instance_valid(_starting_water): _starting_water.queue_free()
	_starting_water = null
	_starting_water_flow_button = null


func _queue_starting_water() -> void:
	if not _starting_water_enabled or _starting_water_pending: return
	_starting_water_pending = true
	_refresh_starting_water.call_deferred()


func _draft_starting_water(plan: Resource) -> String:
	var index: int = plan.index_of(_river_id)
	if index < 0: return "Сначала выбери существующее русло."
	var region: Dictionary = plan.regions[index]
	if _path_points != region.points_m: return "Верни точки на прежние места или сначала примени изменение русла."
	var settings: Dictionary = region.parameters.merged(region.native_water, true)
	for key in ["point_levels", "point_widths"]:
		settings[key] = _river_settings.get(key, {}).duplicate()
	if _river_settings.has("bank_fit"):
		for key in ["bank_fit", "source_m", "end_m"]: settings[key] = _river_settings[key]
	else:
		settings.erase("bank_fit")
	var profile := Watercourse.starting_profile(region.points_m, settings)
	if profile.has("error"): return str(profile.error)
	for key in ["point_levels", "point_widths"]: region.native_water[key] = settings[key]
	for key in ["bank_fit", "source_m", "end_m"]:
		if settings.has(key): region.native_water[key] = settings[key]
		else: region.native_water.erase(key)
	return ""


func _refresh_starting_water() -> void:
	_starting_water_pending = false
	if not _starting_water_enabled or not is_instance_valid(_scene) or _site == null: return
	var plan: Resource = _site.read_plan()
	var error := _draft_starting_water(plan)
	if not error.is_empty():
		_message(error)
		return
	var controller := _scene.get_node_or_null("ConnectedWater")
	if controller == null: return
	if not is_instance_valid(_starting_water):
		_starting_water = RunoffGrid.build(controller, _site.map, _scene, plan)
		if _starting_water == null:
			_message("Стартовая вода недоступна. Проверь источник и режим Forward+.")
			return
		var pending := _starting_water
		var deadline := Time.get_ticks_msec() + 6000
		while is_instance_valid(pending) and not pending.initialized and pending.failure.is_empty() and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		if not _starting_water_enabled or not is_instance_valid(pending) or _starting_water != pending: return
		if not pending.initialized:
			var reason: String = pending.failure
			_close_starting_water()
			_refresh_cards()
			_message("Предпросмотр не запустился." if reason.is_empty() else reason)
			return
		plan = _site.read_plan()
		if not _draft_starting_water(plan).is_empty(): return
	if _starting_water.initialized:
		_starting_water.preview_profiles(RunoffGrid.profiles_for(_site, controller, plan))
		if is_instance_valid(_starting_water_flow_button): _starting_water_flow_button.text = "Пустить течение"
		if _river_fit_preview.is_empty():
			_message("Стартовая вода · измени высоту или ширину точки. Профиль сохраняется вместе с картой.")


func _toggle_starting_water_flow() -> void:
	if not is_instance_valid(_starting_water) or not _starting_water.initialized: return
	if _starting_water.active:
		_refresh_starting_water()
	else:
		_starting_water.active = true
		_starting_water_flow_button.text = "Вернуть профиль"


func _save_starting_water() -> void:
	if not _river_fit_preview.is_empty():
		_message("Подгонку уровня примените вместе с руслом.")
		return
	var before: Resource = Site.Plan.read(_site.map)
	var after: Resource = _site.read_plan()
	var error := _draft_starting_water(after)
	if not error.is_empty():
		_message(error)
		return
	var undo := _plugin.get_undo_redo()
	undo.create_action("Сохранить профиль стартовой воды", UndoRedo.MERGE_DISABLE, _scene)
	undo.add_do_method(self, "_apply_starting_water_plan", _site.map, after, _river_id)
	undo.add_undo_method(self, "_apply_starting_water_plan", _site.map, before, _river_id)
	undo.commit_action()
	_message("Профиль применён. Ctrl+S сохраняет его в карте.")


func _apply_starting_water_plan(map: EmberMapLoader, plan: Resource, id: String) -> void:
	if not is_instance_valid(map): return
	map.set_meta(Site.Plan.META, plan)
	if _site == null or _site.map != map or _river_id != id: return
	var water: Dictionary = plan.regions[plan.index_of(id)].native_water
	for key in ["point_levels", "point_widths"]: _river_settings[key] = water.get(key, {}).duplicate()
	if water.has("bank_fit"): _river_settings.bank_fit = water.bank_fit
	else: _river_settings.erase("bank_fit")
	_refresh_river_preview()
	_refresh_cards()
	_plugin.update_overlays()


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
		if not levels.has(_river_level_point) or shore_locked or _river_settings.has("bank_fit"):
			height = Watercourse.level_at(_river_preview, station)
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
	_release_river_bank_fit()
	var levels: Dictionary = _river_settings.get("point_levels", {})
	levels[_river_level_point] = height
	_river_settings.point_levels = levels
	_river_point = -1
	_refresh_river_preview()
	_plugin.update_overlays()


func _reset_river_point_level() -> void:
	_release_river_bank_fit()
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


func _add_river_section_cards() -> void:
	for spec in [["depth", "Глубина точки", "point_depths", 0.25], ["shore", "Откос у точки", "point_shores", 0.5]]:
		var kind: String = spec[0]
		var key: String = spec[2]
		var values: Dictionary = _river_settings.get(key, {})
		var value: float = values.get(_river_width_point, _river_settings[kind + "_m"])
		if _river_preview.has("axis"):
			var axis: Curve2D = _river_preview.axis
			value = Watercourse.section_at(_river_preview, kind, axis.get_closest_offset(_path_points[_river_width_point]))
		var field := _numeric_card(spec[1], value, spec[3], 8.0, 0.05, "м")
		field.name = ("RiverPoint" + kind.capitalize())
		field.value_changed.connect(func(next: float):
			values[_river_width_point] = next
			_river_settings[key] = values
			_river_point = -1
			_refresh_river_preview()
			_plugin.update_overlays())
		var reset := _button("Общий профиль точки" if kind == "depth" else "Общий откос точки", "WorkshopSegmentButton")
		reset.pressed.connect(func():
			values.erase(_river_width_point)
			_river_settings[key] = values
			_river_point = -1
			_refresh_river_preview()
			_refresh_cards()
			_plugin.update_overlays())
		_cards.add_child(reset)


func _river_section_handles() -> Array[Dictionary]:
	if _river_width_point < 0 or _river_width_point >= _path_points.size() or not _river_preview.has("axis"):
		return []
	var axis: Curve2D = _river_preview.axis
	var station := axis.get_closest_offset(_path_points[_river_width_point])
	var frame := Site.Math.road_frame(axis, station)
	var center := frame.origin + _site.origin
	var right := Vector3(frame.x.x, 0.0, frame.x.y)
	var surface := Vector3(center.x, Watercourse.level_at(_river_preview, station), center.y)
	var width := Watercourse.width_at(_river_preview, station)
	var depth := Watercourse.section_at(_river_preview, "depth", station)
	var shore := Watercourse.section_at(_river_preview, "shore", station)
	var handles: Array[Dictionary] = [
		{"key": "point_widths", "label": "Ширина", "at": surface + right * width * 0.5, "from": surface,
			"axis": right * 0.5, "value": width, "limits": Vector2(Watercourse.MIN_WIDTH, Watercourse.MAX_WIDTH)},
		{"key": "point_depths", "label": "Глубина", "at": surface + Vector3.DOWN * depth, "from": surface,
			"axis": Vector3.DOWN, "value": depth, "limits": Vector2(0.25, 8.0)},
		{"key": "point_shores", "label": "Откос", "at": surface - right * (width * 0.5 + shore), "from": surface - right * width * 0.5,
			"axis": -right, "value": shore, "limits": Vector2(0.5, 8.0)},
	]
	if _river_width_point > 0 and _river_width_point < _path_points.size() - 1:
		handles.append({"key": "point_levels", "label": "Уровень воды", "at": surface + Vector3.UP * 0.8,
			"from": surface, "axis": Vector3.UP, "value": surface.y, "limits": Vector2(-512.0, 512.0)})
	return handles


func _river_control_position(index: int) -> Vector3:
	var point := _path_points[index] + _site.origin
	var level: float = lerpf(_river_settings.source_m, _river_settings.end_m,
		float(index) / maxi(1, _path_points.size() - 1))
	level = float(_river_settings.get("point_levels", {}).get(index, level))
	if _river_preview.has("axis"):
		var axis: Curve2D = _river_preview.axis
		level = Watercourse.level_at(_river_preview, axis.get_closest_offset(_path_points[index]))
	return Vector3(point.x, level, point.y)


func _pick_river_point_handle(camera: Camera3D, event: InputEvent) -> bool:
	if not _plain_point_click(event) or _river_inserting or not _river_section_drag.is_empty(): return false
	var points := PackedVector3Array()
	for index in _path_points.size(): points.append(_river_control_position(index))
	var index := _point_handle_at(camera, points, event.position, 9.0)
	if index < 0: return false
	_select_river_width_point(index)
	if not _river_id.is_empty() and event.double_click: _begin_river_point_move(index)
	else: _message("Точка %d. Её параметры справа." % (index + 1))
	return true


func _begin_river_point_move(index: int) -> void:
	_river_inserting = false
	_river_point = index
	_refresh_cards()
	_message("Щёлкните по новому месту точки %d." % (index + 1))
	_plugin.update_overlays()


func _river_section_input(camera: Camera3D, event: InputEvent) -> bool:
	if not _river_section_drag.is_empty():
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_river_section_drag.clear()
		elif event is InputEventMouseMotion:
			var axis: Vector2 = _river_section_drag.screen_axis
			var delta: Vector2 = event.position - _river_section_drag.pixel
			var limits: Vector2 = _river_section_drag.limits
			_river_section_drag.next = clampf(snappedf(_river_section_drag.value + delta.dot(axis) / axis.length_squared(), 0.05), limits.x, limits.y)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			var key: String = _river_section_drag.key
			if key == "point_levels": _release_river_bank_fit()
			var values: Dictionary = _river_settings.get(key, {})
			values[_river_width_point] = _river_section_drag.next
			_river_settings[key] = values
			_river_section_drag.clear()
			_river_point = -1
			_refresh_river_preview()
			_refresh_cards()
		else:
			return false
		_plugin.update_overlays()
		return true
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT \
			or _river_inserting or event.shift_pressed or event.alt_pressed or event.is_command_or_control_pressed() \
			or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		return false
	var nearest := 12.0
	for handle in _river_section_handles():
		var at: Vector3 = handle.at
		if camera.is_position_behind(at): continue
		var pixel := camera.unproject_position(at)
		var distance := pixel.distance_to(event.position)
		if distance >= nearest: continue
		var screen_axis := camera.unproject_position(at + Vector3(handle.axis)) - pixel
		if screen_axis.length_squared() < 4.0: continue
		nearest = distance
		_river_section_drag = handle.merged({"pixel": event.position, "screen_axis": screen_axis, "next": handle.value})
	return not _river_section_drag.is_empty()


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
	var water := scene.get_node_or_null("ConnectedWater") as ConnectedWater
	var runoff := water != null and water.water_mode == ConnectedWater.WaterMode.GRID
	var args := PackedStringArray(["--path", root_path, "--log-file", log])
	if runoff:
		args.append_array(["--rendering-method", "forward_plus", "--resolution", "640x360", "--disable-vsync"])
	else:
		args.append("--headless")
	args.append_array(["--script", "res://tools/prepare_native_water.gd", "--",
		"bake-runoff" if runoff else "bake-water",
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
	if key in ["source_m", "end_m"]: _release_river_bank_fit()
	_river_settings[key] = value
	_refresh_river_preview()
	if key == "width_m" and _river_width_point >= 0 and _river_width_point < _path_points.size():
		var field := _cards.find_child("RiverPointWidth", true, false) as SpinBox
		if field != null: field.set_value_no_signal(_river_point_width())
	_plugin.update_overlays()


func _water_level_cards() -> void:
	var sea := Watercourse.sea_level_target(_site)
	var open_sea := _button("Море", "WorkshopSegmentButton")
	open_sea.name = "SelectSeaLevel"
	open_sea.disabled = sea.is_empty()
	open_sea.pressed.connect(_select_water_level.bind(sea))
	_cards.add_child(open_sea)
	var lakes := Watercourse.level_lakes(_site)
	var lake := _button("Озеро" if lakes.size() == 1 else "Выбрать озеро в 3D", "WorkshopSegmentButton")
	lake.name = "SelectLakeLevel"
	lake.disabled = lakes.is_empty()
	lake.pressed.connect(func():
		if lakes.size() == 1:
			var mesh := lakes[0]
			var bounds := mesh.get_aabb()
			var center := mesh.to_global(bounds.get_center())
			var target := Watercourse._mesh_lake_at(_site, mesh, _site.coords(center))
			if not target.is_empty():
				_select_water_level(target)
				return
		_water_level_target = {}
		_water_level_preview = {}
		_refresh_cards()
		_message("Щёлкните по поверхности нужного озера.")
		_plugin.update_overlays())
	_cards.add_child(lake)
	if _water_level_target.is_empty(): return
	var surface := _site.props.get_node_or_null(_water_level_target.path)
	var title := "Море" if surface == _site.terrain else "Озеро"
	_tool_dock.set_target("Уровень воды", title)
	var level := _numeric_card("Высота воды", _water_level_value, -512.0, 512.0, 0.05, "м")
	level.value_changed.connect(_preview_water_level)
	var apply := _button("Применить уровень", "WorkshopCardButton", "PlaneMesh")
	apply.pressed.connect(_commit_water_level)
	_cards.add_child(apply)


func _select_water_level(target: Dictionary) -> void:
	_water_level_target = target
	_water_level_value = target.level
	_refresh_cards()
	_preview_water_level(_water_level_value)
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
				_message("Укажите новое место точки или задайте её высоту или ширину справа.")
				_plugin.update_overlays()
				return
		_message("Выберите точку русла или щёлкните по линии с Ctrl, чтобы вставить точку.")
		return
	if _path_points.is_empty():
		var source := _site.sample(point)
		if not source.get("solid", false):
			_message("Выберите точку истока на Terrain3D.")
			return
		var height: float = float(source.position.y) - 0.25
		var lake := Watercourse.lake_at(_site, point, true)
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
		_river_settings.authored_lake_ends = true
		_river_settings.end_m = _river_settings.source_m
		_river_settings.erase("outlet_m")
		_river_settings.erase("point_levels")
		_river_settings.erase("point_widths")
		_river_settings.erase("point_depths")
		_river_settings.erase("point_shores")
		_path_points.append(point)
		_refresh_cards()
		_message("Исток · %.2f м. Поставьте следующую точку." % lake.level if not lake.is_empty()
			else "Задайте уровень воды у истока и продолжите линию.")
		return
	if _river_id.is_empty() and (not _river_link.is_empty() or _path_points.size() >= 32):
		_message("Enter применяет русло. Backspace удаляет последнюю точку.")
		return
	var at_end := _river_id.is_empty() or _river_point == _path_points.size() - 1
	if at_end or _river_point == 0: _river_settings.authored_lake_ends = true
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


func _insert_river_point(pointer: Vector2) -> void:
	if _path_points.size() < 2 or _path_points.size() >= 32: return
	var nearest := 2.25
	var insert := -1
	var at := Vector2.INF
	for index in range(1, _path_points.size()):
		var start := _path_points[index - 1]
		var end := _path_points[index]
		var point := Geometry2D.get_closest_point_to_segment(pointer, start, end)
		var distance := point.distance_squared_to(pointer)
		if distance >= nearest or minf(point.distance_to(start), point.distance_to(end)) < 1.0: continue
		nearest = distance
		insert = index
		at = point
	if insert < 0:
		_message("Щёлкните ближе к линии, оставив хотя бы 1 м до соседних точек.")
		return
	_path_points.insert(insert, at)
	_river_inserting = false
	for key in ["point_levels", "point_widths", "point_depths", "point_shores"]:
		var prior: Dictionary = _river_settings.get(key, {})
		var shifted := {}
		for index in prior:
			shifted[index + 1 if index >= insert else index] = prior[index]
		_river_settings[key] = shifted
	_select_river_width_point(insert)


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
	_river_fit_preview = {}
	_river_id = river.id
	_river_targets = Watercourse.edit_targets(_site, plan, _river_id)
	_path_points = river.points_m.duplicate()
	_river_link = river.get("river_join", {}).duplicate()
	_river_source_host = heights.get("source_host", "")
	_river_settings = {"width_m": river.parameters.width_m, "depth_m": river.parameters.depth_m,
		"shore_m": river.parameters.get("shore_m", Watercourse.BANK),
		"source_m": heights.source_m, "end_m": heights.end_m,
		"flow": river.parameters.get("flow", Site.Math.RIVER_DEFAULTS.flow)}
	if heights.get("authored_lake_ends", false): _river_settings.authored_lake_ends = true
	if heights.has("outlet_m"): _river_settings.outlet_m = heights.outlet_m
	if heights.has("bank_fit"): _river_settings.bank_fit = heights.bank_fit
	if heights.has("point_levels"): _river_settings.point_levels = heights.point_levels.duplicate()
	for key in ["point_widths", "point_depths", "point_shores"]:
		if heights.has(key): _river_settings[key] = heights[key].duplicate()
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


func _fit_river_banks() -> void:
	if not _river_preview.has("axis") or _river_point >= 0: return
	var existing := _site.find_piece(Watercourse.TAG, _river_id)
	var heights := {}
	if existing != null:
		var previous: Array[Node3D] = [existing]
		for branch: Dictionary in Watercourse.dependents(_site.read_plan(), _river_id):
			var node := _site.find_piece(Watercourse.TAG, branch.id)
			if node != null: previous.append(node)
		var restored := Watercourse._restore_cuts(_site.terrain, previous, true)
		if restored.has("error"):
			_message(restored.error)
			return
		heights = restored.heights
	var fit := Watercourse.fit_to_banks(_site, _river_preview, heights)
	if fit.has("error"):
		_river_preview.merge(fit, true)
		_message(fit.error)
		_plugin.update_overlays()
		return
	if fit.is_empty():
		_message("Уровень уже помещается между берегами.")
		return
	var before := _river_preview
	var original := _river_settings.duplicate(true)
	var original_fit := _river_fit_preview
	_river_settings.merge(fit, true)
	_river_fit_preview = {"previous": before, "points": _path_points.duplicate(), "heights": heights}
	_refresh_river_preview()
	if _river_preview.has("error"):
		var reason: String = _river_preview.error
		_river_settings = original
		_river_fit_preview = original_fit
		_refresh_river_preview()
		_message(reason)
	_refresh_cards()
	_plugin.update_overlays()


func _release_river_bank_fit() -> void:
	if not _river_settings.erase("bank_fit"): return
	_river_fit_preview = {}
	if not _river_preview.has("axis"): return
	var axis: Curve2D = _river_preview.axis
	var levels := {}
	for index in range(1, _path_points.size() - 1):
		var station := axis.get_closest_offset(_path_points[index])
		if station < float(_river_preview.get("sea_station", INF)) - 0.05:
			levels[index] = Watercourse.level_at(_river_preview, station)
	_river_settings.point_levels = levels


func _refresh_river_preview(moving_point := false) -> void:
	if not _river_fit_preview.is_empty() and _river_fit_preview.points != _path_points:
		_river_fit_preview = {}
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
	var settings := _river_settings
	if moving_point and _river_point in [0, points.size() - 1]:
		settings = settings.merged({"authored_lake_ends": true}, true)
	var draft := {"points_m": points, "parameters": settings, "native_water": {"source_host": _river_source_host},
		"river_join": {"host": join.target.id, "fraction": join.fraction} if not join.is_empty() else {}}
	_river_preview = Watercourse.record_profile(_site, draft, _river_targets)
	if not _river_preview.has("error"):
		var plan := _site.read_plan()
		var bank := Watercourse.protected_bank(_river_preview)
		if not bank.is_empty():
			var issue := Watercourse.conflict_detail(_site, plan, bank, _river_preview)
			if issue.is_empty() and not moving_point:
				issue = Watercourse._bank_support_issue(_site, _river_preview, _river_fit_preview.get("heights", {}), {})
			_river_preview.merge(issue, true)
		if not _river_id.is_empty() and not _river_preview.has("error"):
			var branches := Watercourse.dependent_preview(_site, plan, _river_id, _river_preview)
			_river_preview.branches = branches.profiles
			if branches.has("error"): _river_preview.error = branches.error
	var status := "Поставленная линия готова · Enter или «Применить русло»."
	if not join.is_empty():
		status = "Примыкание · уровень %.2f м · Enter применяет." % float(join.level)
	elif Watercourse.adjustable_outlet(_site, _river_preview.get("receiving_lake", {})):
		status = "Стык с морем на %.2f м · Enter применяет." % float(_river_preview.finish)
	elif _river_preview.get("same_lake", false):
		status = "Русло возвращается в исходное озеро на уровне %.2f м · Enter применяет." % float(_river_preview.finish)
	elif not _river_preview.get("receiving_lake", {}).is_empty():
		status = "Впадение в озеро · уровень %.2f м · Enter применяет." % float(_river_preview.finish)
	if not _river_preview.get("branches", []).is_empty():
		status = "Притоков в предпросмотре: %d · Enter применяет всю правку." % _river_preview.branches.size()
	if not _river_fit_preview.is_empty() and not moving_point:
		status = "Голубая линия — новый уровень. Enter применяет, Esc сбрасывает."
	var fit := _cards.find_child("FitRiverBanks", true, false) as Button
	if fit != null: fit.disabled = not _river_preview.has("axis") or _river_point >= 0
	_message(_river_preview.get("error", status))
	_queue_starting_water()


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
		if _river_settings.get("authored_lake_ends", false): region.native_water.authored_lake_ends = true
		if _river_settings.has("outlet_m"): region.native_water.outlet_m = _river_settings.outlet_m
		if _river_settings.has("bank_fit"): region.native_water.bank_fit = _river_settings.bank_fit
		if _river_settings.has("point_levels"): region.native_water.point_levels = _river_settings.point_levels.duplicate()
		for key in ["point_widths", "point_depths", "point_shores"]:
			if _river_settings.has(key): region.native_water[key] = _river_settings[key].duplicate()
		if not _river_source_host.is_empty(): region.native_water.source_host = _river_source_host
		region.river_join = _river_link.duplicate()
	var staged := Watercourse.stage_edit(_site, plan, region, remove)
	if staged.has("error"):
		_river_preview.merge(staged, true)
		_message(staged.error)
		_plugin.update_overlays()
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
	var widths := _canal_width_handles(axis, canal)
	var width_handle := _point_handle_at(camera, widths, event.position)
	if width_handle >= 0:
		var start := _road_drag_ground(camera, event.position, canal)
		if not start.is_finite(): return EditorPlugin.AFTER_GUI_INPUT_STOP
		_canal_feedback = {}
		_road_drag = {"index": _corner_index, "road": road.duplicate(true), "plan": plan,
			"points": points, "original": points, "canal": canal, "start": start, "error": "",
			"width_origin": widths[0].distance_to(widths[1]),
			"width_direction": Vector2(widths[1].x - widths[0].x, widths[1].z - widths[0].z).normalized()
				* (-1.0 if width_handle == 0 else 1.0)}
		_message("Тяните край воды · отпустите для применения · Esc отменяет.")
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
			_canal_feedback = {}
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
		_canal_feedback = {}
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
	if _tool in ["road", "curve", "branch", "bridge", "road_points", "map_passage", "roadside"]:
		var end := ray + direction * limit
		var world := _site.props.get_world_3d()
		var physical := world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ray, end, 1))
		var node := physical.get("collider") as Node
		while node != null and node != _site.props:
			if node.has_meta(Site.ROAD) or (_tool == "map_passage" and physical.normal.y > 0.55):
				var at: Vector3 = physical.position
				if hit.is_empty() or ray.distance_squared_to(at) <= ray.distance_squared_to(hit.position) + 0.01:
					var id: String = node.get_meta(Site.ROAD, "")
					hit = {"position": at, "normal": physical.normal, "kind": "Настил" if id.is_empty() else "Дорога", "road": id}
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
	if _lot_uses_corners(): return 1.0
	if _mode == 0 and _tool in FREE_MAP_TOOLS and not _snap_map_grid: return 0.0
	return 0.25 if _tool in TERRACE_TOOLS or _tool in ["river", "basement_entry"] else 0.5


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
	elif not points.is_empty():
		var span := _tool == "curve" and _road_span_toggle.button_pressed
		target = _road_placement_finish(_pointer, _snap_road_point(_pointer), span)
	if not target.is_empty():
		var label: String = target.get("label", "Дорога")
		var occupied: bool = target.get("occupied", false)
		var edit_end := points.is_empty() and _tool == "curve" and not _separate_segment and not _road_span_toggle.button_pressed
		if edit_end: label = "Править дорогу" if occupied else "Продлить дорогу"
		_move_grid_to_map_anchor(target.point, label, true)
		_grid_on_linked_road(str(target.get("anchor_road", target.get("host", ""))))
		if target.has("error"): _surface_cursor.error = target.error
		elif not points.is_empty() and not _road_support_error.is_empty(): _surface_cursor.error = _road_support_error
		elif occupied and not edit_end: _surface_cursor.error = "Этот конец дороги занят"
	elif points.is_empty() and _tool == "curve" and _surface_cursor.has("road"):
		_surface_cursor.kind = "Править дорогу"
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


func _point_handle_at(camera: Camera3D, handles: PackedVector3Array, pixel: Vector2, radius := 13.0) -> int:
	var closest := -1
	var distance := radius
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
	if _road_drag.has("width_origin"):
		if not point.is_finite(): return
		var delta: Vector2 = point - _road_drag.start
		var direction: Vector2 = _road_drag.width_direction
		var minimum := 5.0 * Canal.WATER_WIDTH_FRACTION
		var maximum := Site.Math.MAX_BANK_GAP * Canal.WATER_WIDTH_FRACTION
		var width := clampf(snappedf(float(_road_drag.width_origin) + 2.0 * delta.dot(direction), 0.05), minimum, maximum)
		if is_equal_approx(width, _road_width_preview): return
		_road_width_preview = width
		_canal_feedback = {}
		var field := _cards.find_child("PathPointWidth", true, false) as SpinBox
		if field != null: field.set_value_no_signal(width)
		_queue_road_drag_preview()
		_plugin.update_overlays()
		return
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
	_queue_road_drag_preview()
	_message(error if not error.is_empty() else ("Тяните перекрёсток · отпустите для применения · Esc отменяет."
		if _road_drag.has("junction") else "Тяните точку · отпустите для применения · Esc отменяет."))
	_plugin.update_overlays()


func _queue_road_drag_preview() -> void:
	if _tool == "road_points" and _editable_canal(_selected) != null:
		_canal_preview_timer.start()
		return
	if _road_preview_pending: return
	_road_preview_pending = true
	get_tree().create_timer(0.12).timeout.connect(_refresh_road_drag_preview)


func _refresh_road_drag_preview() -> void:
	_road_preview_pending = false
	if _active and _tool == "road_points" and _road_drag.is_empty() and not _canal_street_widths.is_empty():
		var canal := _editable_canal(_selected)
		if canal != null:
			var guide := _canal_guide(_site.read_plan(), canal)
			_canal_feedback = _preview_canal_axis(canal, guide.points_m, PackedFloat32Array(), _canal_street_widths)
			_message(_canal_feedback.get("error", "Проверьте кромки улиц. Стыки будут проверены при применении."))
			_plugin.update_overlays()
		return
	if _active and _tool == "road_points" and is_finite(_road_width_preview) and _corner_index >= 0:
		var canal := _editable_canal(_selected)
		if canal != null:
			var guide := _canal_guide(_site.read_plan(), canal)
			if not guide.is_empty() and _corner_index < guide.points_m.size():
				_canal_feedback = _preview_canal_axis(canal, guide.points_m, _canal_gaps(guide, _road_width_preview))
				_message(_canal_feedback.get("error", "Отпустите ручку или примените ширину справа."))
				_plugin.update_overlays()
			return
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
		staged = _preview_canal_axis(canal, _road_drag.points)
	else:
		staged = _stage_road(_road_drag.points, id, {}, true, PackedFloat32Array(), _road_drag.get("finish", {}))
	_road_drag.dependencies = staged if canal != null or staged.has("error") else _road_dependency_preview(staged)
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
	_canal_preview_timer.stop()
	var draft := _road_drag
	_road_drag = {}
	var index: int = plan.index_of(draft.road.id) if plan != null else -1
	if plan != draft.plan or index < 0 or plan.regions[index] != draft.road:
		_message("План изменился. Выберите точку заново.")
	elif draft.has("width_origin"):
		if is_finite(_road_width_preview) and absf(_road_width_preview - float(draft.width_origin)) >= 0.025:
			_apply_path_width(_road_width_preview)
		else:
			_road_width_preview = NAN
			_canal_feedback = {}
			_refresh_cards()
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
			_canal_feedback = staged
			_message(staged.error)
		else:
			_commit_road_plan("Сдвинуть точку канала", staged.plan, staged.roads, staged.changes, staged.patch)
			_message("Канал, улицы и стыки обновлены. Ctrl + Z отменяет всю правку.")
	else:
		_build_road(draft.points, draft.road.id, {}, true, PackedFloat32Array(), draft.get("finish", {}))
	_refresh_road_grade()
	_plugin.update_overlays()


func _cancel_road_drag() -> void:
	_canal_preview_timer.stop()
	if _road_drag.has("width_origin"):
		_road_width_preview = NAN
		_canal_feedback = {}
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
	var dependencies: Dictionary = _road_drag.get("dependencies", _canal_feedback if canal != null else {})
	var error: String = dependencies.get("error", _road_drag.get("error", ""))
	var valid := error.is_empty() and not _road_passage.has("error")
	var color := SELECTED if valid else Color("f18b78")
	var preview := _road_point_preview(road)
	var profile := Site.Math.road_attachment_profile(preview, plan.regions)
	if canal != null and points.size() >= 2:
		var axis := Site.Math.path_curve(points)
		if valid and points == guide.get("points_m"):
			axis = Site.Math.road_curve(guide)
		elif dependencies.get("axis") != null:
			axis = dependencies.axis
		_draw_canal_line(overlay, camera, axis.get_baked_points(), canal, color)
		_draw_canal_streets(overlay, camera, canal, plan, dependencies.get("bank_outlines", {}))
		var width_handles := _canal_width_handles(guide, canal)
		if width_handles.size() == 2:
			_draw_grid_segment(overlay, camera, width_handles[0], width_handles[1], color, 2.0)
			for at in width_handles:
				if not camera.is_position_behind(at):
					var pixel := camera.unproject_position(at)
					overlay.draw_rect(Rect2(pixel - Vector2(6, 6), Vector2(12, 12)), Color("24312b"))
					overlay.draw_rect(Rect2(pixel - Vector2(4, 4), Vector2(8, 8)), color)
	else:
		_draw_road_line(overlay, camera, preview, color, preview.has("corner_radii_m") or not profile.is_empty(), profile)
	_draw_grade_warnings(overlay, camera)
	if not dependencies.has("passage"): _draw_road_passage(overlay, camera, _road_passage)
	_draw_road_dependencies(overlay, camera, dependencies)
	if canal != null:
		for shore: PackedVector2Array in dependencies.get("water", []):
			_draw_canal_line(overlay, camera, shore, canal, Color("9cdfff"))
	var handles := _road_edit_handles(preview, points, canal)
	var junctions: Array[Dictionary] = []
	if canal == null: junctions = _road_junctions(plan, road.id)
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


func _canal_width_handles(guide: Dictionary, canal: Path3D) -> PackedVector3Array:
	if canal == null or guide.is_empty() or _corner_index < 0 or _corner_index >= guide.points_m.size() \
			or (not _road_drag.is_empty() and not _road_drag.has("width_origin")):
		return PackedVector3Array()
	var points: PackedVector2Array = guide.points_m
	var gaps: PackedFloat32Array = guide.get("gap_profile_m", PackedFloat32Array())
	var width := (gaps[_corner_index] if _corner_index < gaps.size() and gaps[_corner_index] > 0.0 \
		else float(guide.gap_m)) * Canal.WATER_WIDTH_FRACTION
	if is_finite(_road_width_preview): width = _road_width_preview
	var axis := Site.Math.road_curve(guide)
	var point := points[_corner_index]
	var across := Site.Math.road_frame(axis, axis.get_closest_offset(point)).x * width * 0.5
	return PackedVector3Array([_road_handle_position(point - across, canal), _road_handle_position(point + across, canal)])


func _draw_canal_line(overlay: Control, camera: Camera3D, line: PackedVector2Array, canal: Path3D, color: Color) -> void:
	for index in range(1, line.size()):
		_water_level_segment(overlay, camera, _road_handle_position(line[index - 1], canal),
			_road_handle_position(line[index], canal), color)


func _draw_canal_streets(overlay: Control, camera: Camera3D, canal: Path3D, plan: Resource, outlines: Dictionary) -> void:
	var ids: PackedStringArray = canal.get_node("Берега").bank_road_ids
	for side in ids.size():
		var id := ids[side]
		var index: int = plan.index_of(id)
		if index < 0: continue
		var road: Dictionary = plan.regions[index]
		var curve := Site.Math.road_curve(road)
		var point := curve.sample_baked(curve.get_baked_length() * 0.5)
		var at := _site.global_surface(point) + Vector3.UP * 0.11
		var color := Color("80d8ff") if side == 0 else Color("ffc381")
		if at.is_finite() and not camera.is_position_behind(at):
			_draw_overlay_marker(overlay, camera.unproject_position(at), color, "Улица " + _canal_street_label(side))
		var outline: PackedVector2Array = outlines.get(id, PackedVector2Array())
		if outline.is_empty() and id == _canal_street_focus:
			outline = Site.Math.road_end_outline(road, curve, {})
		if not outline.is_empty():
			_draw_canal_line(overlay, camera, outline + PackedVector2Array([outline[0]]), canal, color)


func _draw_road_dependencies(overlay: Control, camera: Camera3D, preview: Dictionary, label_branches := true) -> void:
	if preview.has("blocker") or preview.has("outline"):
		_draw_construction_blocker(overlay, camera, preview)
		return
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


func _draw_construction_blocker(overlay: Control, camera: Camera3D, issue: Dictionary) -> void:
	var blocker := issue.get("blocker") as Node3D
	var outline: PackedVector2Array = issue.get("outline", PackedVector2Array())
	var color := Color("f18b78")
	var world := Vector3.INF
	if is_instance_valid(blocker):
		if outline.is_empty(): outline = blocker.get_meta(Watercourse.FOOTPRINT, PackedVector2Array())
		if outline.is_empty():
			if not issue.has("box"):
				var item := {"kind": "bridge", "node": blocker}
				_measure_selection_box(item)
				if item.has("box"): issue.box = item.box
			if issue.has("box"):
				var box: AABB = issue.box
				for index in 8:
					for bit in [1, 2, 4]:
						if (index & bit) == 0:
							_draw_grid_segment(overlay, camera, box.get_endpoint(index), box.get_endpoint(index | bit), color, 2.0)
				world = box.get_center()
		if not world.is_finite(): world = blocker.global_position
	if not outline.is_empty(): _outline(overlay, camera, outline, color)
	if issue.has("point") or not outline.is_empty():
		var at: Vector2 = issue.get("point", outline[0] if not outline.is_empty() else Vector2.ZERO)
		var surface := _site.global_surface(at) + Vector3.UP * 0.15
		if surface.is_finite():
			if world.is_finite() and outline.is_empty(): surface.y = maxf(surface.y, world.y)
			world = surface
	if world.is_finite() and not camera.is_position_behind(world):
		var label: String = issue.get("label", str(blocker.name) if is_instance_valid(blocker) else "Препятствие")
		_draw_overlay_marker(overlay, camera.unproject_position(world), color, label)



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


func _has_bridge_profile_draft() -> bool:
	var bridge := _bridge_rail_target
	if not is_instance_valid(bridge): return false
	var profile: Dictionary = bridge.get_meta(Site.Plot.BRIDGE_PROFILE_META, {})
	var style: String = bridge.get_meta(Site.Plot.BRIDGE_STYLE_META, "")
	var rail: String = bridge.get_meta(Site.Plot.BRIDGE_RAIL_META, "preset")
	return style != Site.BRIDGE_STYLES[int(_choices.get("bridge", 0))] or rail != BRIDGE_RAILS[_bridge_rail] \
		or not is_equal_approx(float(profile.get("rise", 0.0)), _bridge_rise) \
		or not is_equal_approx(float(profile.get("bend", 0.24)), _bridge_bend) \
		or int(profile.get("piers", 0)) != _bridge_pier_count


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
	var plan: Resource = _bridge_offer.get("approach", {}).get("plan", Site.Plan.read(_site.map))
	var regions: Array = plan.regions if plan != null else []
	_bridge_hover = Grade.bridge_anchor(regions, point, road_id)
	if _bridge_start.is_empty():
		if _bridge_is_pier:
			var gate := Levels.quay_gate(_site, point)
			if not gate.is_empty():
				_bridge_hover = {"point": gate.point, "deck_y": float(gate.level.height) + Levels.QUAY_LIFT,
					"link": {"level": gate.level.id, "quay_gate": gate.gate.id}}
				_message("Вход причала привяжется к проходу набережной.")
		return
	_bridge_preview = Grade.bridge_draft(_site, regions,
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
		status = "%s → %s · %.1f м · уклон %+.1f%%" % [
			_bridge_entry_label(entries[0]), "Конец причала" if _bridge_is_pier else _bridge_entry_label(entries[1]), length, grade]
		if _bridge_offer.is_empty(): status += " · Щёлкните для применения"
		else: status += " · Enter строит" if _bridge_offer.get("locked", false) else " · Щёлкните, чтобы закрепить въезд"
	_message(_bridge_preview.get("error", status))


func _bridge_end_prompt() -> String:
	if not _bridge_offer.is_empty(): return "Укажите сухой въезд на другом берегу · Esc возвращает к дороге."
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
	if not _bridge_offer.is_empty() and Site.Plan.read(_site.map) != _bridge_offer.source:
		_message("План застройки изменился. Вернитесь к дороге и примеряйте мост заново.")
		return
	var bridge := _site.make_connected_bridge(_bridge_preview, int(_choices.get("bridge", 0)), _bridge_bend,
		{"rail": BRIDGE_RAILS[_bridge_rail], "piers": _bridge_preview.get("piers", [])})
	bridge.set_meta(Grade.BRIDGE_LINKS, _bridge_preview.links)
	var previous := Grade.bridge_at_entries(_site, _bridge_preview.links)
	if previous != null: bridge.name = previous.name
	var pier := _bridge_is_pier
	var action := "Поставить причал" if pier else ("Поставить мост" if previous == null else "Обновить мост")
	var change := {"parent": _site.props, "added": bridge, "removed": previous}
	var approach: Dictionary = _bridge_offer.get("approach", {})
	if approach.is_empty():
		_commit_facade(action, [change])
	else:
		_bridge_offer.erase("approach")
		approach.changes.append(change)
		_commit_road_plan("Построить мост с подъездом", approach.plan, approach.roads, approach.changes)
	_reset_pointer()
	_edit_picked_bridge(bridge)
	_message(("Причал готов." if pier else "Мост готов.") + " Настройте пролёт или щёлкните по следующему въезду.")


func _confirmed_road_path() -> Dictionary:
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
	return {"points": points, "radii": radii, "lifts": lifts, "structure": structure}


func _selected_path_size() -> int:
	var plan := Site.Plan.read(_site.map)
	if plan == null: return 0
	var index: int = plan.index_of(_path_existing)
	return plan.regions[index].points_m.size() if index >= 0 else 0


func _open_road_edit(id: String) -> void:
	_selected = id
	_set_tool("road_points")


func _dirt_lane_cards() -> void:
	var profiles: Array = DirtLane.PROFILES.map(func(profile: Dictionary) -> String: return profile.name)
	var pick := _choice_card("Профиль", profiles, int(_choices.get("dirt_lane", 0)))
	pick.name = "DirtLaneProfile"
	pick.item_selected.connect(func(index: int):
		_choices.dirt_lane = index
		_plugin.update_overlays())
	var apply := _button("Уложить в Terrain3D · Enter", "WorkshopPrimaryButton", "CheckBox")
	apply.name = "ApplyDirtLane"
	apply.disabled = _path_points.size() < 2
	apply.pressed.connect(_commit_dirt_lane)
	_cards.add_child(apply)
	if _path_points.size() >= 2:
		_tool_dock.actions.text = "Оформление обочины"
		_tool_dock.add_action("Уложить и оформить слева", _commit_dirt_lane.bind(1))
		_tool_dock.add_action("Уложить и оформить справа", _commit_dirt_lane.bind(-1))


func _dirt_lane_click(point: Vector2) -> void:
	if not _site.crossing_floor(point).is_finite():
		_message("Поставьте точку на сухой земле.")
		return
	if _path_points.size() >= 32 or (not _path_points.is_empty() and _path_points[-1].distance_to(point) < 1.0):
		_message("Между точками нужен 1 м. На линии может быть до 32 точек.")
		return
	_path_points.append(point)
	_refresh_cards()


func _draw_dirt_lane(overlay: Control, camera: Camera3D) -> void:
	var points := _path_points.duplicate()
	if not points.is_empty() and _pointer.is_finite() and points[-1].distance_to(_pointer) >= 1.0:
		points.append(_pointer)
	_draw_ground_handles(overlay, camera, _path_points, SELECTED)
	if points.size() < 2: return
	var profile: Dictionary = DirtLane.PROFILES[int(_choices.get("dirt_lane", 0))]
	var curve := DirtLane.Surface.make_curve(points)
	for offset: float in [0.0, -float(profile.edge), float(profile.edge)]:
		var edge := DirtLane.offset_line(curve, offset, 0.5)
		for index in range(1, edge.size()):
			_segment(overlay, camera, edge[index - 1], edge[index], SELECTED if offset == 0.0 else OUTLINE)


func _commit_dirt_lane(side := 0) -> void:
	if _path_points.size() < 2 or _site == null: return
	var profile := int(_choices.get("dirt_lane", 0))
	var world := PackedVector2Array()
	for point in _path_points: world.append(point + _site.origin)
	var dry := func(point: Vector2) -> bool: return _site.crossing_floor(point - _site.origin).is_finite()
	var patch := DirtLane.stage(_site.terrain, world, profile, dry)
	if patch.has("error"):
		_message(patch.error)
		return
	var shape: Dictionary = DirtLane.PROFILES[profile]
	var line := DirtLane.Surface.make_path(_site.terrain, world, _site.props, shape.edge, shape.offset)
	var history := _plugin.get_undo_redo()
	history.create_action("Проложить грунтовую дорогу", UndoRedo.MERGE_DISABLE, _scene)
	history.add_do_method(self, "_apply_dirt_lane", _site.terrain, patch, true)
	history.add_undo_method(self, "_apply_dirt_lane", _site.terrain, patch, false)
	history.add_do_method(self, "_swap_facade_node", _scene, _site.props, null, line)
	history.add_undo_method(self, "_swap_facade_node", _scene, _site.props, line, null)
	history.add_do_reference(line)
	history.commit_action()
	var points := _path_points.duplicate()
	_reset_pointer()
	if side != 0:
		_open_dirt_lane_side(points, profile, side)
	else:
		_refresh_cards()
		_message("Линия дороги в Map/Props. Ctrl + S сохраняет. Точки правятся инструментом Path3D.")
		_plugin.update_overlays()


func _apply_dirt_lane(terrain: Terrain3D, patch: Dictionary, forward: bool) -> void:
	DirtLane.apply(terrain, patch, forward)
	if _active: _plugin.update_overlays()


func _open_dirt_lane_side(points: PackedVector2Array, profile: int, side: int) -> void:
	var offset: float = DirtLane.PROFILES[profile].edge + 0.8
	var curve := DirtLane.Surface.make_curve(points)
	var edge := DirtLane.offset_line(curve, offset * side, maxf(2.0, curve.get_baked_length() / 30.0))
	_open_roadside_tool(ROW_FREE_LINE)
	_row_settings = {"id": "", "host": "", "edge": -1, "side": 1, "kind": "asset", "path_m": edge,
		"offset": 0.0, "start": 0.0, "end": 1.0, "spacing": 5.0, "asset_id": _choices.get("roadside_asset_id", ""),
		"variant": 0, "skipped": PackedInt32Array(), "gaps": []}
	_refresh_cards()
	_preview_roadside()
	_plugin.update_overlays()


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
			if _tool == "curve" and not _separate_segment and not _road_span_toggle.button_pressed \
					and not gate.has("point") and (endpoint.is_empty() or endpoint.get("occupied", false)):
				var picked: Dictionary = _road_at(plan, point) if endpoint.is_empty() else endpoint.road
				if not picked.is_empty():
					_open_road_edit(picked.id)
					return
			if endpoint.get("occupied", false):
				_message("Этот конец уже соединён. Выберите свободный конец.")
				return
			if endpoint.is_empty():
				if _tool == "curve" and _separate_segment:
					_message("Щёлкните по свободному концу существующей улицы.")
					return
				_path_points.append(point)
				_path_radii.append(-1.0)
			elif _tool == "road" or _separate_segment or _road_span_toggle.button_pressed or endpoint.road.points_m.size() >= 32 \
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
	if not span and _tool in ["road", "curve", "branch"] and _site.crossing_sample(point).get("submerged", false):
		_refresh_road_grade()
		if _road_bridge_end().is_finite():
			_message("Впереди вода. «Примерить мост» продолжит от последней сухой точки.")
			return
	var finish := _road_placement_finish(_pointer, point, span) if gate.is_empty() or span else {}
	if finish.has("error"):
		_message(finish.error)
		return
	if not finish.is_empty(): point = finish.point
	if _path_points[-1].distance_to(point) < 1.0:
		_message("Между соседними точками нужен хотя бы 1 м.")
		return
	if not finish.is_empty():
		var points := _road_connection_points(point)
		var join := _path_join
		if not _path_existing.is_empty():
			# A connection is stored after both hosts so rebuilding either road also rebuilds the link.
			join = {"host": _path_existing, "end": int(not _path_reversed)}
		var radii := _draft_road_radii(true)
		var structure := _road_span_structure() if span else {}
		_build_road(points, "", join, false, radii.slice(radii.size() - points.size()),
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


func _road_connection_points(finish: Vector2) -> PackedVector2Array:
	var points := _path_points.slice(maxi(0, _selected_path_size() - 1)) if not _path_existing.is_empty() else _path_points.duplicate()
	points.append(finish)
	return points


func _span_end_anchor(plan: Resource, point: Vector2) -> Dictionary:
	var target := _site.road_endpoint(plan.regions, point)
	if target.is_empty() or target.get("occupied", false) or target.road.id == _path_join.get("host", ""): return {}
	return {"host": target.road.id, "fraction": float(target.end), "point": target.points[-1]}


func _road_placement_finish(pointer: Vector2, snapped: Vector2, span: bool) -> Dictionary:
	var at := pointer if pointer.is_finite() else snapped
	if not at.is_finite(): return {}
	var exclude := [_path_join.get("host", ""), _path_existing]
	var plan := Site.Plan.read(_site.map)
	if plan == null: return {}
	var finish := {}
	if _tool == "branch" or span:
		var side := _road_finish_anchor(at, exclude)
		finish = _span_end_anchor(plan, snapped) if span and side.is_empty() else side
	else:
		var ground_curve := _tool == "curve" and not _road_lift_toggle.button_pressed \
				and _path_lifts.count(0.0) == _path_lifts.size()
		if _tool != "road" and not ground_curve: return {}
		var endpoint := _site.road_endpoint(plan.regions, at)
		if not endpoint.is_empty():
			var road: Dictionary = endpoint.road
			if road.id not in exclude and not road.has("road_lift_m") and not road.get("road_structure", {}).get("span", false):
				finish = {"host": road.id, "fraction": float(endpoint.end), "point": endpoint.points[-1], "occupied": endpoint.occupied}
		if finish.is_empty(): finish = _road_finish_anchor(at, exclude, true)
	if finish.is_empty(): return {}
	finish.label = "Стык концов" if finish.fraction in [0.0, 1.0] else "Т-образный стык"
	var points := _road_connection_points(finish.point)
	var error := ""
	if finish.get("occupied", false):
		error = "Конец принимающей улицы уже занят."
	elif points[-2].distance_to(points[-1]) < 1.0:
		error = "Между соседними точками нужен хотя бы 1 м."
	elif points.size() > 32:
		error = "На линии 32 точки. Уберите последнюю точку."
	else:
		error = _road_finish_error(plan, finish, points)
		var start: Dictionary = _path_join if _path_existing.is_empty() else {"host": _path_existing, "end": int(not _path_reversed)}
		if error.is_empty() and start.has("end"):
			var host := _road_link_host(plan, start)
			if not host.is_empty():
				var width := 6.0 if int(_choices.get(_tool, 0)) >= Site.ROAD_SURFACES.size() else 3.0
				error = Site.Math.road_end_error(Site.Math.road_end_profile(host, start.end), points, width)
	if not error.is_empty(): finish.error = error
	return finish


func _road_finish_anchor(point: Vector2, exclude: Array, ground_only := false) -> Dictionary:
	if not point.is_finite(): return {}
	var plan := Site.Plan.read(_site.map)
	var target := _road_at(plan, point, exclude, ground_only)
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
			_message("Деталь выбрана. Её настройки доступны в настройках.")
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
	_message("Выбери вид и положение проёма, затем нажми «Применить проход»." if not _room_passage_wall.is_empty() else INSTRUCTIONS.room_passage)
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
	var variant := Rooms.PASSAGE_ARCH_VARIANT if _room_passage_draft.top_shape == Rooms.Plot.TOP_ARCH else int(_room_passage_draft.door)
	var kind := _choice_card("Вид прохода", Rooms.PASSAGE_VARIANTS, variant)
	kind.name = "RoomPassageKind"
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
	swing.get_parent().visible = int(_room_passage_draft.door) > 0
	var update_passage := func(_value: int):
		var arch := kind.selected == Rooms.PASSAGE_ARCH_VARIANT
		_room_passage_draft.door = 0 if arch else kind.selected
		_room_passage_draft.top_shape = Rooms.Plot.TOP_ARCH if arch else 0
		_room_passage_draft.swing = swing.selected
		var has_door := int(_room_passage_draft.door) > 0
		swing.get_parent().visible = has_door
		var error := _room_passage_error(Rooms.read(_room_props), _room_passage_wall, _room_passage_draft)
		var hint := "Дуга на полу показывает, куда откроется дверь." if has_door else "Контур проёма показан на стене."
		_message(hint if error.is_empty() else error)
		_plugin.update_overlays()
	kind.item_selected.connect(update_passage)
	swing.item_selected.connect(update_passage)
	for control in [center, width]:
		control.value_changed.connect(func(_value: float):
			_room_passage_draft.center = center.value
			_room_passage_draft.width = width.value
			var error := _room_passage_error(Rooms.read(_room_props), _room_passage_wall, _room_passage_draft)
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


func _room_passage_error(rooms: Array, wall: Dictionary, options: Dictionary) -> String:
	var error := Rooms.passage_error(rooms, wall, options)
	if not error.is_empty(): return error
	var layout := Site.shared_room_layout(_room_props.get_meta(Site.STYLES, {}))
	return Rooms.wall_access_error(wall, options, layout.get(Site.TOWER_SPIRAL, {}),
		Site.compound_room_landings(_room_props).get(wall.level, []))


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
	var color := SELECTED if _room_passage_error(rooms, wall, options).is_empty() else Color("f18b78")
	var wall_at := func(point: Vector2) -> Vector3: return _room_wall_world(a + heading * point.x, point.y)
	_draw_build_grid(overlay, camera, Rect2(0, 0, length, _room_ceiling_y()), BUILD_GRID_FINE, wall_at)
	_draw_room_passage_outline(overlay, camera, options, wall_at, color)
	_draw_wall_handle(overlay, camera, _room_wall_world(a, _room_ceiling_y() + 0.10), OUTLINE)
	var sweep := Rooms.door_sweep(wall, options)
	for i in sweep.size():
		_draw_grid_segment(overlay, camera, _room_wall_world(sweep[i], 0.04),
			_room_wall_world(sweep[(i + 1) % sweep.size()], 0.04), color, 2.0)


func _draw_room_passage_outline(overlay: Control, camera: Camera3D, options: Dictionary, wall_at: Callable, color: Color) -> void:
	var outline := _opening_preview_outline(options, Facade.opening_bounds(options))
	for i in outline.size():
		var a: Vector3 = wall_at.call(outline[i])
		var b: Vector3 = wall_at.call(outline[(i + 1) % outline.size()])
		_draw_grid_segment(overlay, camera, a, b, color, 2.6)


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
		handles.append(_room_wall_world((wall.a + wall.b) * 0.5, _room_move_height()))
	var index := _point_handle_at(camera, handles, pixel)
	return candidates[index] if index >= 0 else {}


func _room_wall_world(point: Vector2, height: float) -> Vector3:
	return _room_props.to_global(Vector3(point.x, height + _room_floor_y(), point.y))


func _room_move_height() -> float:
	return 0.045 if _room_props.has_meta(Rooms.SHELL_META) else _room_ceiling_y() + 0.13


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
			var start := _room_wall_plane(camera, event.position, _room_move_height())
			if not start.is_finite(): return passthrough
			_room_wall_drag = {"wall": wall, "start": start, "offset": 0.0, "preview": {}}
			_plugin.update_overlays()
			return stop
		if _room_wall_drag.is_empty(): return passthrough
		_preview_room_wall(camera, event.position)
		var draft: Dictionary = _room_wall_drag.preview
		_room_wall_drag.clear()
		if draft.has("rooms") and _commit_rooms("Сдвинуть общую границу", draft.rooms):
			_message("Граница сдвинута. Ctrl + Z отменяет правку обеих областей.")
		elif draft.has("error"):
			_message(draft.error)
		_plugin.update_overlays()
		return stop
	if event is InputEventMouseMotion and not _room_wall_drag.is_empty():
		_preview_room_wall(camera, event.position)
		return stop
	return passthrough


func _preview_room_wall(camera: Camera3D, pixel: Vector2) -> void:
	var point := _room_wall_plane(camera, pixel, _room_move_height())
	var wall: Dictionary = _room_wall_drag.wall
	var a: Vector2 = wall.a
	var normal := a.direction_to(wall.b).orthogonal()
	var offset := snappedf(normal.dot(point - _room_wall_drag.start), BUILD_GRID_FINE) if point.is_finite() else 0.0
	if is_equal_approx(offset, float(_room_wall_drag.offset)): return
	var fixed: Array[Vector2] = []
	if _room_level == 0: fixed = _room_entries()
	var keep_perimeter := _room_props.has_meta(Rooms.SHELL_META)
	var preview := Rooms.shift_shared_wall(Rooms.read(_room_props), wall, offset, fixed, keep_perimeter) if offset != 0.0 else {}
	if preview.has("rooms"):
		var issue := _room_access_error(preview.rooms)
		if not issue.is_empty():
			preview.erase("rooms")
			preview.error = issue
	_room_wall_drag.offset = offset
	_room_wall_drag.preview = preview
	_message(preview.get("error", "Сдвиг %.2f м · Отпусти, чтобы применить." % offset))
	_plugin.update_overlays()


func _draw_room_walls(overlay: Control, camera: Camera3D, rooms: Array) -> void:
	var height := _room_move_height()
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
	if not draft.has("rooms") or _room_is_floor_plan(): return
	var moved: Dictionary = draft.wall
	var options := Rooms.passage_options(draft.rooms, moved)
	var direction: Vector2 = moved.a.direction_to(moved.b)
	var wall_at := func(point: Vector2) -> Vector3: return _room_wall_world(moved.a + direction * point.x, point.y)
	_draw_room_passage_outline(overlay, camera, options, wall_at, color)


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
	if _room_stair_turning and not _room_stair_turn.is_finite(): return _room_level
	return _room_level + (-1 if _room_stair_down else 1)


func _room_saved_stair() -> Dictionary:
	var level := _room_stair_level()
	if level >= 0:
		for stair: Dictionary in Rooms.stairs_at(Rooms.read_stair(_room_props), level):
			if stair.id == _room_stair_id: return stair
		return {}
	return Rooms.basement_stair(Rooms.read_basement(_room_props), level)


func _room_stair_commit(action: String, rooms: Array, stair: Dictionary) -> bool:
	var level := _room_stair_level()
	if level >= 0:
		var plan := Rooms.stair_plan(Rooms.read_stair(_room_props))
		var flights: Array = plan.flights.get(level, [])
		var index := flights.find_custom(func(flight: Dictionary): return flight.id == _room_stair_id)
		if stair.is_empty():
			if index < 0: return false
			flights.remove_at(index)
		elif index >= 0:
			flights[index] = stair.merged({"id": _room_stair_id}, true)
		else:
			flights.append(stair.merged({"id": plan.next_id}, true))
			plan.next_id += 1
		if flights.is_empty(): plan.flights.erase(level)
		else: plan.flights[level] = flights
		return _commit_rooms(action, rooms, plan)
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


func _sync_construction_view() -> void:
	if _upper_floor_cover_mode: return
	if _room_props != null and (_site == null or _house_section):
		_sync_room_slice()
		return
	_clear_room_slice()
	if not _house_section or _mode == 0 or _site == null: return
	var house := _site.find_piece(Site.HOUSE, _selected)
	if house == null: return
	var cover := house.get_node_or_null("ВнутриДома") as EmberCutawayVolume
	if cover != null:
		for path in cover.connected_cover_paths:
			var part := cover.get_node_or_null(path) as VisualInstance3D
			if part != null: _hide_room_mesh(part)
	for part in house.get_children():
		if part.name == &"PlotRoof" or int(part.get_meta(Site.Plot.LEVEL_META, 0)) > _house_level:
			for mesh: VisualInstance3D in part.find_children("*", "VisualInstance3D", true, false):
				_hide_room_mesh(mesh)
	var branch := house.get_node_or_null(NodePath(Rooms.NAME)) as Node3D
	if branch != null and house.get_meta(Rooms.SHELL_FLOORS_META, 1) >= 3:
		var storeys: PackedFloat32Array = house.get_meta(Rooms.SHELL_STOREYS_META)
		var floor_y := Rooms.level_height(_house_level, Rooms.STOREY_HEIGHT, storeys)
		for part in Rooms.BasementView.upper_parts(branch, floor_y):
			if _house_level == 0 and part.has_meta(Rooms.BasementView.GALLERY_DECK_META): continue
			for mesh: VisualInstance3D in part.find_children("*", "VisualInstance3D", true, false):
				_hide_room_mesh(mesh)
		for ceiling: VisualInstance3D in branch.find_children("Потолок*", "VisualInstance3D", true, false):
			_hide_room_mesh(ceiling)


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
		for upper_level in range(maxi(1, level + 1), int(_room_props.get_meta(Rooms.SHELL_FLOORS_META, 1))):
			var terrace := _room_props.get_node_or_null("PlotFloor%d" % (upper_level + 1))
			if terrace == null: continue
			for mesh: VisualInstance3D in terrace.find_children("*", "VisualInstance3D", true, false):
				_hide_room_mesh(mesh)
		if branch != null:
			for ceiling: VisualInstance3D in branch.find_children("Потолок*", "VisualInstance3D", true, false):
				if level == 0 and ceiling.get_parent().has_meta(Rooms.BasementView.HALL_ROOM_META): continue
				_hide_room_mesh(ceiling)
	if level >= 0 and (not _room_props.has_meta(Rooms.SHELL_META) or _room_props.get_meta(Rooms.SHELL_FLOORS_META, 1) < 2): return
	var parts: Array[Node3D] = []
	if branch != null:
		parts = Rooms.BasementView.upper_parts(branch, _room_level_y(level))
	else:
		var exit := _room_props.get_node_or_null("Exit") as Node3D
		if exit != null: parts.append(exit)
	for part in parts:
		if level == 0 and part.has_meta(Rooms.BasementView.GALLERY_DECK_META): continue
		for mesh: VisualInstance3D in part.find_children("*", "VisualInstance3D", true, false):
			_hide_room_mesh(mesh)


func _hide_room_mesh(mesh: VisualInstance3D) -> void:
	if mesh in _room_hidden_meshes: return
	# Viewport visibility leaves the saved meshes and collision untouched.
	RenderingServer.instance_set_visible(mesh.get_instance(), false)
	_room_hidden_meshes.append(mesh)


func _select_room_level(level: int) -> void:
	_room_level = level
	if _site != null and _room_props == _site.find_piece(Site.HOUSE, _selected): _house_level = level
	_room_stair_down = level > 0
	_reset_pointer()
	_room_stair_width = _room_saved_stair().get("width", 1.5)
	_sync_construction_view()
	_refresh_cards()
	_message("Для правки проёма вернитесь на второй этаж." if _tool == "room_opening" and level != 1 else INSTRUCTIONS[_tool])
	_plugin.update_overlays()


func _install_room_context() -> void:
	_room_context = VBoxContainer.new()
	_room_context.name = "InteriorContext"
	_left_column.add_child(_room_context)
	_room_context_name = Label.new()
	_room_context_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_room_context.add_child(_room_context_name)
	_room_body_row = HBoxContainer.new()
	_room_context.add_child(_room_body_row)
	var body_label := Label.new()
	body_label.text = "Корпус"
	_room_body_row.add_child(body_label)
	_room_body_picker = OptionButton.new()
	_room_body_picker.name = "RoomBody"
	_room_body_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_body_picker.fit_to_longest_item = false
	_room_body_picker.clip_text = true
	_room_body_picker.item_selected.connect(func(index: int): _select_room_body(_room_body_picker.get_item_id(index)))
	_room_body_row.add_child(_room_body_picker)
	var row := HBoxContainer.new()
	_room_context.add_child(row)
	var label := Label.new()
	label.text = "Этаж"
	row.add_child(label)
	_room_floor = OptionButton.new()
	_room_floor.name = "RoomLevel"
	_room_floor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_floor.fit_to_longest_item = false
	_room_floor.clip_text = true
	_room_floor.item_selected.connect(func(index: int):
		var level := _room_floor_levels[index]
		if _site != null and _mode == 1:
			_house_level = level
			if _tool == "house_compound": _clear_compound_draft()
			if _tool == "house_floor" and level > 0: _set_tool("house_levels")
			elif _tool == "house_levels" and level == 0: _set_tool("house_floor")
			elif _tool in ["contour", "house_levels"]: _set_contour_storey(level)
			else:
				_sync_construction_view()
				_refresh_cards()
				_plugin.update_overlays()
		elif level != _room_level: _select_room_level(level))
	row.add_child(_room_floor)
	_house_view = _button("В разрезе", "WorkshopSegmentButton")
	_house_view.name = "HouseSectionView"
	_house_view.toggle_mode = true
	_house_view.tooltip_text = "Убрать крыши и верхние части из вида редактора"
	_house_view.toggled.connect(func(value: bool):
		_house_section = value
		_sync_construction_view()
		_plugin.update_overlays())
	_room_context.add_child(_house_view)
	_room_context.hide()


func _refresh_room_context(lowest: int) -> void:
	var house := _site.find_piece(Site.HOUSE, _selected) if _site != null and _mode != 0 else null
	_room_context.visible = is_instance_valid(_room_props) or is_instance_valid(house)
	if not _room_context.visible: return
	_house_view.visible = house != null
	_house_view.set_pressed_no_signal(_house_section)
	var compound := Site.compound_plan(house) if house != null and _mode == 2 else {}
	_room_body_row.visible = not compound.is_empty() and not compound.volumes.is_empty()
	if _room_body_row.visible:
		var ids: Array = [0] + compound.volumes.keys()
		var labels := _compound_body_labels(compound)
		_room_body_picker.clear()
		_room_body_picker.select(-1)
		for i in ids.size():
			_room_body_picker.add_item(labels[i], ids[i])
			if Site.compound_body(house, ids[i]) == _room_props: _room_body_picker.select(i)
	if _room_props == null:
		var styles: Dictionary = house.get_meta(Site.STYLES, {})
		var house_levels: Array[int] = [0]
		if _tool == "house_levels" or (styles.has(Site.CONTOUR) and Site.has_upper_floor(styles)) or _house_level == 1:
			house_levels.append(1)
		if styles.get(Site.CONTOUR, {}).has(Site.THIRD_STOREY): house_levels.append(2)
		if _house_level == 2 and 2 not in house_levels:
			_house_level = house_levels[-1]
			if _contour_storey == 2: _contour_storey = _house_level
		_room_context_name.text = str(house.name)
		_show_level_options(house_levels, _house_level)
		return
	var embedded := _room_props.has_meta(Rooms.SHELL_META)
	_room_context_name.text = str(house.name if house != null else (_room_props.name if embedded else _scene.name))
	_room_context_name.tooltip_text = _room_context_name.text
	var levels: Array[int] = [0]
	for level in range(1, int(_room_props.get_meta(Rooms.SHELL_FLOORS_META, 1)) if embedded else 2):
		levels.append(level)
	if not embedded or lowest < 0:
		var bottom := mini(Rooms.BASEMENT, mini(lowest, _room_level))
		for level in range(Rooms.BASEMENT, bottom - 1, -1): levels.append(level)
	_show_level_options(levels, _room_level)


func _show_level_options(levels: Array[int], active: int) -> void:
	if levels != _room_floor_levels:
		_room_floor_levels = levels
		_room_floor.clear()
		for level in levels: _room_floor.add_item(Rooms.level_label(level).trim_suffix(" этаж"))
	_room_floor.select(levels.find(active))
	_room_floor.tooltip_text = Rooms.level_label(active)


func _room_tool_controls(lowest: int) -> void:
	var embedded := _room_props.has_meta(Rooms.SHELL_META)
	if _tool == "room_opening":
		_floor_opening_cards()
		return
	if embedded and _tool in ["room", "room_contour", "room_stair"]: _house_mesh_card(_room_props)
	if _tool in ["room", "room_contour"]:
		var add := _button("Строить этаж ниже", "WorkshopCardButton", "MoveDown")
		add.name = "AddLowerRoomLevel"
		add.disabled = embedded or _room_level < mini(Rooms.BASEMENT, lowest)
		add.pressed.connect(func():
			var rooms := Rooms.read(_room_props)
			_select_room_level(Rooms.lowest_level(rooms) - 1)
			_message("Разметь первую комнату на этом этаже, затем соедини его лестницей."))
		_cards.add_child(add)
		if _room_level < 0: _room_depth_cards()
	if _tool != "room_stair": return
	var directions := _choice_card("Направление", ["Вверх", "Вниз"], int(_room_stair_down))
	directions.name = "RoomStairDirection"
	directions.set_item_disabled(0, _room_level >= int(_room_props.get_meta(Rooms.SHELL_FLOORS_META, 2)) - 1)
	directions.item_selected.connect(func(index: int):
		_room_stair_down = index == 1
		_room_stair_start = Vector2.INF
		_room_stair_turn = Vector2.INF
		_room_stair_turning = false
		_room_stair_id = -1
		_room_stair_width = _room_saved_stair().get("width", 1.5)
		_sync_construction_view()
		_refresh_cards()
		_message(INSTRUCTIONS.room_stair)
		_plugin.update_overlays())
	if _room_stair_level() >= 0:
		var flights := Rooms.stairs_at(Rooms.read_stair(_room_props), _room_stair_level())
		var ids: Array[int] = [-1]
		var labels := ["Новая лестница"]
		for stair: Dictionary in flights:
			ids.append(stair.id)
			labels.append("Лестница %d" % stair.id)
		if _room_stair_id not in ids: _room_stair_id = -1
		var choice := _choice_card("Лестница", labels, ids.find(_room_stair_id))
		choice.name = "RoomStairFlight"
		choice.item_selected.connect(func(index: int):
			_room_stair_id = ids[index]
			_room_stair_start = Vector2.INF
			_room_stair_turn = Vector2.INF
			_room_guard_edge = -1
			var current := _room_saved_stair()
			_room_stair_width = current.get("width", 1.5)
			_room_stair_turning = current.has("turn")
			_sync_construction_view()
			_refresh_cards()
			_message(INSTRUCTIONS.room_stair if _room_stair_id < 0 else "Поставьте новые точки выбранной лестницы или измените её параметры.")
			_plugin.update_overlays())
		var shape := _choice_card("Форма", ["Прямая", "С поворотом"], int(_room_stair_turning))
		shape.name = "RoomStairShape"
		shape.item_selected.connect(func(index: int):
			_room_stair_turning = index == 1
			_room_stair_start = Vector2.INF
			_room_stair_turn = Vector2.INF
			_sync_construction_view()
			_message("Поставьте вход, центр площадки и выход." if _room_stair_turning else INSTRUCTIONS.room_stair)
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
		_save_room_stair(saved.a, saved.b, saved.get("turn", Vector2.INF)))
	_cards.add_child(resize)
	_room_stair_guard_cards(saved)
	var remove := _button("Убрать лестницу", "WorkshopCardButton", "Remove")
	remove.name = "RemoveRoomStair"
	remove.pressed.connect(func():
		if _room_stair_commit("Убрать лестницу и закрыть проём", Rooms.read(_room_props), {}):
			_room_stair_start = Vector2.INF
			_room_stair_turn = Vector2.INF
			_message("Лестница убрана, её проём закрыт."))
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


func _save_room_stair(a: Vector2, b: Vector2, turn := Vector2.INF) -> void:
	var rooms := Rooms.read(_room_props)
	var width := _room_stair_width
	var next := _room_saved_stair().merged({"a": a, "b": b, "width": width}, true)
	if turn.is_finite():
		next.turn = turn
		next.erase("covered_run_m")
	else:
		next.erase("turn")
	if _room_stair_commit("Соединить этажи лестницей", rooms, next):
		_room_stair_start = Vector2.INF
		_room_stair_turn = Vector2.INF
		_sync_construction_view()
		_message("Лестница соединяет этажи. Проём и ограждение построены.")
	else:
		_room_stair_rejected_end = a if _room_stair_down else b
	_plugin.update_overlays()


func _room_stair_entry_error(profile: Dictionary) -> String:
	if not profile.has("bottom"): return ""
	if profile.level not in [Rooms.BASEMENT, 0]: return ""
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
	if _room_stair_turn.is_finite():
		if absf(_room_stair_turn.x - _room_stair_start.x) > 0.001: at.x = _room_stair_turn.x
		else: at.y = _room_stair_turn.y
		return at
	var delta := at - _room_stair_start
	if absf(delta.x) >= absf(delta.y): at.y = _room_stair_start.y
	else: at.x = _room_stair_start.x
	return at


func _draw_room_stair(overlay: Control, camera: Camera3D, rooms: Array) -> void:
	var lower := _room_stair_level()
	var base := _room_level_y(lower) - _room_floor_y()
	var rise := _room_level_y(lower + 1) - _room_floor_y()
	for stair: Dictionary in Rooms.stairs_at(Rooms.read_stair(_room_props), lower):
		var first := _room_wall_world(stair.a, base + 0.04)
		var last := _room_wall_world(stair.b, rise + 0.04)
		var color := SELECTED if stair.id == _room_stair_id else OUTLINE
		if stair.has("turn"):
			var leg := Vector2(stair.a).distance_to(stair.turn) - float(stair.width) * 0.5
			var total := leg + Vector2(stair.b).distance_to(stair.turn) - float(stair.width) * 0.5
			var middle := _room_wall_world(stair.turn, lerpf(base, rise, leg / total) + 0.04)
			_draw_grid_segment(overlay, camera, first, middle, color, 1.8)
			_draw_grid_segment(overlay, camera, middle, last, color, 1.8)
		else:
			_draw_grid_segment(overlay, camera, first, last, color, 1.8)
		var endpoint := first if _room_level == lower else last
		if not camera.is_position_behind(endpoint):
			overlay.draw_string(ThemeDB.fallback_font, camera.unproject_position(endpoint) + Vector2(10, -6),
				"Лестница %d" % stair.id, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)
	var saved := _room_saved_stair()
	var a: Vector2 = saved.get("a", Vector2.INF)
	var b: Vector2 = saved.get("b", Vector2.INF)
	var turn: Vector2 = saved.get("turn", Vector2.INF)
	var width := _room_stair_width
	if _room_stair_start.is_finite():
		var target := _room_stair_end(_room_pointer) if _room_pointer.is_finite() else _room_stair_start
		if _room_stair_turning and not _room_stair_turn.is_finite():
			var first := _room_wall_world(_room_stair_start, 0.035)
			var pending := _room_wall_world(target, 0.035)
			_draw_grid_segment(overlay, camera, first, pending, SELECTED, 2.5)
			_draw_wall_handle(overlay, camera, first, OUTLINE)
			_draw_wall_handle(overlay, camera, pending, SELECTED)
			return
		a = target if _room_stair_down else _room_stair_start
		b = _room_stair_start if _room_stair_down else target
		turn = _room_stair_turn
		if a.is_equal_approx(b):
			_draw_wall_handle(overlay, camera, _room_wall_world(_room_stair_start, 0.035), OUTLINE)
			return
	if not a.is_finite(): return
	var upper_y := _room_level_y(lower + 1)
	var floor := _room_wall_world(a, base + 0.035)
	_draw_wall_handle(overlay, camera, floor, OUTLINE)
	if not b.is_finite() or a.is_equal_approx(b): return
	var profile := Rooms.stair_profile(rooms, a, b, width, lower, _room_basement_depth, _room_storeys(), turn)
	var issue: String = profile.get("error", "") if profile.has("error") else _room_stair_entry_error(profile)
	if issue.is_empty() and _room_stair_start.is_finite():
		var profiles := Rooms.stair_profiles(rooms, Rooms.read_stair(_room_props), Rooms.read_basement(_room_props), _room_storeys())
		var same: Array = profiles.get(lower, []) if lower >= 0 else []
		issue = Rooms.stair_conflict(profile, same, profiles.get(lower - 1, []), profiles.get(lower + 1, []), _room_stair_id)
		if issue.is_empty(): issue = Rooms.floor_opening_error(_saved_floor_opening(), rooms, {lower: [profile]})
		if issue.is_empty():
			for landing in Rooms.shared_stair_landings(profile, profiles, _room_stair_id):
				_draw_shared_stair_landing(overlay, camera, landing)
	var color := Color("f18b78") if not issue.is_empty() else SELECTED
	var upper := _room_wall_world(b, upper_y - _room_floor_y() + 0.035)
	if turn.is_finite():
		var middle_y := base + float(profile.get("landing_y", (rise - base) * 0.5)) + 0.035
		var middle := _room_wall_world(turn, middle_y)
		_draw_grid_segment(overlay, camera, floor, middle, color, 3.0)
		_draw_grid_segment(overlay, camera, middle, upper, color, 3.0)
		_draw_wall_handle(overlay, camera, middle, color)
		_draw_wall_handle(overlay, camera, upper, color)
		if profile.has("footprint"):
			for guard in Rooms.turn_stair_guards(profile):
				var ink := color if guard.edge == _room_guard_edge else OUTLINE
				_draw_grid_segment(overlay, camera, _room_wall_world(guard.a, rise + 0.04),
					_room_wall_world(guard.b, rise + 0.04), ink, 1.6)
		return
	var stripe := Rooms.stair_strip(a, b, a.direction_to(b).orthogonal() * (width * 0.5 + 0.1))
	for i in stripe.size():
		_draw_grid_segment(overlay, camera, _room_wall_world(stripe[i], base + 0.035),
			_room_wall_world(stripe[(i + 1) % stripe.size()], base + 0.035), color, 1.6)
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


func _draw_shared_stair_landing(overlay: Control, camera: Camera3D, landing: Dictionary) -> void:
	var height := _room_level_y(landing.level) - _room_floor_y() + 0.055
	var projected := PackedVector2Array()
	var center := Vector2.ZERO
	for point: Vector2 in landing.area:
		var position := _room_wall_world(point, height)
		if camera.is_position_behind(position): return
		var pixel := camera.unproject_position(position)
		projected.append(pixel)
		center += pixel
	overlay.draw_colored_polygon(projected, Color(OUTLINE, 0.36))
	projected.append(projected[0])
	overlay.draw_polyline(projected, OUTLINE, 2.0, true)
	overlay.draw_string(ThemeDB.fallback_font, center / float(landing.area.size()) + Vector2(8, -8),
		"Общая площадка", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, OUTLINE)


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
	if _tool == "room_stair" and event is InputEventMouseMotion and _room_pointer.is_finite() \
			and _room_stair_start.is_finite() and _room_stair_rejected_end.is_finite() \
			and _room_stair_end(_room_pointer) != _room_stair_rejected_end:
		_room_stair_rejected_end = Vector2.INF
		_message("Щёлкни на уровне «%s» у конца лестницы · Esc отменяет." % Rooms.level_label(_room_stair_pick_level()))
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
	var access_check := Callable()
	if _room_has_protected_access(): access_check = _room_access_error
	var preview := Rooms.split_room(rooms, index, _room_first, point, fixed, access_check)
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
		var corner_snap := 0.125 if outline.size() > Rooms.Layout.CONTOUR_LIMIT else 0.10
		if best.distance_to(a) < corner_snap: best = a
		elif best.distance_to(b) < corner_snap: best = b
		distance = hit.distance_to(raw)
	return best


func _draw_room_split(overlay: Control, camera: Camera3D) -> void:
	var draft: Array = _room_split_preview.get("rooms", [])
	if not draft.is_empty() and _room_index >= 0:
		for index in [_room_index, draft.size() - 1]:
			var pixels := PackedVector2Array()
			for corner in Rooms.outline(draft[index]):
				var at := _room_wall_world(corner, 0.04)
				if camera.is_position_behind(at): break
				pixels.append(camera.unproject_position(at))
			if pixels.size() == Rooms.outline(draft[index]).size():
				overlay.draw_colored_polygon(pixels, Color(SELECTED if index == _room_index else OUTLINE, 0.16))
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
	if _tool == "room_opening":
		_click_floor_opening(point)
		return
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
			_message("Поставьте конец разреза на другой стороне этой области.")
		elif draft.has("rooms"):
			var floor_only := _room_is_floor_plan()
			if _commit_rooms("Разрезать пол" if floor_only else "Разделить комнату стеной", draft.rooms):
				_room_first = Vector2.INF
				_room_split_preview.clear()
				_message("Две области пола готовы. При подъёме стен по линии появится перегородка." if floor_only else
					"Перегородка готова. Проём можно настроить инструментом «Проход».")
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
			_room_stair_rejected_end = Vector2.INF
			_sync_construction_view()
			_message("Поставьте центр поворотной площадки на сетке." if _room_stair_turning else
				"Теперь щёлкните на уровне «%s» у конца марша." % Rooms.level_label(target_level))
		else:
			var target := _room_stair_end(point)
			if _room_stair_turning and not _room_stair_turn.is_finite():
				if target == _room_stair_start: return
				_room_stair_turn = target
				_sync_construction_view()
				_message("Поставьте выход со второго марша на соседнем этаже.")
			elif _room_stair_down: _save_room_stair(target, _room_stair_start, _room_stair_turn)
			else: _save_room_stair(_room_stair_start, target, _room_stair_turn)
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
	_message("Выберите карточку во вкладке «Варианты».")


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
				_message("Предмет выбран. Карточка во вкладке «Варианты» заменит модель.")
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
	_tool_dock.actions.text = "Действия с предметом"
	for action in [["Перенести", "move"], ["Дублировать", "copy"]]:
		_tool_dock.add_action(action[0], func():
			_room_item_mode = action[1]
			_message("Щёлкни по новому месту на выбранном этаже. Esc отменяет.")
			_plugin.update_overlays())
	_tool_dock.add_action("Повернуть на 90°", func():
		var current := Rooms.read(_room_props)
		var selected := _selected_room_item(current)
		selected.turn = posmod(int(selected.get("turn", 0)) + 1, 4)
		_write_room_item(current, selected, _room_index, false))
	_tool_dock.add_action("Убрать предмет", func():
		var current := Rooms.read(_room_props)
		if _selected_room_item(current).is_empty(): return
		current[_room_index].items.remove_at(_room_item_index)
		if _commit_rooms("Убрать предмет", current):
			_room_item_index = -1
			_room_item_mode = ""
			_refresh_cards())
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
	var upper_layout := Site.shared_room_layout(_room_props.get_meta(Site.STYLES, {}))
	var next := Rooms.covering_visuals(rooms, _room_index, profiles, _tool, basement.get("depth", Rooms.STOREY_HEIGHT),
		_saved_floor_opening(), _room_storeys(), upper_layout)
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


func _room_has_protected_access() -> bool:
	return (Site.shared_room_layout(_room_props.get_meta(Site.STYLES, {})).has(Site.TOWER_SPIRAL) or
		not Site.compound_room_landings(_room_props).is_empty())


func _room_access_error(rooms: Array) -> String:
	var shell: PackedVector2Array = _room_props.get_meta(Rooms.SHELL_META, PackedVector2Array())
	var layout := Site.shared_room_layout(_room_props.get_meta(Site.STYLES, {}))
	return Rooms.room_access_error(rooms, shell, layout, Site.compound_room_landings(_room_props))


func _commit_rooms(action: String, rooms: Array, replacement: Variant = null, basement_edit: Variant = null,
		opening_edit: Variant = null) -> bool:
	var access_error := _room_access_error(rooms)
	if not access_error.is_empty():
		_message(access_error)
		return false
	var previous := _room_props.get_node_or_null(NodePath(Rooms.NAME))
	var stair: Dictionary = Rooms.read_stair(_room_props) if replacement == null else replacement
	var basement: Dictionary = Rooms.read_basement(_room_props) if basement_edit == null else basement_edit
	var storeys := _room_storeys()
	Rooms.update_storey_room_heights(rooms, storeys)
	var profiles := Rooms.stair_profiles(rooms, stair, basement, storeys)
	if profiles.has("error"):
		_message(profiles.error)
		return false
	for profile in Rooms.all_stair_profiles(profiles):
		var error := _room_stair_entry_error(profile)
		if not error.is_empty():
			_message(error)
			return false
	var balcony_error := Rooms.balcony_exit_error(rooms, profiles)
	if not balcony_error.is_empty():
		_message(balcony_error)
		return false
	var exit_error := Rooms.basement_exit_error(rooms, profiles)
	if not exit_error.is_empty():
		_message(exit_error)
		return false
	var window_error := Rooms.window_layout_error(rooms, basement.get("depth", Rooms.STOREY_HEIGHT), storeys)
	if not window_error.is_empty():
		_message(window_error)
		return false
	var shelf_error := Rooms.wall_items_error(rooms, basement.get("depth", Rooms.STOREY_HEIGHT))
	if not shelf_error.is_empty():
		_message(shelf_error)
		return false
	var shell: PackedVector2Array = _room_props.get_meta(Rooms.SHELL_META, PackedVector2Array())
	var styles: Dictionary = _room_props.get_meta(Site.STYLES, {})
	var metadata: Array[Dictionary] = []
	if opening_edit != null:
		styles = styles.duplicate(true)
		if opening_edit.is_empty(): styles[Site.CONTOUR].erase(Site.FLOOR_OPENING)
		else: styles[Site.CONTOUR][Site.FLOOR_OPENING] = opening_edit.duplicate()
		metadata.append({"node": _room_props, "key": Site.STYLES, "value": styles})
	var upper_layout := Site.shared_room_layout(styles)
	var opening: PackedVector2Array = upper_layout.get("opening", PackedVector2Array())
	var opening_error := Rooms.floor_opening_error(opening, rooms, profiles)
	if not opening_error.is_empty():
		_message(opening_error)
		return false
	var gallery_error := Site.compound_gallery_error(_room_props, upper_layout, profiles)
	if not gallery_error.is_empty():
		_message(gallery_error)
		return false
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
			if level == 0 and storeys.is_empty():
				room.height_m = _room_props.get_meta(Rooms.SHELL_HEIGHT_META, Rooms.HEIGHT)
		if Rooms.read_basement(_room_props) != basement:
			_message("Марш и люк этого дома используют готовый проём.")
			return false
	var floor_only := _room_is_floor_plan()
	var built := Rooms.build(rooms, stair, basement, shell, storeys, upper_layout,
		floor_only or styles.get(Site.HOUSE_PHASE, -1) == Site.HousePhase.WALLS, floor_only)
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
	var host := Site.compound_room_host(_room_props)
	var cover_parent := _room_props if host == null else host
	var cover := cover_parent.get_node_or_null("ВнутриДома") as EmberCutawayVolume
	if not shell.is_empty():
		var issue := Rooms.keep_basement_hatches(previous, built, rooms)
		if not issue.is_empty():
			built.free()
			if chimney.node != null: chimney.node.free()
			_message(issue)
			return false
	var paths: Array[NodePath] = []
	if cover != null:
		var prefix := str(cover.get_path_to(_room_props)) + "/" + str(Rooms.NAME) + "/"
		var ceilings := cover.ceiling_paths if host == null else cover.connected_cover_paths
		for path in ceilings:
			if not str(path).begins_with(prefix): paths.append(path)
		for mesh in built.find_children("Потолок*", "MeshInstance3D", true, false):
			paths.append(NodePath(prefix + str(built.get_path_to(mesh))))
		var property := &"ceiling_paths" if host == null else &"connected_cover_paths"
		properties.append({"node": cover, "property": property, "value": paths})
	_commit_facade(action, changes, metadata, [], false, {}, {}, properties)
	return true


func _room_is_floor_plan() -> bool:
	return _room_props.get_meta(Site.STYLES, {}).get(Site.HOUSE_PHASE, -1) == Site.HousePhase.FLOOR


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
	if _tool in ["room_contour", "room_platform", "room_opening"]: step = _contour_step()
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


func _saved_floor_opening() -> PackedVector2Array:
	var styles: Dictionary = _room_props.get_meta(Site.STYLES, {})
	return styles.get(Site.CONTOUR, {}).get(Site.FLOOR_OPENING, PackedVector2Array())


func _floor_opening_cards() -> void:
	if _room_level != 1:
		var upstairs := _button("К проёму на втором этаже", "WorkshopCardButton", "MoveUp")
		upstairs.pressed.connect(_select_room_level.bind(1))
		_cards.add_child(upstairs)
		return
	var apply := _button("Вырезать проём · Enter", "WorkshopPrimaryButton", "CheckBox")
	apply.name = "ApplyFloorOpening"
	apply.pressed.connect(func(): _apply_floor_opening(_room_draft))
	_cards.add_child(apply)
	if not _saved_floor_opening().is_empty():
		var fill := _button("Восстановить перекрытие", "WorkshopCardButton", "Reload")
		fill.name = "FillFloorOpening"
		fill.pressed.connect(_apply_floor_opening.bind(PackedVector2Array(), true))
		_cards.add_child(fill)


func _click_floor_opening(raw: Vector2) -> void:
	if _room_level != 1: return
	var point := raw.snapped(Vector2.ONE * _contour_step())
	if _room_draft.size() >= 3 and (point == _room_draft[0] or raw.distance_to(_room_draft[0]) < 0.20):
		_apply_floor_opening(_room_draft)
		return
	if not Geometry2D.is_point_in_polygon(point, _room_boundary(1)):
		_message("Поставьте точку внутри стен второго этажа.")
		return
	var draft := _room_draft.duplicate()
	draft.append(point)
	var error := Site.Layout.contour_error(draft, false, 0.5, 24)
	if error.is_empty(): _room_draft = draft
	else: _message(error.replace("Стены", "Края").replace("Стена", "Сторона"))


func _apply_floor_opening(points: PackedVector2Array, fill := false) -> void:
	if _room_level != 1 or not is_instance_valid(_room_props): return
	if not fill and points.size() < 3:
		_message("Поставьте хотя бы три угла проёма.")
		return
	if points == _saved_floor_opening():
		_room_draft.clear()
		_plugin.update_overlays()
		return
	var action := "Восстановить перекрытие" if fill else "Вырезать проём второго этажа"
	if _commit_rooms(action, Rooms.read(_room_props), null, null, points):
		_room_draft.clear()
		_message("Перекрытие восстановлено." if fill else "Проём готов. По краю остался проход с ограждением.")
		_plugin.update_overlays()


func _draw_floor_opening(overlay: Control, camera: Camera3D, rooms: Array) -> void:
	if _room_level != 1: return
	var saved := _saved_floor_opening()
	for i in saved.size():
		_draw_grid_segment(overlay, camera, _room_wall_world(saved[i], 0.04),
			_room_wall_world(saved[(i + 1) % saved.size()], 0.04), OUTLINE, 2.0)
	var draft := _room_draft.duplicate()
	var cursor := _room_pointer.snapped(Vector2.ONE * _contour_step()) if _room_pointer.is_finite() else Vector2.INF
	if cursor.is_finite() and not draft.has(cursor): draft.append(cursor)
	var closed := draft.size() >= 3
	var error := Site.Layout.contour_error(draft, closed, 0.5, 24)
	if closed and error.is_empty():
		var profiles := Rooms.stair_profiles(rooms, Rooms.read_stair(_room_props), Rooms.read_basement(_room_props), _room_storeys())
		if not profiles.has("error"): error = Rooms.floor_opening_error(draft, rooms, profiles)
	var color := SELECTED if error.is_empty() else Color("f18b78")
	for i in draft.size() if closed else maxi(0, draft.size() - 1):
		_draw_grid_segment(overlay, camera, _room_wall_world(draft[i], 0.04),
			_room_wall_world(draft[(i + 1) % draft.size()], 0.04), color, 2.8)
	for i in _room_draft.size():
		_draw_wall_handle(overlay, camera, _room_wall_world(_room_draft[i], 0.04), OUTLINE if i == 0 else SELECTED)
	if cursor.is_finite(): _draw_wall_handle(overlay, camera, _room_wall_world(cursor, 0.04), color)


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
	_message("Выбери материал ограждения во вкладке «Варианты»." if not _room_rail_edge.is_empty() else INSTRUCTIONS.room_platform_rail)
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
	if _tool == "room_opening":
		_draw_floor_opening(overlay, camera, rooms)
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
	var placement := _parameter_tab(tabs, "Размеры")
	var design := _parameter_tab(tabs, "Отделка")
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
	_parameter_section_buttons(tabs)
	tabs.tab_changed.connect(func(index: int): _opening_settings_tab = index)
	_window_controls.show()


func _parameter_tab(tabs: TabContainer, title: String) -> HFlowContainer:
	var form := HFlowContainer.new()
	form.name = title
	form.add_theme_constant_override("h_separation", 12)
	form.add_theme_constant_override("v_separation", 8)
	tabs.add_child(form)
	return form


func _parameter_section_buttons(tabs: TabContainer) -> void:
	tabs.tabs_visible = false
	var navigation := HFlowContainer.new()
	navigation.name = "ParameterSections"
	var parent := tabs.get_parent()
	parent.add_child(navigation)
	parent.move_child(navigation, tabs.get_index())
	var group := ButtonGroup.new()
	for index in tabs.get_tab_count():
		var button := _button(tabs.get_tab_title(index), "WorkshopSegmentButton")
		button.toggle_mode = true
		button.button_group = group
		button.set_pressed_no_signal(index == tabs.current_tab)
		button.pressed.connect(func(): tabs.current_tab = index)
		navigation.add_child(button)
	tabs.tab_changed.connect(func(index: int): navigation.get_child(index).set_pressed_no_signal(true))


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
	if _tool == "roof_details":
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
	edit.pressed.connect(_open_house_mesh.bind(house))
	_cards.add_child(edit)


func _open_house_mesh(house: Node3D) -> void:
	if is_instance_valid(house) and house.is_inside_tree():
		_plugin.open_house_mesh_authoring(_scene, house, _commit_house_mesh)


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
	if not terrace and balcony == null: return "На этом месте двери нужен балкон или настил этого этажа."
	if not terrace and not Site.balcony_door_fits(wall, balcony.get_meta(Site.BALCONY), options):
		return "Дверь должна выходить на свободный настил. Сдвиньте точку или расширьте балкон."
	if options.get("double_leaf", false): return "Для балкона выберите одну открывающуюся створку."
	return ""


func _facade_opening_error(hit: Dictionary, options: Dictionary, door: bool) -> String:
	var wall: Node3D = hit.wall
	if wall.has_meta(Site.COMPOUND_PORT): return "Проём связан с переходом. Измени его в «Корпуса и переходы»."
	var error := _window_error(wall, options)
	return _door_landing_error(wall, options, hit.side) if door and error.is_empty() else error


func _window_error(wall: Node3D, options: Dictionary) -> String:
	if bool(options.get("double_leaf", false)) and float(options.width) < Facade.Plot.DOUBLE_DOOR_MIN_WIDTH:
		return "Для двух створок нужна ширина от 1,5 м."
	var span := Facade.Plot.wall_end(wall)
	var needed := Facade.Plot.opening_horizontal_margin(options) * 2.0
	if needed > span + 0.0002:
		return "Длина секции %.2f м, проёму нужно %.2f м." % [span, needed]
	if not Facade.Plot.opening_position_fits(options, span):
		return "Сдвиньте проём дальше от края секции."
	if not Facade.Plot.opening_fits(options, Facade.Plot.wall_height(wall)):
		return "Уменьшите высоту проёма или сдвиньте его по вертикали."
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
	_replace_opening(wall, options, insert, _opening_action_title(wall, door), colors,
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
	var type := _choice_card("Тип света", ["Точечный", "Прожектор"], int(is_spot))
	type.name = prefix + "Kind"
	type.get_popup().set_item_tooltip(0, "Свет во все стороны")
	type.get_popup().set_item_tooltip(1, "Свет направленным конусом")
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
	var cone := HFlowContainer.new()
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


func _opening_structure_error(wall: Node3D, edit_round_passage := false) -> String:
	var house := wall.get_parent() as Node3D
	if not edit_round_passage and Site.round_part(house, wall.name) != null:
		return "Проход связан с круглой пристройкой. Настройте его в «Отделке стен»."
	if Facade.wall_module(wall) != null:
		return "Для отдельного проёма верните обычную стену через «Отделку стен»."
	if house.has_meta(Rooms.SHELL_META) and int(wall.get_meta(Site.Plot.LEVEL_META, 0)) == 0 \
		and wall.has_node("НаружнаяДверь") and not wall.get_meta(Site.SECONDARY_DOOR, false):
		return "Вход этого дома связан с анимированной дверью."
	return ""


func _opening_host_error(hit: Dictionary, door: bool) -> String:
	var wall: Node3D = hit.wall
	var structure_error := _opening_structure_error(wall)
	if not structure_error.is_empty(): return structure_error
	var kind := Site.Plot.placed_opening_kind(wall)
	var desired := Site.Plot.WALL_DOOR if door else Site.Plot.WALL_WINDOW
	var upper := int(wall.get_meta(Site.Plot.LEVEL_META, 0)) > 0
	if kind == Site.Plot.WALL_SOLID: return ""
	if hit.opening and (kind == desired or (door and upper and kind == Site.Plot.WALL_WINDOW)): return ""
	return "Секция занята. Выберите свободную секцию стены."


func _opening_action_title(wall: Node3D, door: bool) -> String:
	var kind := Site.Plot.placed_opening_kind(wall)
	if door and kind == Site.Plot.WALL_WINDOW: return "Заменить окно дверью"
	var verb := "Поставить" if kind == Site.Plot.WALL_SOLID else "Изменить"
	return verb + (" дверь" if door else " окно")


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
	if _tool in ["window", "door"]:
		var door := _tool == "door"
		var error := _opening_host_error(hit, door)
		if not error.is_empty():
			_message(error)
			_refresh_cards()
			return
		var kind := Facade.Plot.placed_opening_kind(wall)
		var upper := int(wall.get_meta(Site.Plot.LEVEL_META, 0)) > 0
		if door and upper and kind != Site.Plot.WALL_DOOR:
			error = _door_landing_error(wall, _new_opening_draft(hit), hit.side)
			if not error.is_empty():
				_message(error)
				_refresh_cards()
				return
	_selected = str(wall.get_parent().get_meta(Site.HOUSE))
	_facade_selection = hit.duplicate()
	if _tool == "decor":
		_decor_click(hit)
		return
	var hint := "Настройте проём в параметрах или подтвердите Enter." if _tool in ["window", "door"] else "Выберите карточку во вкладке «Варианты»."
	if _tool == "balcony": hint = "Настрой балкон в параметрах и нажми «Применить балкон»."
	if _tool == "wall" and _editing_house_corners:
		hint = "Потяните угловую точку." if not _site.house_corner_handles(wall.get_parent(), wall).is_empty() else "Углы пока доступны на корпусе без пристройки."
	elif _tool == "wall" and not _site.house_wall_handle(wall.get_parent(), wall).is_empty():
		hint = "Потяните точку, чтобы сдвинуть стену · отделка во вкладке «Варианты»."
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
	_message("Стена разделена. " + INSTRUCTIONS[_tool])


func _split_contour_facade(house: Node3D, wall: Node3D, base: Dictionary, at: float) -> void:
	var level := int(wall.get_meta(Site.Plot.LEVEL_META, 0))
	var contour := Site.contour_storey(base, level)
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
		_message("Стена разделена по сетке. " + INSTRUCTIONS[_tool])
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
		if entrance and house.has_meta(Rooms.SHELL_META):
			var frame := house.transform.affine_inverse() * _site.door_frame(house, wall, options)
			var point := frame.origin - frame.basis.z * 0.45
			metadata.append({"node": house, "key": Rooms.SHELL_ENTRY_META, "value": Vector2(point.x, point.z)})
	elif kind == Facade.Plot.WALL_SOLID:
		metadata.append({"node": wall, "key": Site.SECONDARY_DOOR, "value": null})
	var placed := Facade.Plot.placed_opening_kind(wall) == Facade.Plot.WALL_SOLID
	if placed:
		_facade_selection = {}
		_facade_hover = {}
	_opening_card = -1
	_commit_facade(action, changes, metadata)
	_message("Проём установлен. Выберите следующую секцию." if placed else "Проём обновлён · Ctrl + Z отменяет.")


func _stage_opening(wall: Node3D, options: Dictionary, insert: Node3D, colors: Dictionary,
		kind: int, changes: Array[Dictionary], metadata: Array[Dictionary], source: Node3D = null,
		door_asset := "", edit_round_passage := false) -> bool:
	var error := _opening_structure_error(wall, edit_round_passage)
	if not error.is_empty():
		if insert != null: insert.free()
		_message(error)
		return false
	var is_door := kind == Facade.Plot.WALL_DOOR
	var upper := int(wall.get_meta(Site.Plot.LEVEL_META, 0)) > 0
	var shared := wall.get_parent().has_meta(Rooms.SHELL_META)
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
	if saved.get(Site.HOUSE_PHASE, -1) == Site.HousePhase.WALLS:
		_advance_house_phase(Site.HousePhase.ROOF, draft)
		return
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


func _compound_interior_edit(changes: Array[Dictionary], metadata: Array) -> Dictionary:
	if not is_instance_valid(_room_props): return {}
	var host := Site.compound_room_host(_room_props)
	if host == null: return {}
	var plan := Site.compound_plan(host)
	var id := int(str(_room_props.name).trim_prefix("Корпус"))
	if not plan.volumes.has(id): return {}
	var current := _room_props.get_node_or_null(NodePath(Rooms.NAME))
	var branch := current
	for change in changes:
		var added: Node = change.get("added")
		if change.parent == _room_props and added != null and added.name == Rooms.NAME:
			branch = added
	if branch == null: return {}
	var layout := Site.shared_room_layout(_room_props.get_meta(Site.STYLES, {}))
	var interior := {"rooms": branch.get_meta(Rooms.PLAN_META, []), "stair": branch.get_meta(Rooms.STAIR_META, {}),
		"basement": branch.get_meta(Rooms.BASEMENT_META, {}), "opening": layout.get("opening", PackedVector2Array())}
	var edited := branch != current
	for record in metadata:
		if record.node == branch and record.key in [Rooms.PLAN_META, Rooms.STAIR_META, Rooms.BASEMENT_META]:
			var key: String = {Rooms.PLAN_META: "rooms", Rooms.STAIR_META: "stair", Rooms.BASEMENT_META: "basement"}[record.key]
			interior[key] = record.value
			edited = true
		if record.node == _room_props and record.key == Site.STYLES:
			var opening: PackedVector2Array = Site.shared_room_layout(record.value).get("opening", PackedVector2Array())
			edited = edited or interior.opening != opening
			interior.opening = opening
	if not edited: return {}
	plan.volumes[id].interior = interior.duplicate(true)
	var styles: Dictionary = host.get_meta(Site.STYLES)
	return {"node": host, "key": Site.STYLES, "value": styles.merged({Site.COMPOUND: plan}, true)}


func _commit_facade(label: String, changes: Array[Dictionary], metadata: Array = [], materials: Array = [],
		refresh_streets := false, excavation := {}, decor_selection := {}, properties: Array = []) -> void:
	var interior := _compound_interior_edit(changes, metadata)
	if not interior.is_empty(): metadata = metadata + [interior]
	var mesh_houses: Array[Node3D] = []
	var refresh_rows := false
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
		refresh_rows = refresh_rows or _affects_roadside(added) or _affects_roadside(removed)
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
	history.add_do_method(self, "_refresh_facade_view", _scene, refresh_streets, refresh_rows)
	history.add_undo_method(self, "_refresh_facade_view", _scene, refresh_streets, refresh_rows)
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
		or node.has_meta(Site.HOUSE) or node.has_meta(Site.LOT_FENCE) or node.has_meta(Levels.TAG) or node.name == &"Подход")


func _affects_roadside(node: Node) -> bool:
	return node != null and (node.has_meta(Roadside.TAG) or node.get_meta(Site.TERRACE, {}).get("kind") == "stairs")


func _refresh_facade_view(scene: Node, refresh_streets: bool, refresh_rows := false) -> void:
	if refresh_streets or refresh_rows:
		var map := scene as EmberMapLoader
		if map == null: map = scene.get_node_or_null("Map") as EmberMapLoader
		if map != null: map.queue_native_road_finish(refresh_streets)
	if _active:
		if scene == _scene and _site != null: _site.refresh_decks()
		if scene == _scene and _site != null and _selection_target.get("kind") == "rampart":
			var wall := _site.props.get_node_or_null(NodePath(_selection_target.id))
			if wall == null: _selection_target.clear()
			else: _selection_target.node = wall
		if scene == _scene and _tool in ["room_balcony", "room_basement_entry"] and not _room_balcony_edge.is_empty():
			var edge := _room_balcony_edge
			if not Rooms.exterior_edges(Rooms.read(_room_props), _room_level).any(func(item: Dictionary): return item == edge):
				_room_balcony_edge.clear()
		if scene == _scene and _mode == 2 and _site != null:
			var house := _site.find_piece(Site.HOUSE, _selected)
			var host := _room_target(house)
			if _room_props != host:
				_room_props = host
				if host == null: _set_mode(1)
				else:
					_room_index = -1
					_room_level = clampi(_room_level, Rooms.lowest_level(Rooms.read(host)),
						int(host.get_meta(Rooms.SHELL_FLOORS_META, 1)) - 1)
		if scene == _scene and _room_props != null:
			_room_basement_depth = Rooms.read_basement(_room_props).get("depth", Rooms.STOREY_HEIGHT)
			_sync_construction_view()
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
		if scene == _scene and _tool == "roadside":
			_clear_roadside_hover()
			if not _row_settings.is_empty():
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
				_lot_edit_drag.clear()
				_lot_edit_edge.clear()
				_lot_edit_motion = Transform2D.IDENTITY
		if scene == _scene and _room_props == null: _sync_construction_view()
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


func _stage_canal_axis(old: Path3D, points: PackedVector2Array, gaps := PackedFloat32Array(), street_widths := {}) -> Dictionary:
	var plan := _site.read_plan()
	var layout := _canal_axis_layout(plan, old, points, gaps, street_widths)
	if layout.has("error"): return layout
	var previous: Array = plan.regions.duplicate(true)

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
	var result := _rebuild_canal_axis(plan, previous, layout.guide, layout, layout.ids, old, records, exclude, changes)
	_site.terrain_draft = {}
	if result.has("error"):
		for change in changes: change.added.free()
	return result


func _canal_axis_layout(plan: Resource, canal: Path3D, points: PackedVector2Array, gaps: PackedFloat32Array,
		street_widths: Dictionary) -> Dictionary:
	var guide := _canal_guide(plan, canal)
	var ids: PackedStringArray = canal.get_node("Берега").bank_road_ids
	if guide.is_empty() or ids.size() != 2 or plan.index_of(ids[0]) < 0 or plan.index_of(ids[1]) < 0:
		return {"error": "В плане не найдены направляющая и обе улицы канала."}
	var first: float = street_widths.get(ids[0], plan.regions[plan.index_of(ids[0])].parameters.width_m)
	var last: float = street_widths.get(ids[1], plan.regions[plan.index_of(ids[1])].parameters.width_m)
	if gaps.is_empty(): gaps = guide.get("gap_profile_m", PackedFloat32Array())
	var layout := Site.Math.parallel_roads(points, first, guide.gap_m, _site.extent, last, gaps)
	layout.guide = guide
	layout.ids = ids
	return layout


func _preview_canal_axis(canal: Path3D, points: PackedVector2Array, gaps := PackedFloat32Array(), street_widths := {}) -> Dictionary:
	var plan := _site.read_plan()
	var layout := _canal_axis_layout(plan, canal, points, gaps, street_widths)
	if layout.has("error"): return layout
	var shape := Canal.draft_boundary(layout, layout.guide.gap_m, _site.terrain.vertex_spacing)
	if shape.has("error"): return shape
	var outlines := {}
	for side in layout.ids.size():
		var id: String = layout.ids[side]
		var index: int = plan.index_of(id)
		plan.regions[index].merge(layout.roads[side], true)
		outlines[id] = layout.outlines[side]
	var level := canal.to_global(canal.curve.get_point_position(0)).y
	var boundary: PackedVector2Array = shape.outline
	var issue := Watercourse.conflict_detail(_site, plan, boundary,
		{"axis": shape.axis, "start": level, "finish": level, "width": shape.widest * 2.0, "lake": {}},
		{}, canal.get_meta(Watercourse.FOOTPRINT, PackedVector2Array()))
	return issue.merged({"axis": shape.axis, "bank_outlines": outlines,
		"water": [boundary + PackedVector2Array([boundary[0]])]})


func _rebuild_canal_axis(plan: Resource, previous: Array, guide: Dictionary, layout: Dictionary,
		ids: PackedStringArray, old: Path3D, records: Array[Dictionary], exclude: Dictionary,
		changes: Array[Dictionary]) -> Dictionary:
	var roads := {}
	for side in ids.size():
		var id := ids[side]
		var index: int = plan.index_of(id)
		var road: Dictionary = plan.regions[index]
		var next: Dictionary = layout.roads[side]
		var built := _site.make_road(id, next.points_m, _site.road_style(road), {}, next.corner_radii_m,
			{}, false, {}, PackedFloat32Array(), {}, {}, true, next.parameters.width_m)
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
	var original := {"node": old, "heights": heights, "exclude": exclude,
		"level": old.to_global(old.curve.get_point_position(0)).y - _site.props.global_position.y}
	var canal := Canal.stage(_site, plan, layout, guide.gap_m, ids, original)
	if canal.has("error"): return canal
	changes.append({"parent": _site.props, "removed": old, "added": canal.node})
	var cut: Dictionary = canal.patch
	for index in cut.cells.size():
		heights[Vector2i(cut.cells[index])] = cut.after[index]
	var conflict := {}
	var error := _update_road_dependents(plan, previous, roads, changes, conflict)
	if not error.is_empty(): return conflict.merged({"error": error}, true)
	var target := Watercourse._node_target(_site, canal.node, "@/" + str(_site.props.get_path_to(old)))
	if target.is_empty(): return {"error": "Не удалось построить поверхность канала."}
	target.edited_canal = true
	var bridges := {}
	for change in changes:
		if is_instance_valid(change.removed) and change.added.has_meta(Site.Plot.BRIDGE_AXES_META):
			bridges[change.removed] = change.added
	var rivers := Watercourse.stage_canal_rivers(_site, plan, records, target, heights, bridges)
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
	var drawing := _tool == "curve"
	if drawing:
		_open_road_edit(staged.id)
	else:
		var corner := _corner_index
		_reset_pointer()
		_corner_index = corner
		_selected = staged.id
		_refresh_cards()
	if drawing:
		var result := "Дорога состыкована." if not finish.is_empty() else "Дорога готова."
		_message(result + " Потяните точку или выберите покрытие во вкладке «Варианты».")
	elif _tool == "road_points":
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
	return Grade.stage_moved_bridges(_site, previous, changed, changes, conflict)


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
	_draw_rampart_gate(overlay, camera)
	if _tool == "map_passage":
		_draw_map_links(overlay, camera)
		return
	if _mode == 0 and _tool == "select":
		_draw_map_selection(overlay, camera)
		return
	if _mode == 0:
		_draw_construction_cursor(overlay, camera)
	if _tool == "rampart":
		_draw_free_rampart(overlay, camera)
		return
	if _tool == "traversal":
		_draw_traversal(overlay, camera)
		return
	if _tool in CONTOUR_TOOLS:
		_draw_contour(overlay, camera)
		return
	if _tool == "house_compound" and _site != null:
		_draw_compound(overlay, camera)
		return
	if _tool == "roof" and not _dormer_target.is_empty():
		_draw_dormer_preview(overlay, camera)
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
	for region: Dictionary in _site.read_plan().regions:
		if region.kind == "construction" and region.id != _lot_edit.get("id", ""):
			_outline(overlay, camera, Site.Math.plan_controls(region), SELECTED if region.id == _selected else OUTLINE)
	if _tool == "house" and not _new_house_outline.is_empty():
		var color := SELECTED if _new_house_outline.fits else Color("f18b78")
		_outline(overlay, camera, _new_house_outline.outline, color)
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
	if _tool == "lot_fence":
		var plan := Site.Plan.read(_site.map)
		var lot := _selected_lot(plan)
		if not lot.is_empty():
			var frontage := Site.Math.street_frontage(_site.road_for_lot(plan.regions, lot), lot)
			if not frontage.is_empty(): _draw_lot_entrance_marker(overlay, camera, frontage.approach[0], SELECTED)
		return
	if _tool == "quarter":
		_draw_quarter(overlay, camera)
		return
	if _tool == "lot" and _choices.get("lot_placement", 0) == 0:
		for candidate in _lot_zones:
			_outline(overlay, camera, Site.Math.plan_controls(candidate), Color("aad775"))
			if _pointer.is_finite() and Site.Math.plot_has_point(candidate, _pointer):
				var frame := Site.Math.plot_frame(candidate)
				var world_at := func(point: Vector2) -> Vector3: return _site.construction_global_surface(frame * point) + Vector3.UP * 0.08
				_draw_build_grid(overlay, camera, Site.Math.plot_rect(candidate), 1.0, world_at)
	if _lot_draws_outline() and not _lot_outline_draft.is_empty():
		for index in _lot_outline_draft.size():
			var point := _lot_outline_draft[index]
			var at := _lot_control_position(point)
			if at.is_finite() and not camera.is_position_behind(at):
				overlay.draw_circle(camera.unproject_position(at), 5, SELECTED)
			if index > 0: _segment(overlay, camera, _lot_outline_draft[index - 1], point, SELECTED, 0.02, 0.02, true)
		var first := _lot_control_position(_lot_outline_draft[0])
		var closing := _lot_outline_draft.size() >= 3 and _draw_loop_start(overlay, camera, first, OUTLINE)
		if closing or _pointer.is_finite():
			var target := _lot_outline_draft[0] if closing else _pointer
			_segment(overlay, camera, _lot_outline_draft[-1], target, OUTLINE, 0.02, 0.02, true)
	if _lot_uses_corners() and _lot_corner.is_finite():
		_draw_lot_corners(overlay, camera)
	if not _lot_preview.is_empty():
		_outline(overlay, camera, Site.Math.plan_controls(_lot_preview), SELECTED)
	if _tool == "parallel":
		_draw_parallel(overlay, camera)
		return
	if _tool == "dirt_lane":
		_draw_dirt_lane(overlay, camera)
		return
	var plan := Site.Plan.read(_site.map) if _tool in ["curve", "branch"] else null
	var hint := _join_hint(plan)
	if _tool in PATH_TOOLS:
		var road := _draft_road()
		if not road.is_empty():
			var profile := {}
			var start: Dictionary = road.get("road_end_join", {})
			if plan != null and start.has("end"):
				var host := _road_link_host(plan, start)
				if not host.is_empty(): profile = Site.Math.road_end_profile(host, start.end)
			var valid := profile.is_empty() or Site.Math.road_end_error(profile, road.points_m, road.parameters.width_m).is_empty()
			if _tool == "ring":
				var endpoint: Dictionary = road.endpoint
				valid = not endpoint.get("occupied", false) and Site.Math.road_ring_error(road, _site.extent).is_empty()
				if not endpoint.is_empty():
					_draw_join_hint(overlay, camera, Site.Math.road_end_profile(endpoint.road, endpoint.end))
			if hint.has("direction"):
				var direction: Vector2 = hint.direction
				valid = direction.dot(road.points_m[1] - road.points_m[0]) > 0.0
			valid = valid and not road.has("join_error") and _road_support_error.is_empty() \
				and not _road_passage.has("error") and not _through_preview.has("error")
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
	if _river_preview.has("error") and (_river_preview.has("blocker") or _river_preview.has("point")):
		_draw_road_dependencies(overlay, camera, _river_preview)
	var color := Color("f18b78") if _river_preview.has("error") else Color("8ce1e8")
	if _river_preview.has("outline") and not _starting_water_enabled:
		_draw_river_outline(overlay, camera, _river_preview, color)
		for branch: Dictionary in _river_preview.get("branches", []):
			_draw_river_outline(overlay, camera, branch, color)
	elif _river_preview.has("error") and not _starting_water_enabled:
		for index in range(1, _path_points.size()):
			_segment(overlay, camera, _path_points[index - 1], _path_points[index], color)
	_draw_river_bank_fit(overlay, camera)
	for index in _path_points.size():
		var at := _river_control_position(index)
		if at.is_finite() and not camera.is_position_behind(at):
			var selected := index == _river_point or index == _river_width_point or index == _river_level_point
			overlay.draw_circle(camera.unproject_position(at), 6.0 if selected else 4.0, SELECTED)
	for handle in _river_section_handles():
		var value: float = handle.value
		var at: Vector3 = handle.at
		var dragging: bool = _river_section_drag.get("key") == handle.key
		if dragging:
			value = _river_section_drag.next
			at += Vector3(handle.axis) * (value - float(handle.value))
		if camera.is_position_behind(at): continue
		_water_level_segment(overlay, camera, handle.from, at, OUTLINE)
		var pixel := camera.unproject_position(at)
		overlay.draw_rect(Rect2(pixel - Vector2.ONE * 4.0, Vector2.ONE * 8.0), OUTLINE)
		if dragging or pixel.distance_squared_to(_cursor_pixel) <= 100.0:
			_draw_overlay_marker(overlay, pixel, OUTLINE, "%s %.2f м" % [handle.label, value])
	if _can_extend_river():
		_draw_river_cursor(overlay, camera)
	elif _path_points.is_empty() and not _river_hover_water.is_empty() and _river_hover_host.is_empty():
		var at: Vector3 = _river_hover_water.position
		if not camera.is_position_behind(at):
			_draw_overlay_marker(overlay, camera.unproject_position(at), color, "Озеро · %.2f м" % at.y)


func _draw_river_bank_fit(overlay: Control, camera: Camera3D) -> void:
	if _river_fit_preview.is_empty() or not _river_preview.has("axis") or _river_point >= 0: return
	var before: Dictionary = _river_fit_preview.previous
	var axis: Curve2D = _river_preview.axis
	var length := axis.get_baked_length()
	var count := maxi(2, ceili(length / 0.65))
	var former := Vector3.INF
	var current := Vector3.INF
	var label_at := Vector3.INF
	var drop := 0.0
	var previous_color := Color("f2bd83")
	var current_color := Color("8ce1e8")
	var markers: Array[Dictionary] = []
	for index in range(count + 1):
		var station := length * float(index) / count
		var at := axis.sample_baked(station) + _site.origin
		var old_y := Watercourse.level_at(before, station)
		var new_y := Watercourse.level_at(_river_preview, station)
		if old_y - new_y < 0.01:
			former = Vector3.INF
			if label_at.is_finite(): markers.append({"at": label_at, "drop": drop})
			label_at = Vector3.INF
			drop = 0.0
			continue
		var top := Vector3(at.x, old_y, at.y)
		var bottom := Vector3(at.x, new_y, at.y)
		if former.is_finite():
			_water_level_segment(overlay, camera, former, top, previous_color)
			_water_level_segment(overlay, camera, current, bottom, current_color)
		former = top
		current = bottom
		if old_y - new_y > drop:
			label_at = bottom
			drop = old_y - new_y
	if label_at.is_finite(): markers.append({"at": label_at, "drop": drop})
	for marker in markers:
		var at: Vector3 = marker.at
		var above := at + Vector3.UP * float(marker.drop)
		_water_level_segment(overlay, camera, above, at, current_color)
		if not camera.is_position_behind(at):
			_draw_overlay_marker(overlay, camera.unproject_position(at), current_color, "−%.2f м" % marker.drop)


func _draw_construction_cursor(overlay: Control, camera: Camera3D) -> void:
	if _tool == "roadside" or (_tool == "lot" and not _lot_edit.is_empty()):
		_surface_grid.hide()
		return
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
	var kind: String = _surface_cursor.get("kind", "Опора")
	var label := "%s · %.2f м" % [kind, at.y] if mode == "Стык" and kind in ["Продлить дорогу", "Править дорогу", "Стык концов", "Т-образный стык"] \
		else "%s · %s · %.2f м" % [mode, kind, at.y]
	if _lot_uses_corners() and _lot_corner.is_finite() and _pointer.is_finite() and _pointer != _lot_corner:
		var size := (_pointer - _lot_corner).abs()
		if int(_choices.get("lot_turn", 0)) % 2 == 1: size = Vector2(size.y, size.x)
		label = "Участок %d × %d м" % [size.x, size.y]
		color = SELECTED if _lot_corner_error.is_empty() else Color("f18b78")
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
	if _tool == "stairs" and _choices.get("stair_route", false):
		_draw_stair_route(overlay, camera)
		return
	if _tool == "retaining_wall" and _choices.get("free_retaining_wall", false):
		_draw_retaining_path(overlay, camera)
		return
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
		var target := _pointer
		if not _retaining_road.is_empty() and target.is_finite():
			target = _retaining_street_edge(target, _retaining_road_side)
			if _path_points.is_empty(): _draw_ground_handles(overlay, camera, PackedVector2Array([target]), SELECTED, 0)
		if not _path_points.is_empty() and _pointer.is_finite():
			if _path_points.size() == 2:
				_segment(overlay, camera, _path_points[0], _path_points[1], SELECTED)
			_segment(overlay, camera, _path_points[-1], target, Color("f18b78"))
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


func _draw_retaining_path(overlay: Control, camera: Camera3D) -> void:
	if _path_points.is_empty(): return
	var color := Color("f18b78") if _terrace_preview.has("error") else SELECTED
	for point in _path_points:
		_draw_wall_handle(overlay, camera, _lot_control_position(point), color)
	var edge: PackedVector3Array = _terrace_preview.get("edge", PackedVector3Array())
	var sides: PackedVector3Array = _terrace_preview.get("sides", PackedVector3Array())
	for index in range(1, edge.size()):
		for sign_value in [-1.0, 1.0]:
			_terrace_line(overlay, camera, edge[index - 1] + sides[index - 1] * sign_value,
				edge[index] + sides[index] * sign_value)
	if is_instance_valid(_terrace_selected): return
	var closing := _path_points.size() >= 3 and _draw_loop_start(overlay, camera, _lot_control_position(_path_points[0]), OUTLINE)
	if closing or _pointer.is_finite():
		_segment(overlay, camera, _path_points[-1], _path_points[0] if closing else _pointer, color)
	if _terrace_preview.has("point"): _draw_road_dependencies(overlay, camera, _terrace_preview)


func _draw_stair_route(overlay: Control, camera: Camera3D) -> void:
	var color := Color("f18b78") if _terrace_preview.has("error") else SELECTED
	var handles := _stair_route_handles()
	for index in handles.size():
		var world := handles[index]
		if not world.is_finite() or camera.is_position_behind(world): continue
		if index > 0: _draw_grid_segment(overlay, camera, handles[index - 1], world, color, 2.0)
		var focused := index == _stair_route_point
		var tint := OUTLINE if focused else color
		overlay.draw_circle(camera.unproject_position(world), 7.0 if focused else 5.0, tint, true, -1.0, true)
		var lift := world + Vector3.UP * 0.7
		_draw_grid_segment(overlay, camera, world, lift, color, 1.0)
		var pixel := camera.unproject_position(lift)
		overlay.draw_rect(Rect2(pixel - Vector2(5, 5), Vector2(10, 10)), tint)
		if focused:
			_draw_overlay_marker(overlay, pixel, tint, "Точка %d · подъём %.2f м" % [index + 1, _stair_route_lifts[index]])
	if not _stair_route_drag.is_empty(): return
	for flight: Dictionary in _terrace_preview.get("flights", []):
		_draw_stair_flight(overlay, camera, flight.edge, flight.bottoms.size(), flight.width)
	for deck: Dictionary in _terrace_preview.get("platforms", []):
		var outline: PackedVector2Array = deck.outline
		for index in outline.size():
			var a := outline[index] + _site.origin
			var b := outline[(index + 1) % outline.size()] + _site.origin
			var y: float = deck.top + _site.props.global_position.y
			_draw_grid_segment(overlay, camera, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), color, 2.0)
	if _terrace_preview.has("point"): _draw_road_dependencies(overlay, camera, _terrace_preview)


func _roadside_cards() -> void:
	var kind: String = _row_settings.get("kind", ROW_KINDS[int(_choices.get("roadside_kind", 0))])
	var area: bool = _row_settings.get("area", _roadside_binding() == ROW_AREA)
	var type := _choice_card("Что поставить", ROW_TITLES, ROW_KINDS.find(kind))
	type.name = "RoadsideKind"
	type.set_item_disabled(0, area)
	type.item_selected.connect(_choose_roadside_kind)
	_roadside_variants(kind, int(_row_settings.get("variant", _choices.get("roadside_" + kind, 0))))
	if _row_settings.is_empty():
		var target := _choice_card("Размещение", ["Авто", "Дорога", "Край участка", "Свободная линия", "Площадь по точкам"], _roadside_binding())
		target.name = "RoadsideTarget"
		target.item_selected.connect(func(index: int):
			if _row_context_binding >= 0:
				_row_context_binding = index
			else:
				_choices.roadside_target = index
			_clear_roadside_hover()
			if index == ROW_AREA and kind == "hedge": _choices.roadside_kind = ROW_KINDS.find("asset")
			_refresh_cards()
			if index == ROW_AREA: _message("Обведите площадь. Щёлкните по первой точке или нажмите Enter.")
			elif index == ROW_FREE_LINE: _message("Поставьте точки линии. Enter применяет. Щелчок по первой точке замыкает ряд.")
			_plugin.update_overlays())
		return
	var free := _row_settings.has("path_m")
	var on_road: bool = _row_settings.edge < 0
	var plan := Site.Plan.read(_site.map)
	var index: int = plan.index_of(_row_settings.host) if plan != null else -1
	if index >= 0:
		var host: Dictionary = plan.regions[index]
		var detail: String = host.name if on_road else "%s · край %d" % [host.name, _row_settings.edge + 1]
		_tool_dock.set_target("Ряд вдоль дороги" if on_road else "Ряд по краю участка", detail)
	if free: _tool_dock.set_target("Расстановка по площади" if area else "Свободный ряд по точкам")
	else:
		var sides := ["Слева", "Справа"] if on_road else ["Снаружи", "Внутри"]
		var side := _choice_card("Сторона", sides, 0 if _row_settings.side > 0 else 1)
		side.name = "RoadsideSide"
		side.tooltip_text = "Сторона по направлению стрелки от начала улицы к концу." if on_road else ""
		side.item_selected.connect(func(index: int):
			_row_settings.side = 1 if index == 0 else -1
			_preview_roadside())
	if kind != "hedge":
		_roadside_number("Шаг", "spacing", 1.5, 30.0, 0.25, "м")
	if area:
		_roadside_number("Вариант раскладки", "seed", 0, 9999, 1, "", 1.0)
		var vary := CheckBox.new()
		vary.text = "Разные повороты"
		vary.set_pressed_no_signal(_row_settings.get("vary_yaw", true))
		vary.toggled.connect(func(enabled: bool):
			_row_settings.vary_yaw = enabled
			_preview_roadside())
		_cards.add_child(vary)
	if not free:
		_roadside_number("Отступ", "offset", 0.35, 15.0, 0.1, "м")
		_roadside_number("Начало", "start", 0, 100, 1, "%", 100.0)
		_roadside_number("Конец", "end", 0, 100, 1, "%", 100.0)
	var saved := Roadside.row(_site.props, _row_settings.id)
	var place := "Расставить объекты · Enter" if area else "Поставить ряд · Enter"
	var apply := _button(place if saved == null else "Применить правку · Enter", "WorkshopPrimaryButton", "CheckBox")
	apply.name = "ApplyRoadsideRow"
	apply.disabled = int(_row_layout.get("usable", 0)) == 0
	apply.pressed.connect(_commit_roadside)
	_cards.add_child(apply)
	var clear := _button("Начать новую разметку" if area else "Выбрать другую линию", "WorkshopSegmentButton")
	clear.name = "PickRoadsideLine"
	clear.pressed.connect(_clear_roadside_row)
	_cards.add_child(clear)
	if saved != null:
		_tool_dock.actions.text = "Действия с расстановкой" if area else "Действия с рядом"
		_tool_dock.add_action("Добавить объекты в этой области" if area else "Добавить ряд на этой линии", _new_roadside_row)
		_tool_dock.add_action("Убрать расстановку" if area else "Убрать ряд", func():
			_commit_facade("Убрать оформление", [{"parent": _site.props, "added": null, "removed": saved}])
			_clear_roadside_row())


func _roadside_variants(kind: String, selected: int) -> void:
	if kind == "asset":
		_roadside_asset_cards()
		return
	var titles: Array = {"hedge": ["Стриженая изгородь"], "lamp": ["Уличный фонарь", "Бумажный фонарь"],
		"tree": ["Дуб", "Берёза"]}[kind]
	for index in titles.size():
		var card := _gallery_card(titles[index], "MeshInstance3D", index == selected, _choose_roadside_variant.bind(kind, index))
		_preview_asset_card(card, Roadside.preview_path(kind, index))


func _roadside_asset_cards() -> void:
	var current: String = _row_settings.get("asset_id", _choices.get("roadside_asset_id", ""))
	var picker := FurnishPicker.new() as EmberVisualLibraryPicker
	picker.set_page_size(20)
	if _row_asset_catalog.is_empty(): _row_asset_catalog = Roadside.asset_entries()
	picker.setup("Модели", _row_asset_catalog, current)
	picker.set_choose_text("Выбрать")
	picker.set_choice_hint_visible(false)
	picker.custom_minimum_size = Vector2(0.0, 260.0)
	picker.value_chosen.connect(_choose_roadside_asset)
	_variant_cards.add_child(picker)
	var entry := picker.selected_entry() if picker.selected_id() == current else {}
	var browse := _button(entry.get("title", "Выбрать модель"), "WorkshopSegmentButton", "MeshInstance3D")
	browse.name = "PickRoadsideAsset"
	browse.tooltip_text = "Выбрать модель из «Ассетов»"
	browse.pressed.connect(func(): _tool_dock._tabs.current_tab = ToolDock.VARIANTS)
	_cards.add_child(browse)
	if not entry.is_empty():
		var card := _gallery_card(entry.title, "MeshInstance3D", true, func(): _tool_dock._tabs.current_tab = ToolDock.VARIANTS)
		_preview_asset_card(card, entry.previewPath)


func _choose_roadside_asset(id: String) -> void:
	_choices.roadside_asset_id = id
	if not _row_settings.is_empty():
		_row_settings.asset_id = id
		_preview_roadside()
	_clear_roadside_hover()
	_refresh_cards()
	_tool_dock._tabs.current_tab = ToolDock.PARAMETERS
	_plugin.update_overlays()


func _choose_roadside_kind(index: int) -> void:
	var kind: String = ROW_KINDS[index]
	_choices.roadside_kind = index
	var current := _row_hover_settings if _row_settings.is_empty() else _row_settings
	if not current.is_empty() and current.kind != kind:
		current.kind = kind
		current.skipped = PackedInt32Array()
		current.gaps = []
		if kind == "asset": current.asset_id = _choices.get("roadside_asset_id", "")
	_choose_roadside_variant(kind, int(_choices.get("roadside_" + kind, 0)))


func _choose_roadside_variant(kind: String, variant: int) -> void:
	_choices["roadside_" + kind] = variant
	if not _row_settings.is_empty():
		_row_settings.variant = variant
		_preview_roadside()
	elif not _row_hover_settings.is_empty():
		_row_hover_settings.variant = variant
		var plan := Site.Plan.read(_site.map)
		_row_hover_layout = Roadside.layout(_site, plan.regions, _row_hover_settings) if plan != null else {}
	_refresh_cards()
	_plugin.update_overlays()


func _new_roadside_row() -> void:
	_row_source = null
	_row_settings.id = ""
	_row_settings.skipped = PackedInt32Array()
	_row_settings.gaps = []
	_preview_roadside()
	_refresh_cards()
	_message("Выберите модель и шаг, затем нажмите Enter." if _row_settings.get("area", false)
		else "Выберите объект и отступ нового ряда, затем нажмите Enter.")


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
	control.name = "Roadside_" + key
	control.value_changed.connect(func(value: float):
		_row_settings[key] = value / scale
		if _row_settings.get("area", false) and key in ["spacing", "seed"]:
			_row_settings.skipped = PackedInt32Array()
		_preview_roadside())


func _has_roadside(map: EmberMapLoader) -> bool:
	var props := map.get_node_or_null("Props")
	return props != null and props.get_children().any(func(node: Node): return node.has_meta(Roadside.TAG))


func _open_roadside_tool(mode: int) -> void:
	if _tool in ["lot", "lot_fence"] and not _lot_navigation_allowed(): return
	_set_tool("roadside", mode)


func _roadside_binding() -> int:
	return _row_context_binding if _row_context_binding >= 0 else int(_choices.get("roadside_target", 0))


func _drawing_free_row() -> bool:
	return _row_settings.has("path_m") and _row_settings.id.is_empty() and not _row_settings.get("closed", false)


func _append_free_row_point(point: Vector2) -> void:
	if not _site.crossing_floor(point).is_finite():
		_message("Поставь точку ряда на сухой опоре.")
		return
	if _row_settings.is_empty():
		var kind: String = ROW_KINDS[int(_choices.get("roadside_kind", 0))]
		var area := _roadside_binding() == ROW_AREA
		if area and kind == "hedge": kind = "asset"
		_row_settings = {"id": "", "host": "", "edge": -1, "side": 1, "kind": kind,
			"path_m": PackedVector2Array(), "offset": 0.0, "start": 0.0, "end": 1.0, "spacing": 5.0,
			"variant": int(_choices.get("roadside_" + kind, 0)), "skipped": PackedInt32Array(), "gaps": []}
		if kind == "asset": _row_settings.asset_id = _choices.get("roadside_asset_id", "")
		if area: _row_settings.merge({"area": true, "seed": 0, "vary_yaw": true})
	var points: PackedVector2Array = _row_settings.path_m
	if points.size() >= 32 or (not points.is_empty() and point.distance_to(points[-1]) < 1.0):
		_message("Между точками нужен 1 м. В контуре может быть до 32 точек.")
		return
	points.append(point)
	_row_settings.path_m = points
	if points.size() == 1: _refresh_cards()
	_preview_roadside()


func _roadside_has_draft() -> bool:
	return not _row_settings.is_empty() and (_row_settings.id.is_empty() or (
		is_instance_valid(_row_source) and _row_settings != _row_source.get_meta(Roadside.TAG)))


func _restore_roadside_draft() -> String:
	if _row_draft.is_empty(): return ""
	var draft := _row_draft
	_row_draft = {}
	var settings: Dictionary = draft.settings
	if not settings.id.is_empty():
		var saved := Roadside.row(_site.props, settings.id)
		if saved == null or saved.get_instance_id() != draft.source_id:
			return "Правка ряда сброшена, потому что исходный ряд изменился."
		_row_source = saved
	_row_settings = settings
	_selected = settings.host
	return ""


func _roadside_target(plan: Resource, point: Vector2, road_id: String) -> Dictionary:
	if plan == null or not point.is_finite(): return {}
	var mode := _roadside_binding()
	if mode in [ROW_FREE_LINE, ROW_AREA]: return {}
	if mode != 2:
		var index: int = plan.index_of(road_id) if not road_id.is_empty() else -1
		var road: Dictionary = plan.regions[index] if index >= 0 else _road_at(plan, point, [], true)
		if road.get("kind", "") == "road" and road.get("enabled", true):
			var previous: int = _row_hover_settings.get("side", 1) if _row_hover_settings.get("host") == road.id else 1
			return {"host": road.id, "edge": -1, "side": Roadside.road_side(road, point, previous)}
	if mode == 1: return {}
	var target := Roadside.plot_edge(plan.regions, point)
	if not target.is_empty(): target.side = 1
	return target


func _hover_roadside(point: Vector2, road_id: String) -> void:
	var plan := Site.Plan.read(_site.map)
	var target := _roadside_target(plan, point, road_id)
	if target.is_empty():
		_clear_roadside_hover()
		return
	var kind: String = ROW_KINDS[int(_choices.get("roadside_kind", 0))]
	var draft := {"id": "", "host": target.host, "edge": target.edge, "kind": kind, "side": target.side,
		"offset": 0.95, "start": 0.02, "end": 0.98, "spacing": 5.0, "variant": int(_choices.get("roadside_" + kind, 0)),
		"skipped": PackedInt32Array(), "gaps": []}
	if kind == "asset": draft.asset_id = _choices.get("roadside_asset_id", "")
	if draft == _row_hover_settings: return
	_row_hover_settings = draft
	_row_hover_layout = Roadside.layout(_site, plan.regions, draft)


func _clear_roadside_hover() -> void:
	_row_hover_settings = {}
	_row_hover_layout = {}


func _clear_roadside_row() -> void:
	_row_source = null
	_row_settings = {}
	_row_layout = {}
	_selected = ""
	_clear_roadside_hover()
	_refresh_cards()
	_message(INSTRUCTIONS.roadside)
	_plugin.update_overlays()


func _open_roadside_row(row: Node3D) -> void:
	_row_source = row
	_row_settings = row.get_meta(Roadside.TAG).duplicate(true)
	_selected = _row_settings.host
	_choices.roadside_kind = ROW_KINDS.find(_row_settings.kind)
	_choices["roadside_" + _row_settings.kind] = _row_settings.variant
	if _row_settings.kind == "asset": _choices.roadside_asset_id = _row_settings.asset_id
	_clear_roadside_hover()
	_preview_roadside()
	_refresh_cards()


func _cancel_roadside() -> void:
	var saved := Roadside.row(_site.props, _row_settings.id)
	if saved != null and _row_settings != saved.get_meta(Roadside.TAG):
		_open_roadside_row(saved)
		_message("Правка ряда отменена.")
	else:
		_clear_roadside_row()


func _roadside_click(point: Vector2, existing: bool, road_id := "", gap := false) -> void:
	if existing:
		if _roadside_has_draft():
			_message("Сначала примените примерку ряда или отмените её через Esc.")
			return
		var plan := Site.Plan.read(_site.map)
		var regions: Array = plan.regions if plan != null else []
		var best := 1.35
		var selected: Node3D
		for child in _site.props.get_children():
			if not child.has_meta(Roadside.TAG): continue
			var settings: Dictionary = child.get_meta(Roadside.TAG)
			var layout := Roadside.layout(_site, regions, settings)
			for slot: Dictionary in layout.get("slots", []):
				var distance: float = point.distance_to(slot.point)
				if distance >= best: continue
				best = distance
				selected = child
		if selected == null:
			_message("Щёлкните ближе к готовому ряду.")
			return
		_open_roadside_row(selected)
		return
	if not gap and (_drawing_free_row() or (_row_settings.is_empty() and _roadside_binding() in [ROW_FREE_LINE, ROW_AREA])):
		_append_free_row_point(point)
		return
	if not _row_settings.is_empty():
		if _toggle_roadside_gap(point): _preview_roadside()
		return
	_hover_roadside(point, road_id)
	if _row_hover_settings.is_empty():
		_message(INSTRUCTIONS.roadside)
		return
	_row_source = null
	_row_settings = _row_hover_settings
	_selected = _row_settings.host
	_clear_roadside_hover()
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
	var plan := Site.Plan.read(_site.map)
	_row_layout = Roadside.layout(_site, plan.regions if plan != null else [], _row_settings)
	var apply := _cards.find_child("ApplyRoadsideRow", true, false) as Button
	if apply != null: apply.disabled = int(_row_layout.get("usable", 0)) == 0
	var area: bool = _row_settings.get("area", false)
	if _row_layout.has("error"):
		_message(_row_layout.error)
	elif _row_layout.is_empty():
		_message("Поставь следующую точку контура." if area else ("Поставь следующую точку свободной линии."
			if _drawing_free_row() else "Выберите существующую линию и проверьте начало и конец ряда."))
	elif _row_layout.usable == 0:
		_message("Здесь ничего не помещается. Наведите на метку, чтобы узнать причину.")
	else:
		var blocked := 0
		for slot: Dictionary in _row_layout.slots:
			if not slot.reason.is_empty(): blocked += 1
		var summary := "Добавь точки или нажми Enter. Ctrl + щелчок по метке оставит проход." if _drawing_free_row() \
			else ("Оранжевые метки показывают пропуски · Enter применяет ряд." if blocked > 0 else "Щёлкните по метке, чтобы оставить проход · Enter применяет ряд.")
		_message("Щёлкни по первой точке или нажми Enter. Ctrl + щелчок исключает объект." if area else summary)
	_plugin.update_overlays()


func _commit_roadside() -> void:
	_preview_roadside()
	if int(_row_layout.get("usable", 0)) == 0: return
	var saved := Roadside.row(_site.props, _row_settings.id)
	if saved == null and _row_settings.id.is_empty(): _row_settings.id = "row_%s" % Time.get_ticks_usec()
	var row := Node3D.new()
	var area: bool = _row_settings.get("area", false)
	row.name = "Объекты по площади" if area else {"hedge": "Изгородь вдоль линии", "lamp": "Фонари вдоль линии",
		"tree": "Деревья вдоль линии", "asset": "Ряд объектов"}[_row_settings.kind]
	row.set_meta(Roadside.TAG, _row_settings.duplicate(true))
	_row_source = row
	_commit_facade("Сохранить оформление", [{"parent": _site.props, "added": row, "removed": saved}])
	_refresh_cards()
	_message("Расстановка сохранена в сцене. Ctrl + Z отменяет правку.")


func _draw_roadside(overlay: Control, camera: Camera3D) -> void:
	var settings := _row_hover_settings if _row_settings.is_empty() else _row_settings
	var layout := _row_hover_layout if _row_settings.is_empty() else _row_layout
	var area: bool = settings.get("area", false)
	if _drawing_free_row():
		var points: PackedVector2Array = _row_settings.path_m
		for point in points: _draw_wall_handle(overlay, camera, _lot_control_position(point), SELECTED)
		if layout.is_empty() or layout.has("error"):
			var tint := Color("f18b78") if layout.has("error") and points.size() >= 3 else OUTLINE
			for i in range(1, points.size()): _segment(overlay, camera, points[i - 1], points[i], tint, 0.08, 0.08, true)
		var closing := points.size() >= 3 and _draw_loop_start(overlay, camera, _lot_control_position(points[0]), OUTLINE)
		if closing or _pointer.is_finite():
			_segment(overlay, camera, points[-1], points[0] if closing else _pointer, OUTLINE, 0.02, 0.02, true)
	if layout.is_empty() or layout.has("error"): return
	var continuous: bool = settings.kind == "hedge"
	var green := Color("b1e5a3")
	var orange := Color("ffc381")
	var edge: PackedVector2Array = layout.edge_line
	if area or not settings.has("path_m"):
		for index in range(1, edge.size()):
			_segment(overlay, camera, edge[index - 1], edge[index], OUTLINE, 0.08, 0.08, true)
	if not area:
		var guide: Transform2D = layout.guide
		var end := guide.origin + guide.y * 0.7
		_segment(overlay, camera, guide.origin - guide.y * 0.7, end, OUTLINE)
		for side in [-1.0, 1.0]:
			_segment(overlay, camera, end, end - guide.y * 0.32 + guide.x * side * 0.22, OUTLINE)
		if _row_settings.is_empty():
			var anchor := _site.global_surface(guide.origin)
			if anchor.is_finite() and not camera.is_position_behind(anchor):
				_draw_overlay_marker(overlay, camera.unproject_position(anchor), OUTLINE,
					"Край участка %d" % (settings.edge + 1) if settings.edge >= 0 else ("Левая сторона дороги" if settings.side > 0 else "Правая сторона дороги"))
	for points: PackedVector2Array in layout.runs:
		for i in range(1, points.size()): _segment(overlay, camera, points[i - 1], points[i], green)
	var hover := {}
	var nearest := 0.85
	for slot: Dictionary in layout.slots:
		var distance: float = _pointer.distance_to(slot.point)
		if distance < nearest:
			hover = slot
			nearest = distance
		var floor: Vector3 = slot.floor
		if not floor.is_finite(): continue
		var blocked: bool = not slot.reason.is_empty()
		if continuous and (not blocked or int(slot.index) % 3 != 0): continue
		var at := _site.props.to_global(floor) + Vector3.UP * 0.12
		if camera.is_position_behind(at): continue
		var base := camera.unproject_position(at)
		var tint := orange if blocked else green
		overlay.draw_circle(base, 6.0, Color("24312b"), true, -1.0, true)
		overlay.draw_circle(base, 4.0, tint, true, -1.0, true)
		if blocked or settings.kind == "asset": continue
		var tree: bool = settings.kind == "tree"
		var top := at + Vector3.UP * (1.8 if tree else 2.1)
		if camera.is_position_behind(top): continue
		var crown := camera.unproject_position(top)
		overlay.draw_line(base, crown, Color("24312b"), 4.0, true)
		overlay.draw_line(base, crown, green, 2.0, true)
		overlay.draw_circle(crown, 8.0 if tree else 4.0, green, not tree, 2.0 if tree else -1.0, true)
	if hover.is_empty() or not Vector3(hover.floor).is_finite(): return
	var at := _site.props.to_global(hover.floor) + Vector3.UP * 0.2
	if camera.is_position_behind(at): return
	var reason: String = hover.reason
	if not reason.is_empty() or not _row_settings.is_empty():
		_draw_overlay_marker(overlay, camera.unproject_position(at), green if reason.is_empty() else orange,
			"Оставить пропуск" if reason.is_empty() else reason)


func _draw_bridge(overlay: Control, camera: Camera3D) -> void:
	var approach: Dictionary = _bridge_offer.get("approach", {}).get("roads", {})
	var road: Dictionary = approach.get(_bridge_start.get("link", {}).get("road", ""), {})
	if not road.is_empty():
		var plan: Resource = _bridge_offer.approach.plan
		_draw_road_line(overlay, camera, road, SELECTED, true, Site.Math.road_attachment_profile(road, plan.regions))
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
		title = _opening_action_title(wall, _tool == "door")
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


func _facade_rect_outline(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
		rect.end, Vector2(rect.position.x, rect.end.y)])


func _opening_preview_outline(options: Dictionary, rect: Rect2) -> PackedVector2Array:
	var outline := Facade.Plot.asset_opening_outline(options)
	if not outline.is_empty(): return outline
	var shape := int(options.get("top_shape", 0))
	if shape not in [Facade.Plot.TOP_ARCH, Facade.Plot.TOP_TRIANGLE]: return _facade_rect_outline(rect)
	var half := rect.size.x * 0.5
	var rise := minf(half, rect.size.y * 0.45)
	outline.append(rect.position)
	outline.append_array(Facade.Plot.opening_cap(rect.get_center().x, rect.end.y - rise, half, rise, shape))
	outline.append(Vector2(rect.end.x, rect.position.y))
	return outline


func _facade_screen_outline(camera: Camera3D, wall: Node3D, z: float, outline: PackedVector2Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for corner in outline:
		var point := wall.to_global(Vector3(corner.x, corner.y, z))
		if camera.is_position_behind(point): return PackedVector2Array()
		points.append(camera.unproject_position(point))
	points.append(points[0])
	return points


func _draw_facade_error(overlay: Control, at: Vector2, reason: String) -> void:
	var font := overlay.get_theme_default_font()
	var width := font.get_string_size(reason, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14).x
	at.x = clampf(at.x + 12.0, 8.0, maxf(8.0, overlay.size.x - width - 8.0))
	at.y = maxf(20.0, at.y - 8.0)
	overlay.draw_string_outline(font, at, reason, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, 4, Color("253733"))
	overlay.draw_string(font, at, reason, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color("ffc1b2"))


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
	var target_wall := _facade_selection.get("wall") as Node3D
	var has_target := is_instance_valid(target_wall) and target_wall.is_inside_tree()
	var hit := _facade_hover if _splitting_wall or _moving_opening or not has_target else _facade_selection
	if _moving_opening and not _opening_move_hit.is_empty(): hit = _opening_move_hit
	var wall := hit.get("wall") as Node3D
	if not is_instance_valid(wall) or not wall.is_inside_tree(): return
	var local: Vector3 = hit.local
	var z: float = hit.side * (Facade.Plot.wall_depth(wall) * 0.5 + 0.025)
	if _splitting_wall:
		var cut := snappedf(local.x, BUILD_GRID_FINE)
		var from := wall.to_global(Vector3(cut, 0, z))
		var to := from + Vector3.UP * Facade.Plot.wall_height(wall)
		if not camera.is_position_behind(from) and not camera.is_position_behind(to):
			var reason := _facade_split_error(wall, cut)
			var color := SELECTED if reason.is_empty() else Color("f18b78")
			overlay.draw_line(camera.unproject_position(from), camera.unproject_position(to), color, 3.0, true)
			if not reason.is_empty(): _draw_facade_error(overlay, camera.unproject_position(to), reason)
		return
	var rect := Rect2(0, 0, Facade.Plot.wall_end(wall), Facade.Plot.wall_height(wall))
	var reason := ""
	var mark := Vector2.INF
	var outline := PackedVector2Array()
	if _tool in ["window", "door"]:
		_draw_wall_grid(overlay, camera, wall, hit.side)
		var boundary := _facade_screen_outline(camera, wall, z, _facade_rect_outline(rect))
		if not boundary.is_empty(): overlay.draw_polyline(boundary, Color(OUTLINE, 0.7), 1.5, true)
		var door := _tool == "door"
		var options: Dictionary
		if _moving_opening:
			var target := _opening_target(hit)
			options = target.get("options", {})
			reason = target.get("error", "")
		elif hit == _facade_selection and not _window_draft.is_empty():
			options = _window_draft
		else:
			var kind := Site.Plot.placed_opening_kind(wall)
			var desired := Site.Plot.WALL_DOOR if door else Site.Plot.WALL_WINDOW
			options = Site.Plot.placed_opening_options(wall, 1.0) if kind == desired and hit.opening else _new_opening_draft(hit)
			reason = _opening_host_error(hit, door)
		if not options.is_empty():
			rect = Facade.opening_bounds(options)
			outline = _opening_preview_outline(options, rect)
			mark = Vector2(rect.get_center().x, rect.position.y if door else rect.get_center().y)
			if reason.is_empty(): reason = _facade_opening_error(hit, options, door)
		else:
			var snapped := _snap_wall_point(local)
			mark = Vector2(snapped.x, snapped.y)
	else:
		for piece in Facade.side_walls(wall):
			var x := wall.to_local(piece.global_position).x
			rect = rect.merge(Rect2(x, 0, Facade.Plot.wall_end(piece), rect.size.y))
	if outline.is_empty(): outline = _facade_rect_outline(rect)
	var points := _facade_screen_outline(camera, wall, z, outline)
	if points.is_empty(): return
	var color := SELECTED if hit == _facade_selection or _moving_opening else OUTLINE
	if not reason.is_empty(): color = Color("f18b78")
	if mark.is_finite(): overlay.draw_polyline(points, Color("253733"), 4.5, true)
	overlay.draw_polyline(points, color, 2.0, true)
	if mark.is_finite():
		var at := wall.to_global(Vector3(mark.x, mark.y, z))
		_draw_wall_handle(overlay, camera, at, color)
		if not reason.is_empty() and not camera.is_position_behind(at):
			_draw_facade_error(overlay, camera.unproject_position(at), reason)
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
