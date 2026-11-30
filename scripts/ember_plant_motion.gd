extends Node3D
## Local, height-aware vegetation displacement shared by all reactive plant materials.
const ACTOR_GROUP := &"ember_vegetation_actor"
const FIELD_GROUP := &"ember_vegetation_motion"
const FIELD_TEXTURE := &"ember_plant_motion_field"
const FIELD_AREA := &"ember_plant_motion_area"
const SIZE := 96
const CELL_M := 0.25
const INTERVAL := 1.0 / 30.0
const MAX_ACTORS := 12
const MAX_MARKS := 32

class Mark:
	var position: Vector3
	var direction: Vector2
	var radius: float
	var strength: float
	var until: float
	var lifetime: float

var unit := 1.0
var _actors: Dictionary[Node3D, float] = {}
var _trail_positions: Dictionary[Node3D, Vector3] = {}
var _marks: Array[Mark] = []
var _image: Image
var _texture: ImageTexture
var _scene: Node
var _observer: Node3D
var _corner := Vector2.ZERO
var _level := 0.0
var _time := 0.0
var _elapsed := 0.0
static var _active: Node3D


func _ready() -> void:
	_scene = get_parent().get_parent()
	if _scene == null:
		set_physics_process(false)
		return
	add_to_group(FIELD_GROUP)
	process_physics_priority = 100
	for body in _scene.find_children("*", "CharacterBody3D", true, false):
		_register(body)
	for actor in get_tree().get_nodes_in_group(ACTOR_GROUP):
		_register(actor)
	get_tree().node_added.connect(_register)
	get_tree().node_removed.connect(_forget)


func _exit_tree() -> void:
	if _active == self:
		RenderingServer.global_shader_parameter_set(FIELD_AREA, Vector4.ZERO)
		RenderingServer.global_shader_parameter_set(FIELD_TEXTURE, null)
		_active = null


func _register(node: Node) -> void:
	if _scene.is_ancestor_of(node) and (node is CharacterBody3D or (node is Node3D and node.is_in_group(ACTOR_GROUP))):
		_actors[node as Node3D] = 0.0


func _forget(node: Node) -> void:
	if node is Node3D and _actors.erase(node):
		_trail_positions.erase(node)


static func impulse(source: Node3D, point: Vector3, direction: Vector3, radius_m: float = 1.18) -> void:
	if not source.is_inside_tree(): return
	for field in source.get_tree().get_nodes_in_group(FIELD_GROUP):
		if field._scene.is_ancestor_of(source):
			field._add_mark(point, Vector2(direction.x, direction.z).normalized(), radius_m, 1.55, 0.80)
			return


func _add_mark(point: Vector3, direction: Vector2, radius_m: float, strength: float, lifetime: float) -> void:
	var mark := Mark.new()
	mark.position = point
	mark.direction = direction
	mark.radius = radius_m
	mark.strength = strength
	mark.lifetime = lifetime
	mark.until = _time + lifetime
	if _marks.size() >= MAX_MARKS: _marks.pop_front()
	_marks.append(mark)


func _physics_process(delta: float) -> void:
	_time += delta
	_elapsed += delta
	if _elapsed < INTERVAL: return
	_elapsed = fmod(_elapsed, INTERVAL)
	if not is_instance_valid(_observer):
		_observer = _scene.get_node_or_null("Player") as Node3D
	if not is_instance_valid(_observer): return
	var center := _observer.global_position
	var cell := CELL_M * unit
	_corner = (Vector2(center.x, center.z) / cell).floor() * cell - Vector2.ONE * cell * (SIZE * 0.5)
	_level = center.y
	if _image == null:
		_image = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBAH)
		_texture = ImageTexture.create_from_image(_image)
	_image.fill(Color(0, 0, 0, 0))
	_stamp_actors(center)
	for index in range(_marks.size() - 1, -1, -1):
		var mark := _marks[index]
		if mark.until <= _time:
			_marks.remove_at(index)
			continue
		var fade := smoothstep(0.0, 0.85, (mark.until - _time) / mark.lifetime)
		_stamp(mark.position, mark.direction, mark.radius, mark.strength * fade)
	_texture.update(_image)
	if _active != self:
		_active = self
		RenderingServer.global_shader_parameter_set(FIELD_TEXTURE, _texture)
	RenderingServer.global_shader_parameter_set(FIELD_AREA, Vector4(_corner.x, _level, _corner.y, 1.0 / (SIZE * cell)))


