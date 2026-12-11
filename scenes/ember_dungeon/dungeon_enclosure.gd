extends Node3D
## The architectural shell follows the walkable footprint. It does not own collision.

const CUT_HEIGHT := 0.76
const WALL_THICKNESS := 0.62
const CORRIDOR_HEIGHT := 2.72
const EDGES := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const SHADOWS_ONLY := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
const SOLID := GeometryInstance3D.SHADOW_CASTING_SETTING_ON

var _ceilings: Array[MeshInstance3D] = []
var _upper_walls: Array[MeshInstance3D] = []
var _wall_normals: Array[Vector3] = []
var _wall_details: Array[MeshInstance3D] = []
var _detail_normals: Array[Vector3] = []
var _heights: Dictionary = {}
var _cutaway := false
var _previous_camera: Camera3D
var _previous_position := Vector3.INF
var _previous_axis := Vector3.ZERO
var _key_lights: Array[OmniLight3D] = []
var _key_energy: Array[float] = []
var _clock := 0.0
var _sample_time := 0.0
var _sealed: Dictionary[String, Node3D] = {}
var _secret_cells: Dictionary[Vector2i, String] = {}
var _opened_secrets: Dictionary


func build(plan: Dictionary, style: int, wall: Material, trim: Material, roof: Material,
		secret_cells: Dictionary[Vector2i, String], opened_secrets: Dictionary) -> void:
	_secret_cells = secret_cells
	_opened_secrets = opened_secrets
	var cells: Dictionary = plan.floor
	for room: Dictionary in plan.rooms:
		var box: Rect2i = room.bounds
		var height := _room_height(room, style)
		for z in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				var cell := Vector2i(x, z)
				if cells.has(cell):
					_heights[cell] = height
	for cell: Vector2i in cells:
		if not _heights.has(cell):
			_heights[cell] = CORRIDOR_HEIGHT
	_roofs(roof)
	_walls(cells, wall, trim)
	for room: Dictionary in plan.rooms:
		if room.role != "secret":
			_roof_ribs(room, style, trim)
	_rock_backing(plan.rooms)


func track_flame(light: OmniLight3D) -> void:
	_key_lights.append(light)
	_key_energy.append(light.light_energy)


func track_wall_detail(mesh: MeshInstance3D, outward: Vector3) -> void:
	_wall_details.append(mesh)
	_detail_normals.append(outward)


func track_ceiling(mesh: MeshInstance3D) -> void:
	_ceilings.append(mesh)


func height_at(cell: Vector2i) -> float:
	return _heights.get(cell, CORRIDOR_HEIGHT)


func _geometry_owner(ordinary: Node3D, secret: String) -> Node3D:
	if secret.is_empty() or _opened_secrets.has(secret):
		return ordinary
	if not _sealed.has(secret):
		var branch := Node3D.new()
		branch.name = "ConcealedCache_" + secret
		branch.hide()
		add_child(branch)
		_sealed[secret] = branch
	return _sealed[secret]


func reveal_cache(id: String) -> void:
	var branch: Node3D = _sealed.get(id)
	if is_instance_valid(branch):
		branch.show()
	_sealed.erase(id)


