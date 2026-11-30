extends Node3D
## Floor data shared by attached houses and existing standalone cellars.

const FLOOR_META := &"_ember_room_lowest_floor_y"
const GALLERY_DECK_META := &"_ember_gallery_deck"
const HALL_ROOM_META := &"_ember_double_height_hall"
const BRANCH_PATH := NodePath("Props/Комнаты")

var _standalone_view: RefCounted
var _underground := false


static func upper_parts(branch: Node3D, floor_y := -0.01) -> Array[Node3D]:
	var parts: Array[Node3D] = []
	var levels := part_elevations(branch)
	for node: Node3D in levels:
		if levels[node] > floor_y + 0.001: parts.append(node)
	return parts


static func part_elevations(branch: Node3D) -> Dictionary[Node3D, float]:
	var levels: Dictionary[Node3D, float] = {}
	var exit := branch.get_parent().get_node_or_null("Exit") as Node3D
	if exit != null: levels[exit] = 0.0
	for piece: Node3D in branch.get_children():
		if piece.name == &"Стены":
			for wall: Node3D in piece.get_children(): levels[wall] = wall.position.y
			continue
		levels[piece] = piece.position.y
		var guard := piece.get_node_or_null("ОграждениеПроёма") as Node3D
		if guard != null: levels[guard] = piece.position.y + guard.position.y
	return levels


static func contains_underground(rooms: Node3D, world: Vector3) -> bool:
	var local := rooms.to_local(world)
	if local.y > -0.14 or local.y < float(rooms.get_meta(FLOOR_META, 0.0)) - 0.30: return false
	var point := Vector2(local.x, local.z)
	for room: Dictionary in rooms.get_meta(&"_ember_room_plan", []):
		if int(room.get("level", 0)) >= 0: continue
		var outline: PackedVector2Array = room.get("points", PackedVector2Array())
		if outline.size() > 2:
			if Geometry2D.is_point_in_polygon(point, outline): return true
		elif Rect2(room.get("bounds", Rect2i())).has_point(point):
			return true
	return false


func _ready() -> void:
	set_process(get_parent().get_node_or_null("ВнутриДома") == null)


func _process(_delta: float) -> void:
	var rig := get_tree().get_first_node_in_group("ember_follow_camera") as EmberFollowCamera
	if rig == null or not rig.target is EmberPlayer: return
	var inside := contains_underground(self, rig.target.global_position)
	if inside != _underground:
		_underground = inside
		if inside:
			if _standalone_view == null:
				# The camera uses the floor helpers above.
				_standalone_view = load("res://scripts/ember_interior_camera.gd").new()
				_standalone_view.setup_standalone(self)
			_standalone_view.enter(rig.target, 0.0, 0.38)
		else:
			_standalone_view.leave()
	elif inside:
		_standalone_view.update()


func _exit_tree() -> void:
	if _standalone_view != null: _standalone_view.leave(true)
