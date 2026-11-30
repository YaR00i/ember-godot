class_name EmberCutawayVolume
extends Area3D
## Reveal a house when the player enters its authored floor area.

signal reveal_changed(revealed: bool)

const FADE_SECONDS := 0.22
const FloorView := preload("res://scripts/ember_basement_view.gd")
const InteriorCamera := preload("res://scripts/ember_interior_camera.gd")
const CONNECTED_BRANCH := InteriorCamera.CONNECTED_BRANCH

@export_node_path("MeshInstance3D") var roof_path: NodePath
@export var ceiling_paths: Array[NodePath] = []
@export var connected_cover_paths: Array[NodePath] = []
@export var connected_entry_outlines: Array[PackedVector2Array] = []
@export var upper_storey_y := 0.0
@export var interior_camera_distance := 0.0
@export_range(0.1, 1.4, 0.01) var interior_camera_polar := 0.38
@export var isolate_exterior := true
## Show nearby street through usable exterior openings when occupied above ground.
@export var exterior_glimpses := true
@export var character_wall_cutout := false
## With isolation, the player can switch between this and the character cutout with V.
@export var sims_wall_view := true

var volume_id := ""
var _roof: MeshInstance3D
var _revealed := false
var _fade: Tween
var _upper_parts: Array[Node3D] = []
var _story_player: EmberPlayer
var _authored_house := false
var _player_inside := false
var _interior_camera: InteriorCamera
var _authored_cover: Dictionary[GeometryInstance3D, GeometryInstance3D.ShadowCastingSetting] = {}


func setup(section: Dictionary, material: Material) -> void:
	volume_id = str(section.get("id", ""))
	name = "Cutaway_%s" % (volume_id if not volume_id.is_empty() else "Interior")
	position = section.get("origin", Vector3.ZERO)
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	monitorable = false
	_roof = MeshInstance3D.new()
	_roof.name = "Roof"
	_roof.mesh = section.get("mesh") as ArrayMesh
	_roof.material_override = material
	_roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_roof)
	var shape_node := CollisionShape3D.new()
	shape_node.name = "InteriorShape"
	var shape := BoxShape3D.new()
	shape.size = section.get("area_size", Vector3.ONE)
	shape_node.shape = shape
	shape_node.position = section.get("area_position", Vector3.ZERO)
	add_child(shape_node)


func _ready() -> void:
	if not roof_path.is_empty():
		_roof = get_node_or_null(roof_path) as MeshInstance3D
		for path in [roof_path] + ceiling_paths + connected_cover_paths:
			var part := get_node_or_null(path) as GeometryInstance3D
			if part != null and part.visible: _authored_cover[part] = part.cast_shadow
	elif not is_instance_valid(_roof):
		_roof = get_node_or_null("Roof") as MeshInstance3D
	if upper_storey_y > 0.0:
		var house := get_parent()
		var rooms := house.get_node_or_null("Комнаты") as Node3D
		if rooms != null: _upper_parts = FloorView.upper_parts(rooms, upper_storey_y - 0.01)
		for child in house.get_children():
			if child is Node3D and child.name != &"PlotRoof" and int(child.get_meta(&"_ember_construction_level", 0)) > 0:
				_upper_parts.append(child)
		_upper_parts = _upper_parts.filter(func(part: Node3D): return part.visible and not part.has_meta(FloorView.GALLERY_DECK_META))
	_authored_house = not roof_path.is_empty() and get_parent().has_node("Комнаты")
	var reveal_walls := character_wall_cutout or _authored_house
	if _authored_house: _extend_to_basement(get_parent().get_node("Комнаты"))
	if interior_camera_distance > 0.0 or reveal_walls:
		_interior_camera = InteriorCamera.new()
		_interior_camera.setup(self, _authored_house and isolate_exterior, reveal_walls, upper_storey_y, exterior_glimpses)
		_interior_camera.set_wall_view(_authored_house and isolate_exterior and sims_wall_view)
	set_process(false)
	set_process_unhandled_key_input(false)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _extend_to_basement(rooms: Node3D) -> void:
	if not rooms.has_meta(FloorView.FLOOR_META): return
	var floor_y: float = rooms.get_meta(FloorView.FLOOR_META)
	var lowest := to_local(rooms.to_global(Vector3.UP * floor_y)).y - 0.12
	for sensor in get_children():
		if sensor.has_meta(CONNECTED_BRANCH): continue
		var half_height := 0.0
		if sensor is CollisionPolygon3D: half_height = sensor.depth * 0.5
		elif sensor is CollisionShape3D and sensor.shape is BoxShape3D: half_height = sensor.shape.size.y * 0.5
		if half_height <= 0.0: continue
		var extension: float = sensor.position.y - half_height - lowest
		if extension <= 0.0: continue
		sensor.position.y -= extension * 0.5
		if sensor is CollisionPolygon3D:
			sensor.depth += extension
		else:
			var box := sensor.shape.duplicate() as BoxShape3D
			box.size.y += extension
			sensor.shape = box


