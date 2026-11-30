@tool
extends Node3D
## Surface input for the existing projected cover patches and their shared budget.
const Detail = preload("res://scripts/ember_detail_scatter.gd")
const Policy = preload("res://scripts/prototypes/ember_world_detail_policy.gd")
const Preparation = preload("res://scripts/ember_detail_preparation.gd")
const LeafCover = preload("res://scripts/ember_ground_leaf_cover.gd")
const NativeWater = preload("res://addons/ember_import/ember_native_watercourse.gd")

var terrain: Terrain3D
var detail_policy := Policy.new()
var _revision := 0
var _full_revision := 0
var _edited_tiles := {}
var _edited_area := Rect2()
var _height_changed := false
var _update_queued := false
var _anchor_frame := -1
var _water_frame := -1
var _clipmap := {}
var _connected_water: Node
var _preparation: RefCounted


func _ready() -> void:
	terrain.render_layers |= LeafCover.GROUND_LAYER
	if not terrain.data.height_maps_changed.is_connected(_height_maps_changed):
		terrain.data.height_maps_changed.connect(_height_maps_changed)
		terrain.data.maps_edited.connect(_maps_edited)
	_preparation = Preparation.for_projection(self)


func _process(_delta: float) -> void:
	var started := Time.get_ticks_usec()
	_update_anchor()
	_preparation.begin_ground()
	_preparation.poll_sleeping()
	_preparation.finish_ground(started)


func _exit_tree() -> void:
	request_ready()
	Preparation.release_projection(self)
	_preparation = null
	if is_instance_valid(terrain) and terrain.data != null and terrain.data.height_maps_changed.is_connected(_height_maps_changed):
		terrain.data.height_maps_changed.disconnect(_height_maps_changed)
		terrain.data.maps_edited.disconnect(_maps_edited)


func floor_surface_sample(point: Vector3) -> Dictionary:
	var height := terrain.data.get_surface_height(point)
	if not is_finite(height): return {"solid": false}
	point.y = height
	return {"solid": true, "position": point}


func water_surface_sample(point: Vector3, floor_height := NAN) -> Dictionary:
	if _water_frame != Engine.get_process_frames():
		_water_frame = Engine.get_process_frames()
		_clipmap = NativeWater.clipmap_surface(terrain)
		_connected_water = null
		for controller in get_tree().get_nodes_in_group(&"ember_terrain_water"):
			if controller.map == get_parent():
				_connected_water = controller
				break
	if is_nan(floor_height): floor_height = terrain.data.get_surface_height(point)
	var height := NativeWater.clipmap_surface_at(_clipmap, point, floor_height)
	if is_instance_valid(_connected_water):
		var connected: float = _connected_water.flow.top_surface_at(point, floor_height)
		if is_finite(connected): height = maxf(height, connected) if is_finite(height) else connected
	if not is_finite(height): return {"wet": false}
	point.y = height
	return {"wet": true, "position": point}


func column_revision() -> int:
	return _revision


func paint_signature(area: Rect2) -> Array:
	var result := [_full_revision]
	var tiles := _tiles(area.grow(terrain.vertex_spacing * 2.0))
	for z in range(tiles.position.y, tiles.end.y):
		for x in range(tiles.position.x, tiles.end.x):
			result.append(_edited_tiles.get(Vector2i(x, z), 0))
	return result


func _tiles(area: Rect2) -> Rect2i:
	var span: float = Detail.PATCH_M * get_parent().imported_tile_size
	var low := Vector2i((area.position / span).floor())
	return Rect2i(low, Vector2i((area.end / span).floor()) - low + Vector2i.ONE)


func _height_maps_changed() -> void:
	_height_changed = true
	_queue_revision()


func _maps_edited(area: AABB) -> void:
	var bounds := Rect2(Vector2(area.position.x, area.position.z), Vector2(area.size.x, area.size.z))
	if bounds.has_area(): _edited_area = _edited_area.merge(bounds) if _edited_area.has_area() else bounds
	_queue_revision()


func _queue_revision() -> void:
	if _update_queued: return
	_update_queued = true
	_update_revision.call_deferred()


func _update_revision() -> void:
	_update_queued = false
	if _height_changed:
		_revision += 1
		if _edited_area.has_area():
			var tiles := _tiles(_edited_area)
			for z in range(tiles.position.y, tiles.end.y):
				for x in range(tiles.position.x, tiles.end.x):
					_edited_tiles[Vector2i(x, z)] = _revision
		else:
			_full_revision = _revision
			_edited_tiles.clear()
	_height_changed = false
	_edited_area = Rect2()


func _update_anchor() -> void:
	if _anchor_frame == Engine.get_process_frames(): return
	_anchor_frame = Engine.get_process_frames()
	var camera := get_viewport().get_camera_3d()
	if Engine.is_editor_hint():
		var editor := Engine.get_singleton("EditorInterface")
		var viewport := editor.call("get_editor_viewport_3d", 0) as SubViewport if editor != null else null
		if viewport != null: camera = viewport.get_camera_3d()
	if not is_instance_valid(camera): return
	var focus := camera.global_position
	if camera.get_parent() is EmberFollowCamera and is_instance_valid(camera.get_parent().target):
		focus = camera.get_parent().target.global_position
	elif Engine.is_editor_hint() and camera.global_basis.z.y > 0.05:
		var distance := (focus.y - terrain.data.get_surface_height(focus)) / camera.global_basis.z.y
		if is_finite(distance):
			focus -= camera.global_basis.z * maxf(distance, 0.0)
	detail_policy.cells_per_m = get_parent().imported_tile_size
	detail_policy.anchor = Vector2(focus.x, focus.z)


func editor_detail_active() -> bool:
	_update_anchor()
	return true


func detail_world_anchor() -> Vector3:
	_update_anchor()
	return Vector3(detail_policy.anchor.x, 0.0, detail_policy.anchor.y)


func detail_area_resident(area: Rect2, retained: bool) -> bool:
	_update_anchor()
	return detail_policy.detail_resident(area, retained)


func detail_area_ready(_area: Rect2) -> bool:
	return is_instance_valid(terrain) and terrain.data != null


func detail_preparation_band(area: Rect2) -> int:
	_update_anchor()
	return detail_policy.preparation_band(area)