func _process(dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var origin := camera.global_position
	var axis := camera.global_basis.z
	var rig := camera.get_parent() as OrbitCamera
	var tactical := rig != null and rig.tactical
	var high := tactical or camera.projection == Camera3D.PROJECTION_ORTHOGONAL or (origin.y > 2.50 and axis.y > 0.34)
	if high != _cutaway or camera != _previous_camera or (high and (
		origin.distance_squared_to(_previous_position) > 0.18 or axis.distance_squared_to(_previous_axis) > 0.0025)):
		_set_view(camera, high, rig)
		_previous_camera = camera
		_previous_position = origin
		_previous_axis = axis
	_clock += dt
	_sample_time += dt
	if _sample_time >= 0.06:
		_sample_time = 0.0
		for index in _key_lights.size():
			var source := _key_lights[index]
			if source.global_position.distance_squared_to(origin) > 850.0:
				continue
			var phase := _clock * 2.1 + index * 2.73
			source.light_energy = _key_energy[index] * (1.0 + 0.036 * sin(phase) + 0.018 * sin(phase * 2.08))


func _set_view(camera: Camera3D, high: bool, rig: OrbitCamera) -> void:
	if high != _cutaway:
		for cover in _ceilings:
			cover.cast_shadow = SHADOWS_ONLY if high else SOLID
	_cutaway = high
	var parallel := camera.projection == Camera3D.PROJECTION_ORTHOGONAL
	var origin := camera.global_position
	var axis := camera.global_basis.z
	var focus := rig.target if rig != null and rig.tactical else origin - axis * (origin.y / maxf(0.01, axis.y))
	var view_ray_origin := focus + axis * (origin - focus).dot(axis) if parallel else origin
	for index in _upper_walls.size():
		var wall := _upper_walls[index]
		var facing := axis if parallel else (origin - wall.global_position).normalized()
		var threshold := 0.025 if wall.cast_shadow == SHADOWS_ONLY else 0.10
		var cut := high and facing.dot(_wall_normals[index]) > threshold
		if high and not cut:
			var bounds := wall.global_transform * wall.get_aabb()
			cut = bounds.grow(0.09 if wall.cast_shadow == SHADOWS_ONLY else 0.0).intersects_segment(view_ray_origin, focus) != null
		var state := SHADOWS_ONLY if cut else SOLID
		if wall.cast_shadow != state:
			wall.cast_shadow = state
	for index in _wall_details.size():
		var detail := _wall_details[index]
		var facing := axis if parallel else (origin - detail.global_position).normalized()
		var threshold := 0.10 if detail.visible else 0.025
		detail.visible = not high or facing.dot(_detail_normals[index]) <= threshold


func _room_height(room: Dictionary, style: int) -> float:
	var box: Rect2i = room.bounds
	if style == 2:
		return 5.85 if room.role in ["hard", "exit"] or box.get_area() >= 95 else 4.70
	if style == 1:
		return 4.55 if (room.pool as Rect2i).has_area() else 3.95
	return 4.90 if room.role == "hard" or box.get_area() >= 125 else 3.65


func _roofs(material: Material) -> void:
	var cells := _heights.duplicate()
	var geometry := Node3D.new()
	geometry.name = "Ceilings"
	add_child(geometry)
	for start: Vector2i in _heights:
		if not cells.has(start):
			continue
		var height: float = cells[start]
		var secret := _secret_cells.get(start, "") as String
		var width := 1
		while cells.get(start + Vector2i(width, 0), -1.0) == height and _secret_cells.get(start + Vector2i(width, 0), "") == secret:
			width += 1
		var depth := 1
		while _covered_row(cells, start + Vector2i(0, depth), height, width, secret):
			depth += 1
		for z in depth:
			for x in width:
				cells.erase(start + Vector2i(x, z))
		var center := Vector3(start.x + width * 0.5, height + 0.13, start.y + depth * 0.5)
		_ceilings.append(_box(_geometry_owner(geometry, secret), center, Vector3(width + 0.045, 0.28, depth + 0.045), material))


func _covered_row(cells: Dictionary, start: Vector2i, height: float, width: int, secret: String) -> bool:
	for x in width:
		var cell := start + Vector2i(x, 0)
		if cells.get(cell, -1.0) != height or _secret_cells.get(cell, "") != secret:
			return false
	return true


func _rock_backing(rooms: Array) -> void:
	# The high camera sees a black section behind the exposed architecture.
	# A local matte mesh also covers frames rendered with the viewport clear color.
	var bounds: Rect2i = rooms[0].bounds
	for room: Dictionary in rooms:
		bounds = bounds.merge(room.bounds)
	var surface := PlaneMesh.new()
	surface.size = Vector2(bounds.size) + Vector2(280, 280)
	var rock := MeshInstance3D.new()
	var center := bounds.get_center()
	rock.name = "RockSection"
	rock.mesh = surface
	rock.material_override = _rock_material()
	rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rock.position = Vector3(center.x, -0.55, center.y)
	add_child(rock)


func _rock_material() -> StandardMaterial3D:
	var matte := StandardMaterial3D.new()
	matte.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matte.albedo_color = Color.BLACK
	return matte


func _walls(cells: Dictionary, material: Material, trim: Material) -> void:
	var geometry := Node3D.new()
	geometry.name = "Walls"
	add_child(geometry)
	for outward: Vector2i in EDGES:
		var tangent := Vector2i(absi(outward.y), absi(outward.x))
		var rows := {}
		for cell: Vector2i in cells:
			var height: float = _heights[cell]
			var adjacent: float = _heights.get(cell + outward, 0.0)
			if adjacent < height:
				rows[cell] = Vector2(adjacent, height)
		for cell: Vector2i in rows:
			var band: Vector2 = rows[cell]
			var secret := _secret_cells.get(cell, "") as String
			if rows.get(cell - tangent) == band and _secret_cells.get(cell - tangent, "") == secret:
				continue
			var span := 1
			while rows.get(cell + tangent * span) == band and _secret_cells.get(cell + tangent * span, "") == secret:
				span += 1
			_wall_run(_geometry_owner(geometry, secret), cell, outward, tangent, span, band, material, trim)


func _wall_run(parent: Node3D, cell: Vector2i, outward: Vector2i, tangent: Vector2i,
		span: int, band: Vector2, material: Material, trim: Material) -> void:
	var normal := Vector3(outward.x, 0, outward.y)
	var axis := Vector3(tangent.x, 0, tangent.y)
	var exterior := band.x == 0.0
	var thickness := WALL_THICKNESS if exterior else 0.22
	var at := Vector3(cell.x + 0.5, 0, cell.y + 0.5)
	at += axis * (span - 1) * 0.5 + normal * (0.50 + (thickness * 0.5 if exterior else 0.0))
	var width := float(span) + (0.05 if exterior else 0.012)
	var footprint := axis * width + normal.abs() * thickness
	var base := CUT_HEIGHT if exterior else band.x
	var cap := band.y + 0.12
	var wall := _box(parent, at + Vector3.UP * ((cap + base) * 0.5),
		Vector3(footprint.x, cap - base + 0.016, footprint.z), material)
	_upper_walls.append(wall)
	_wall_normals.append(normal)
	if exterior:
		_box(parent, at + Vector3.UP * CUT_HEIGHT * 0.5,
			Vector3(footprint.x, CUT_HEIGHT, footprint.z), material)
		_box(parent, at + Vector3.UP * 0.095 + normal * -0.02,
			Vector3(footprint.x + 0.05, 0.19, footprint.z + 0.05), trim)


func _roof_ribs(room: Dictionary, style: int, material: Material) -> void:
	var box: Rect2i = room.bounds
	var height := _room_height(room, style)
	var along_x := box.size.x >= box.size.y
	var run := box.size.x if along_x else box.size.y
	var across := box.size.y if along_x else box.size.x
	var base := Vector3(box.position.x + box.size.x * 0.5, height - 0.17, box.position.y + box.size.y * 0.5)
	var beam := 0.48 if style == 2 else 0.27
	for offset in range(3, run - 2, 4):
		var at := base
		if along_x:
			at.x = box.position.x + offset
		else:
			at.z = box.position.y + offset
		var bottom_y := height - 0.34
		var a := Vector2i(floori(at.x), floori(at.z))
		if _heights.get(a) != height:
			continue
		var tangent := Vector2i.DOWN if along_x else Vector2i.RIGHT
		var before := a
		var after := a
		while _heights.get(before - tangent) == height:
			before -= tangent
		while _heights.get(after + tangent) == height:
			after += tangent
		var center := Vector2(before + after) * 0.5 + Vector2(0.5, 0.5)
		var span := minf(across + 0.2, Vector2(after - before).length() + 1.10)
		var size := Vector3(beam, 0.37, span) if along_x else Vector3(span, 0.37, beam)
		_ceilings.append(_box(self, Vector3(at.x if along_x else center.x, bottom_y + 0.17,
			center.y if along_x else at.z), size, material))


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = box
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance
