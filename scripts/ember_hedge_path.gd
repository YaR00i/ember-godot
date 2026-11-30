@tool
extends Path3D
## The Curve3D is authored in the scene. The foliage mesh is derived from it.

const Snap = preload("res://addons/ember_import/ember_hedge_snap.gd")
const Oak = preload("res://prefabs/voxels/vox_oak_hedge_straight.tscn")
const MAX_LENGTH := 96.0

var _visual: MeshInstance3D
var _appearance: Vector2
var _pending := false
var _terrain_data: Terrain3DData

@export_range(0.3, 3.0, 0.05, "suffix:m") var hedge_height := 19.0 / 16.0:
	set(value):
		hedge_height = value
		_queue_rebuild()
@export_range(0.3, 2.0, 0.05, "suffix:m") var hedge_spread := 14.0 / 16.0:
	set(value):
		hedge_spread = value
		_queue_rebuild()


func _enter_tree() -> void:
	if not curve_changed.is_connected(_queue_rebuild):
		curve_changed.connect(_queue_rebuild)
	set_notify_transform(Engine.is_editor_hint())
	_queue_rebuild()


func _exit_tree() -> void:
	if is_instance_valid(_terrain_data) and _terrain_data.maps_edited.is_connected(_ground_changed):
		_terrain_data.maps_edited.disconnect(_ground_changed)
	_terrain_data = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_queue_rebuild()


func _queue_rebuild() -> void:
	if _pending or not is_inside_tree(): return
	_pending = true
	_rebuild.call_deferred()


func _ground_changed(area: AABB) -> void:
	if _visual == null or _visual.mesh == null:
		_queue_rebuild()
		return
	var bounds := _visual.global_transform * _visual.get_aabb()
	if Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z).intersects(
			Rect2(area.position.x, area.position.z, area.size.x, area.size.z), true):
		_queue_rebuild()


func _rebuild() -> void:
	_pending = false
	if not is_inside_tree(): return
	if _visual == null:
		var source := Oak.instantiate() as EmberVoxelProp
		var leaves := source.get_node("Mesh") as MeshInstance3D
		_appearance = Snap.crown_settings(source, leaves.mesh)
		_visual = MeshInstance3D.new()
		_visual.name = "Foliage"
		_visual.material_override = leaves.get_active_material(0)
		_visual.layers = leaves.layers
		_visual.cast_shadow = leaves.cast_shadow
		add_child(_visual, false, Node.INTERNAL_MODE_BACK)
		source.free()
	var ancestor := get_parent()
	while ancestor != null and not ancestor is EmberMapLoader: ancestor = ancestor.get_parent()
	var map := ancestor as EmberMapLoader
	var terrain := map.authored_terrain3d as Terrain3D if map != null else null
	if _terrain_data == null and terrain != null and terrain.data != null:
		_terrain_data = terrain.data
		if Engine.is_editor_hint():
			_terrain_data.maps_edited.connect(_ground_changed)
	if Engine.is_editor_hint(): update_configuration_warnings()
	var points := _ground_path()
	_visual.mesh = Snap.Volume.connected_mesh(points, hedge_height, hedge_spread, false, false,
		curve.closed, _appearance) if points.size() >= 2 else null


func _ground_path() -> PackedVector3Array:
	if curve == null or curve.point_count < 2 or curve.get_baked_length() > MAX_LENGTH:
		return PackedVector3Array()
	var points := curve.get_baked_points()
	if _terrain_data == null: return points
	for index in points.size():
		var point := to_global(points[index])
		point.y = _terrain_data.get_surface_height(point)
		if not is_finite(point.y): return PackedVector3Array()
		points[index] = to_local(point)
	return points

func _get_configuration_warnings() -> PackedStringArray:
	if curve != null and curve.get_baked_length() > MAX_LENGTH:
		return PackedStringArray(["Длина изгороди превышает %d м. Сдвиньте точки ближе." % int(MAX_LENGTH)])
	return PackedStringArray()
