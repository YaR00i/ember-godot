@tool
extends RefCounted
## A room plan lives on the authored scene branch. All geometry uses metres.

const Plot = preload("res://addons/ember_import/ember_plot_construction.gd")
const MAP_META := &"_ember_room_editor"
const PLAN_META := &"_ember_room_plan"
const NAME := &"Комнаты"
const HEIGHT := 2.8
const PORTAL_WIDTH := 1.2
const FLOOR_COLORS := [Color("9b7757"), Color("797e77")]
const CEILING_COLORS := [Color("eadfc5"), Color("c5bdab")]

static func find_map(root: Node) -> EmberMapLoader:
	if root == null: return null
	var map := root as EmberMapLoader
	if map == null: map = root.get_node_or_null("Map") as EmberMapLoader
	return map if map != null and map.get_meta(MAP_META, false) and map.has_node("Props") else null


static func read(props: Node3D) -> Array:
	var branch := props.get_node_or_null(NodePath(NAME))
	return branch.get_meta(PLAN_META, []).duplicate(true) if branch != null else []


static func room_at(rooms: Array, point: Vector2) -> int:
	for index in rooms.size():
		if Rect2(rooms[index].bounds).has_point(point): return index
	return -1


static func room_rect(a: Vector2, b: Vector2) -> Rect2i:
	return Rect2i(Vector2i(a.min(b)), Vector2i((a - b).abs()))


static func validation(rect: Rect2i, rooms: Array) -> String:
	if rect.size.x < 3 or rect.size.y < 3 or rect.size.x > 16 or rect.size.y > 16:
		return "Размер комнаты от 3 до 16 м по каждой стороне."
	var connected := rooms.is_empty()
	for room in rooms:
		var other: Rect2i = room.bounds
		if rect.intersects(other): return "Комнаты пересекаются. Сдвиньте угол."
		var shared_x := mini(rect.end.x, other.end.x) - maxi(rect.position.x, other.position.x)
		var shared_y := mini(rect.end.y, other.end.y) - maxi(rect.position.y, other.position.y)
		if (shared_x >= 2 and (rect.end.y == other.position.y or other.end.y == rect.position.y)) or (
				shared_y >= 2 and (rect.end.x == other.position.x or other.end.x == rect.position.x)):
			connected = true
	return "" if connected else "Примкните к соседней комнате хотя бы двумя метрами стены."


static func build(rooms: Array) -> Node3D:
	var root := Node3D.new()
	root.name = NAME
	root.set_meta(PLAN_META, rooms)
	var edges := {}
	for index in rooms.size():
		var room: Dictionary = rooms[index]
		var rect: Rect2i = room.bounds
		var piece := StaticBody3D.new()
		piece.name = "Комната%d" % (index + 1)
		piece.position = Vector3(rect.position.x, 0.0, rect.position.y)
		root.add_child(piece)
		_build_surfaces(piece, Vector2(rect.size), room.floor, room.ceiling)
		for item in room.items:
			_add_item(piece, item)
		for x in range(rect.position.x, rect.end.x):
			_mark_edge(edges, Vector3i(0, rect.position.y, x), index)
			_mark_edge(edges, Vector3i(0, rect.end.y, x), index)
		for z in range(rect.position.y, rect.end.y):
			_mark_edge(edges, Vector3i(1, rect.position.x, z), index)
			_mark_edge(edges, Vector3i(1, rect.end.x, z), index)
	_build_walls(root, edges)
	return root


static func _mark_edge(edges: Dictionary, key: Vector3i, room: int) -> void:
	if not edges.has(key): edges[key] = []
	edges[key].append(room)


static func _build_walls(root: Node3D, edges: Dictionary) -> void:
	var walls := Node3D.new()
	walls.name = "Стены"
	root.add_child(walls)
	var material := Plot.wall_finish(Color("dcc9aa"), 0, 1.0)
	var keys := edges.keys()
	keys.sort()
	for key: Vector3i in keys:
		if not edges.has(key): continue
		var owners: Array = edges[key]
		var end := key.z
		while edges.get(Vector3i(key.x, key.y, end), []) == owners:
			edges.erase(Vector3i(key.x, key.y, end))
			end += 1
		var body := StaticBody3D.new()
		body.name = "Перегородка" if owners.size() == 2 else "НаружнаяСтена"
		body.position = Vector3(key.z, 0, key.y) if key.x == 0 else Vector3(key.y, 0, key.z)
		body.rotation.y = 0.0 if key.x == 0 else -PI * 0.5
		walls.add_child(body, true)
		var length := float(end - key.z)
		if owners.size() == 2 and length >= 2.0:
			var from := (length - PORTAL_WIDTH) * 0.5
			var to := from + PORTAL_WIDTH
			_wall_box(body, "Слева", 0, from, 0, material)
			_wall_box(body, "Справа", to, length, 0, material)
			_wall_box(body, "Перемычка", from, to, 2.18, material)
			var trim := Plot.wall_finish(Color("805b3f"), 0, 1.0)
			Plot.add_wall_box(body, "Рама", Vector3(from - 0.04, 2.16, -0.12), Vector3(to + 0.04, 2.23, 0.12), trim, 1.0, false)
		else:
			_wall_box(body, "Стена", 0, length, 0, material)


