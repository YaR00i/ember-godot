@tool
extends Path3D
## A visual surface following the same authoring curve and native Terrain3D floor.

const Math := preload("res://scripts/prototypes/ember_terrain_plan_math.gd")
const ShaderCode := preload("res://world_look/meadow/ember_dirt_road.gdshader")
const Earth := preload("res://world_look/meadow/lane_compacted_earth.res")
const Gravel := preload("res://world_look/meadow/meadow_pebble_soil.res")
const TRACK_GROUP := &"ember_dirt_road"
const STRIDE_M := 0.17
const TERRAIN_CLEARANCE := 0.071

@export var terrain_path := NodePath("../../Terrain3D")
@export_range(0.7, 3.0, 0.01) var half_width_m := 1.94:
	set(value):
		half_width_m = value
		_queue_rebuild()
@export_range(0.0, 1.5, 0.01) var wheel_offset_m := 0.94:
	set(value):
		wheel_offset_m = value
		_queue_rebuild()

var _terrain: Terrain3D
var _surface: MeshInstance3D
var _timer: Timer
var _footprint := Rect2()
var _line: Curve2D


func _ready() -> void:
	add_to_group(TRACK_GROUP)
	_surface = MeshInstance3D.new()
	_surface.name = "Полотно"
	_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_surface, false, Node.INTERNAL_MODE_BACK)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = 0.15
	add_child(_timer, false, Node.INTERNAL_MODE_BACK)
	_timer.timeout.connect(rebuild_surface)
	curve_changed.connect(_queue_rebuild)
	set_notify_transform(true)
	_bind.call_deferred()


func _bind() -> void:
	_terrain = get_node_or_null(terrain_path) as Terrain3D
	if _terrain == null: return
	if Engine.is_editor_hint():
		_terrain.data.maps_edited.connect(_terrain_edited)
	rebuild_surface()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_queue_rebuild()


func _queue_rebuild() -> void:
	if is_instance_valid(_timer) and _timer.is_inside_tree():
		_timer.start()


func _terrain_edited(bounds: AABB) -> void:
	var area := Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))
	if _footprint.intersects(area):
		_queue_rebuild()


static func make_curve(points: PackedVector2Array) -> Curve2D:
	var line := Math.road_curve({"points_m": points})
	line.bake_interval = 0.125
	return line


static func make_path(terrain: Terrain3D, world: PackedVector2Array, parent: Node3D,
		half_width: float, wheel_offset: float) -> Path3D:
	var node := new()
	node.name = "Грунтовая дорога"
	node.half_width_m = half_width
	node.wheel_offset_m = wheel_offset
	var line := make_curve(world)
	var path := Curve3D.new()
	path.bake_interval = line.bake_interval
	var local_basis := parent.global_transform.basis.inverse()
	for index in line.point_count:
		var point := line.get_point_position(index)
		var at := Vector3(point.x, 0.0, point.y)
		var height := terrain.data.get_surface_height(at)
		at.y = height if is_finite(height) else 0.0
		var incoming := line.get_point_in(index)
		var outgoing := line.get_point_out(index)
		path.add_point(parent.to_local(at), local_basis * Vector3(incoming.x, 0.0, incoming.y),
			local_basis * Vector3(outgoing.x, 0.0, outgoing.y))
	node.curve = path
	return node


func _horizontal_curve() -> Curve2D:
	var line := Curve2D.new()
	line.bake_interval = 0.125
	if curve == null: return line
	for index in curve.point_count:
		var at := to_global(curve.get_point_position(index))
		var incoming := global_basis * curve.get_point_in(index)
		var outgoing := global_basis * curve.get_point_out(index)
		line.add_point(Vector2(at.x, at.z), Vector2(incoming.x, incoming.z), Vector2(outgoing.x, outgoing.z))
	return line


func covers_track(terrain: Terrain3D, at: Vector3) -> bool:
	if terrain != _terrain or _line == null or not is_visible_in_tree(): return false
	var point := Vector2(at.x, at.z)
	if not _footprint.has_point(point): return false
	var station := _line.get_closest_offset(point)
	if station < 0.35 or station > _line.get_baked_length() - 0.9: return false
	var frame := Math.road_frame(_line, station)
	var side := absf(frame.x.dot(point - frame.origin))
	return absf(side - wheel_offset_m) < minf(0.47, half_width_m * 0.44)


func rebuild_surface() -> void:
	if not is_instance_valid(_terrain) or _terrain.data == null: return
	var line := _horizontal_curve()
	_line = line
	var length := line.get_baked_length()
	if length < 1.0:
		_surface.mesh = null
		_footprint = Rect2()
		return
	var rows := ceili(length / STRIDE_M)
	var columns := maxi(2, ceili(half_width_m * 2.0 / STRIDE_M))
	var stride := columns + 1
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var valid := PackedByteArray()
	valid.resize((rows + 1) * stride)
	_footprint = Rect2(line.get_point_position(0), Vector2.ZERO)
	for row in rows + 1:
		var station := length * row / rows
		var frame := Math.road_frame(line, station)
		_footprint = _footprint.expand(frame.origin)
		for col in stride:
			var side := lerpf(-half_width_m, half_width_m, float(col) / columns)
			var point := frame.origin + frame.x * side
			var at := Vector3(point.x, 0.0, point.y)
			var bed := _terrain.data.get_surface_height(at)
			var grounded := is_finite(bed)
			valid[row * stride + col] = int(grounded)
			var normal := _terrain.data.get_normal(at) if grounded else Vector3.UP
			at.y = bed + TERRAIN_CLEARANCE if grounded else 0.0
			mesh.set_uv(Vector2(side, station))
			mesh.set_normal((global_basis.transposed() * normal).normalized() if normal.is_finite() else Vector3.UP)
			mesh.add_vertex(to_local(at))
	for row in rows:
		for col in columns:
			var a := row * stride + col
			if valid[a] and valid[a + 1] and valid[a + stride] and valid[a + stride + 1]:
				for index in [a, a + 1, a + stride, a + 1, a + stride + 1, a + stride]:
					mesh.add_index(index)
	_footprint = _footprint.grow(half_width_m)
	_surface.mesh = mesh.commit()
	var material := _surface.material_override as ShaderMaterial
	if material == null:
		material = ShaderMaterial.new()
		material.shader = ShaderCode
		material.set_shader_parameter("earth_texture", Earth)
		material.set_shader_parameter("gravel_texture", Gravel)
		_surface.material_override = material
	material.set_shader_parameter("road_length", length)
	material.set_shader_parameter("half_width", half_width_m)
	material.set_shader_parameter("wheel_offset", wheel_offset_m)