func set_revealed(revealed: bool, immediate := false) -> void:
	if not is_instance_valid(_roof): return
	if _revealed == revealed and not immediate:
		return
	_revealed = revealed
	if not roof_path.is_empty():
		if revealed: _collect_roof_assembly()
		for part in _authored_cover:
			if not is_instance_valid(part): continue
			var original: GeometryInstance3D.ShadowCastingSetting = _authored_cover[part]
			if original == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				part.visible = not revealed
			else:
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if revealed else original
		reveal_changed.emit(revealed)
		return
	if is_instance_valid(_fade):
		_fade.kill()
	var target := 1.0 if revealed else 0.0
	if immediate or not is_inside_tree():
		_roof.transparency = target
	else:
		_fade = create_tween()
		_fade.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_fade.tween_property(_roof, "transparency", target, FADE_SECONDS)
	reveal_changed.emit(revealed)


func _collect_roof_assembly() -> void:
	var assembly := get_parent().get_node_or_null("PlotRoof")
	if assembly == null or not assembly.is_ancestor_of(_roof): return
	# The runtime can generate trim after the house and its trigger enter the tree.
	for part: GeometryInstance3D in assembly.find_children("*", "GeometryInstance3D", true, false):
		if part.visible and not _authored_cover.has(part):
			_authored_cover[part] = part.cast_shadow


func is_revealed() -> bool:
	return _revealed


func roof() -> MeshInstance3D:
	return _roof


func _on_body_entered(body: Node3D) -> void:
	if body is EmberPlayer:
		_story_player = body
		set_process(true)
		_update_player_inside()


func _on_body_exited(body: Node3D) -> void:
	if body == _story_player:
		_set_player_inside(false)
		_story_player = null
		set_process(false)


func _update_player_inside() -> void:
	# The capsule may touch the Area3D from outside the doorway.
	var inside := not _authored_house or _interior_camera.contains_point(_story_player.global_position)
	_set_player_inside(inside)


func _set_player_inside(inside: bool) -> void:
	var reveal := inside
	if inside and _authored_house and is_instance_valid(_story_player.camera_rig):
		reveal = not _story_player.camera_rig.is_close_follow_view()
	set_revealed(reveal)
	if _player_inside == inside: return
	_player_inside = inside
	set_process_unhandled_key_input(inside and _authored_house and isolate_exterior)
	if inside:
		if not isolate_exterior and not _upper_parts.is_empty(): _update_storey()
		if _interior_camera != null:
			_interior_camera.enter(_story_player, interior_camera_distance, interior_camera_polar)
	else:
		if _interior_camera != null: _interior_camera.leave()
		for part in _upper_parts: part.show()


func _exit_tree() -> void:
	if _interior_camera != null: _interior_camera.leave(true)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_V:
		sims_wall_view = not sims_wall_view
		_interior_camera.set_wall_view(sims_wall_view)
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not is_instance_valid(_story_player): return
	_update_player_inside()
	if not _player_inside: return
	if not isolate_exterior and not _upper_parts.is_empty(): _update_storey()
	if _interior_camera != null: _interior_camera.update()


func _update_storey() -> void:
	var house := get_parent() as Node3D
	var y := house.to_local(_story_player.global_position).y
	var was_shown := _upper_parts[0].visible
	var show_floor := y >= upper_storey_y - (0.34 if was_shown else 0.17)
	for part in _upper_parts:
		if part.visible != show_floor: part.visible = show_floor