static func _wall_box(body: Node3D, title: String, first: float, last: float, low: float, material: Material) -> void:
	Plot.add_wall_box(body, title, Vector3(first, low, -0.09), Vector3(last, HEIGHT, 0.09), material, 1.0)


static func _build_surfaces(body: Node3D, size: Vector2, floor_style: int, ceiling_style: int) -> void:
	var floor_color: Color = FLOOR_COLORS[floor_style]
	Plot.add_wall_box(body, "Пол", Vector3(0, -0.15, 0), Vector3(size.x, -0.002, size.y),
		Plot.wall_finish(floor_color.darkened(0.3), 0, 1.0), 1.0)
	var colors := [Plot.wall_finish(floor_color, 0, 1.0), Plot.wall_finish(floor_color.lightened(0.06), 0, 1.0)]
	var row_width := 0.36 if floor_style == 0 else 1.0
	var tile_width := size.x if floor_style == 0 else 1.0
	for row in ceili(size.y / row_width):
		var z := row * row_width
		var end := minf(size.y, z + row_width) - 0.008
		for column in ceili(size.x / tile_width):
			var x := column * tile_width
			var right := minf(size.x, x + tile_width) - 0.008
			Plot.add_wall_box(body, "Покрытие%d_%d" % [row, column], Vector3(x, -0.01, z), Vector3(right, 0, end),
				colors[(row + column) % 2], 1.0, false)
	var ceiling := MeshInstance3D.new()
	ceiling.name = "Потолок"
	var plane := PlaneMesh.new()
	plane.size = size
	plane.material = Plot.wall_finish(CEILING_COLORS[ceiling_style], 0, 1.0)
	ceiling.mesh = plane
	ceiling.position = Vector3(size.x * 0.5, HEIGHT, size.y * 0.5)
	ceiling.rotation.x = PI
	ceiling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(ceiling)


static func _add_item(room: Node3D, item: Dictionary) -> void:
	var point: Vector2 = item.at
	var is_floor: bool = item.tool == "furnish"
	var root: Node3D = StaticBody3D.new() if is_floor else Node3D.new()
	root.name = "Предмет" if is_floor else "Подвес"
	root.position = Vector3(point.x, 0.0 if is_floor else HEIGHT, point.y)
	room.add_child(root, true)
	if is_floor:
		var wood := Plot.wall_finish(Color("72513a") if item.variant == 0 else Color("64726a"), 0, 1.0)
		var top := Plot.wall_finish(Color("aa7b50") if item.variant == 0 else Color("87968b"), 0, 1.0)
		if item.variant == 0:
			for x in [-0.37, 0.27]:
				Plot.add_wall_box(root, "НожкаЛ" if x < 0.0 else "НожкаП", Vector3(x, 0, -0.14),
					Vector3(x + 0.1, 0.39, 0.14), wood, 1.0)
			Plot.add_wall_box(root, "Сиденье", Vector3(-0.46, 0.39, -0.21), Vector3(0.46, 0.46, 0.21), top, 1.0)
		else:
			Plot.add_wall_box(root, "Корпус", Vector3(-0.38, 0, -0.23), Vector3(0.38, 0.41, 0.23), wood, 1.0)
			Plot.add_wall_box(root, "Крышка", Vector3(-0.40, 0.41, -0.24), Vector3(0.40, 0.47, 0.24), top, 1.0)
		return
	var metal := Plot.wall_finish(Color("514233"), 0, 1.0)
	var glass := StandardMaterial3D.new()
	var glow := Color("ffd38c") if item.variant == 0 else Color("fff0c8")
	glass.albedo_color = glow
	glass.emission_enabled = true
	glass.emission = glow
	Plot.add_wall_box(root, "Крепление", Vector3(-0.09, -0.045, -0.09), Vector3(0.09, 0, 0.09), metal, 1.0, false)
	Plot.add_wall_box(root, "Подвес", Vector3(-0.019, -0.40, -0.019), Vector3(0.019, -0.04, 0.019), metal, 1.0, false)
	var width := 0.18 if item.variant == 0 else 0.26
	Plot.add_wall_box(root, "Плафон", Vector3(-width, -0.53, -width), Vector3(width, -0.39, width), metal, 1.0, false)
	Plot.add_wall_box(root, "Стекло", Vector3(-0.11, -0.59, -0.11), Vector3(0.11, -0.53, 0.11), glass, 1.0, false)
	var light := OmniLight3D.new()
	light.name = "Свет"
	light.position.y = -0.67
	light.light_color = glow
	light.light_energy = 0.95
	light.omni_range = 4.1
	light.set_meta(&"ember_keep_light_settings", true)
	root.add_child(light)