func _stamp_actors(center: Vector3) -> void:
	var nearest: Array[Node3D] = []
	for body in _actors:
		if not body.is_visible_in_tree() or (body is CharacterBody3D and (body.collision_layer | body.collision_mask) == 0):
			_trail_positions.erase(body)
			continue
		var offset := (body.global_position - center) / unit
		if absf(offset.y) > 3.0 or maxf(absf(offset.x), absf(offset.z)) >= SIZE * CELL_M * 0.5:
			_trail_positions.erase(body)
			continue
		nearest.append(body)
	if nearest.size() > MAX_ACTORS:
		nearest.sort_custom(func(a: Node3D, b: Node3D): return a.global_position.distance_squared_to(center) < b.global_position.distance_squared_to(center))
		nearest.resize(MAX_ACTORS)
	for body in nearest:
		var point := body.global_position
		var prior: Vector3 = _trail_positions.get(body, point)
		var movement := Vector2(point.x - prior.x, point.z - prior.z) / unit
		var radius := _actors[body]
		if radius <= 0.0:
			radius = _contact_radius(body)
			if radius <= 0.0: continue
			_actors[body] = radius
		var direction := movement.normalized()
		if movement.length_squared() >= 0.20 * 0.20:
			if movement.length_squared() < 1.7 * 1.7 and absf(point.y - prior.y) < 0.48 * unit:
				_add_mark(prior, direction, radius, 0.88, 0.62)
			_trail_positions[body] = point
		elif not _trail_positions.has(body):
			_trail_positions[body] = point
		_stamp(point, direction, radius, 1.12)


func _contact_radius(body: Node3D) -> float:
	for child in body.get_children():
		if child is CollisionPolygon3D and not child.disabled: return 0.75
		if child is not CollisionShape3D or child.disabled or child.shape == null: continue
		var shape: Shape3D = child.shape
		var rim := 0.0
		if shape is CapsuleShape3D or shape is CylinderShape3D or shape is SphereShape3D:
			rim = shape.radius
		elif shape is BoxShape3D:
			rim = maxf(shape.size.x, shape.size.z) * 0.5
		if rim > 0.0:
			var scale_xz := maxf(child.global_basis.x.length(), child.global_basis.z.length())
			return clampf(0.44 + rim * scale_xz / unit, 0.65, 1.65)
		return 0.75
	return 0.75 if body.is_in_group(ACTOR_GROUP) else 0.0


func _stamp(point: Vector3, forward: Vector2, radius: float, strength: float) -> void:
	var level_m := (point.y - _level) / unit
	if absf(level_m) > 3.0: return
	var at := (Vector2(point.x, point.z) - _corner) / (CELL_M * unit) - Vector2.ONE * 0.5
	var radius_px := radius / CELL_M
	var low := Vector2i((at - Vector2.ONE * radius_px).ceil()).maxi(0)
	var high := Vector2i((at + Vector2.ONE * radius_px).floor()).mini(SIZE - 1)
	var inv_radius_sq := 1.0 / (radius_px * radius_px)
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var offset := Vector2(x, z) - at
			var falloff := 1.0 - offset.length_squared() * inv_radius_sq
			if falloff <= 0.0: continue
			var weight := minf(falloff * falloff * strength, 1.0)
			if _image.get_pixel(x, z).a >= weight: continue
			var push := offset.normalized() * 0.75 + forward * 0.55
			_image.set_pixel(x, z, Color(push.x * weight, push.y * weight, level_m * weight, weight))
