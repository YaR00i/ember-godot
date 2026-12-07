extends Node3D
## Presentation of the session's positions and loads. It contains no gameplay state.

var _rod := ImmediateMesh.new()
var _line := ImmediateMesh.new()
var _rod_material := StandardMaterial3D.new()
var _line_material := StandardMaterial3D.new()
var _grip := ImmediateMesh.new()
var _grip_material := StandardMaterial3D.new()
var _fish: Node3D
var _tail: MeshInstance3D
var _fish_look: StandardMaterial3D
var _mesh_profile := ""
var _icon_cache: Dictionary = {}
var _sound_cache: Dictionary = {}
var _sounds: AudioStreamPlayer3D
var _interface_sound: AudioStreamPlayer

signal cue_started(id: String)


func _ready() -> void:
	_rod_material.albedo_color = Color("ac774c")
	_grip_material.albedo_color = Color("51413a")
	_line_material.albedo_color = Color("d3c7a6")
	_line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for item: Array in [[_rod, _rod_material], [_line, _line_material], [_grip, _grip_material]]:
		var mesh := MeshInstance3D.new()
		mesh.mesh = item[0]
		mesh.material_override = item[1]
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesh)
	_sounds = AudioStreamPlayer3D.new()
	_sounds.unit_size = 5.5
	_sounds.max_distance = 19.0
	add_child(_sounds)
	_interface_sound = AudioStreamPlayer.new()
	add_child(_interface_sound)


func clear_rod() -> void:
	_rod.clear_surfaces()
	_grip.clear_surfaces()
	_line.clear_surfaces()


func hide_fish() -> void:
	if _fish != null: _fish.hide()


func rod_tip(grip: Vector3, direction: Vector3, length: float, flex: float, pull: Vector3) -> Vector3:
	return grip + direction * length + (Vector3.DOWN * 0.72 + pull * 0.45) * flex


func draw_tackle(grip: Vector3, direction: Vector3, length: float, flex: float, pull: Vector3,
		attachment: Vector3, hook: Vector3, slack: float, broken: float, tension: float) -> void:
	clear_rod()
	var tip := rod_tip(grip, direction, length, flex, pull)
	var bends := tip - grip - direction * length
	var points := PackedVector3Array()
	for i in 9:
		var ratio := float(i) / 8.0
		points.append(grip + direction * (ratio * length) + bends * ratio * ratio)
	_draw_tube(_rod, points, 0.018, 0.005)
	_draw_tube(_grip, PackedVector3Array([grip - direction * 0.17, grip + direction * 0.18]), 0.030, 0.027)
	if not attachment.is_finite(): return
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	_line_material.albedo_color = Color("ac9f85").lerp(Color("f8dfaa"), tension)
	var line := PackedVector3Array()
	var sag := maxf(0.0, slack)
	var end := attachment if broken <= 0.0 else tip.lerp(attachment, 0.37 * (1.0 - broken)) - Vector3.UP * broken * 0.8
	for i in 13:
		var t := float(i) / 12.0
		line.append(tip.lerp(end, t) - Vector3.UP * (4.0 * t * (1.0 - t) * sag))
	if broken <= 0.0 and hook.is_finite(): line.append(hook)
	_draw_ribbon(line, camera.global_position, lerpf(0.0040, 0.0065, smoothstep(0.35, 0.91, tension)))


func _draw_tube(mesh: ImmediateMesh, points: PackedVector3Array, wide: float, thin: float) -> void:
	const SIDES := 6
	for i in points.size() - 1:
		var forward := (points[i + 1] - points[i]).normalized()
		var right := forward.cross(Vector3.UP).normalized()
		if right.is_zero_approx(): right = Vector3.RIGHT
		var up := right.cross(forward).normalized()
		var t0 := float(i) / (points.size() - 1)
		var t1 := float(i + 1) / (points.size() - 1)
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for j in SIDES + 1:
			var angle := TAU * float(j) / SIDES
			var normal := right * cos(angle) + up * sin(angle)
			mesh.surface_set_normal(normal)
			mesh.surface_add_vertex(points[i] + normal * lerpf(wide, thin, t0))
			mesh.surface_set_normal(normal)
			mesh.surface_add_vertex(points[i + 1] + normal * lerpf(wide, thin, t1))
		mesh.surface_end()


func _draw_ribbon(points: PackedVector3Array, eye: Vector3, half_width: float) -> void:
	_line.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in points.size():
		var p := points[i]
		var along := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		var across := along.cross(eye - p).normalized() * half_width
		_line.surface_add_vertex(p - across)
		_line.surface_add_vertex(p + across)
	_line.surface_end()


func show_fish(profile: Dictionary, length: float, at: Vector3, velocity: Vector3, age: float, landed: bool) -> void:
	if _fish == null or _mesh_profile != profile.id:
		if _fish != null: _fish.queue_free()
		_fish = Node3D.new()
		_fish.name = "FishingFish"
		add_child(_fish)
		var body := MeshInstance3D.new()
		body.mesh = _fish_mesh(profile)
		_fish_look = _fish_material()
		body.material_override = _fish_look
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fish.add_child(body)
		_tail = MeshInstance3D.new()
		_tail.mesh = _tail_mesh(profile.color)
		_tail.material_override = _fish_look
		_tail.position.z = 0.32
		_tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fish.add_child(_tail)
		_mesh_profile = profile.id
	_fish.show()
	_fish_look.albedo_color = Color.WHITE if landed else Color("4c8177")
	_fish_look.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if landed else BaseMaterial3D.SHADING_MODE_UNSHADED
	length = length if landed else maxf(0.28, length)
	_fish.global_position = at
	var direction := velocity.normalized()
	if absf(direction.dot(Vector3.UP)) < 0.96 and not direction.is_zero_approx():
		_fish.global_basis = Basis.looking_at(direction).scaled(Vector3.ONE * length)
	else:
		_fish.scale = Vector3.ONE * length
	_tail.rotation.y = sin(age * (24.0 if landed else 14.0)) * (0.32 if landed else 0.49)


func _fish_mesh(profile: Dictionary) -> ArrayMesh:
	const RINGS := 9
	const SIDES := 10
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colors: Color = profile.color
	var breadth: float = profile.shape.y
	for i in RINGS - 1:
		for j in SIDES:
			for corner in [Vector2i(i, j), Vector2i(i + 1, j + 1), Vector2i(i + 1, j),
					Vector2i(i, j), Vector2i(i, j + 1), Vector2i(i + 1, j + 1)]:
				var u := float(corner.x) / (RINGS - 1)
				var angle := TAU * float(corner.y) / SIDES
				var radius := 0.08 + 0.92 * pow(sin(PI * (0.03 + u * 0.92)), 1.15)
				var light := colors.lerp(Color("353e3b"), clampf(cos(angle) * 0.67, 0.0, 0.68))
				light = light.lerp(Color("f3dbb7"), maxf(0.0, -cos(angle)) * 0.52)
				if profile.get("pattern") == "bars" and corner.x in [2, 4, 6] and cos(angle) > -0.5:
					light = light.darkened(0.43)
				elif profile.get("pattern") == "spots" and (corner.x * 17 + corner.y * 7) % 8 < 2:
					light = light.darkened(0.31)
				surface.set_smooth_group(0)
				surface.set_color(light)
				surface.add_vertex(Vector3(sin(angle) * breadth * radius * 0.52, cos(angle) * breadth * radius, lerpf(-0.49, 0.33, u)))
	var fins := colors.darkened(0.22)
	_add_tri(surface, Vector3(0, 0.09, -0.16), Vector3(0, breadth * 1.68, 0.02), Vector3(0, 0.06, 0.23), fins)
	_add_tri(surface, Vector3(0.035, -0.045, -0.10), Vector3(0.16, -0.075, 0.12), Vector3(0.055, -0.075, 0.05), fins)
	_add_tri(surface, Vector3(-0.035, -0.045, -0.10), Vector3(-0.16, -0.075, 0.12), Vector3(-0.055, -0.075, 0.05), fins)
	for side: float in [-1.0, 1.0]:
		var eye := Vector3(side * breadth * 0.32, breadth * 0.24, -0.373)
		_add_tri(surface, eye + Vector3(0, 0.015, 0), eye + Vector3(0, -0.015, -0.015), eye + Vector3(0, -0.015, 0.015), Color("24252a"))
	surface.generate_normals()
	return surface.commit()


func _tail_mesh(color: Color) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_tri(surface, Vector3.ZERO, Vector3(0, 0.13, 0.15), Vector3(0, 0, 0.087), color.darkened(0.18))
	_add_tri(surface, Vector3.ZERO, Vector3(0, 0, 0.087), Vector3(0, -0.12, 0.15), color.darkened(0.25))
	surface.generate_normals()
	return surface.commit()


func _add_tri(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	surface.set_smooth_group(-1)
	for vertex: Vector3 in [a, b, c]:
		surface.set_color(color)
		surface.add_vertex(vertex)


func _fish_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.82
	return material


func hold_fish_at(at: Vector3, heading: Vector3) -> void:
	if _fish == null or not _fish.visible: return
	var length := _fish.scale.z
	var side := heading.cross(Vector3.UP)
	var up_to_hand := (Vector3.UP + heading * 0.15 - side * 0.74).normalized()
	_fish.global_basis = Basis.looking_at(up_to_hand, side).scaled(Vector3.ONE * length)
	_fish.global_position = at - up_to_hand * length * 0.43
	_tail.rotation.y = 0.0


func cue(id: String, at: Vector3) -> void:
	if not _sound_cache.has(id):
		var path := "res://assets/audio/fishing/%s.wav" % id
		var sound := load(path) as AudioStream if ResourceLoader.exists(path) else AudioStreamWAV.load_from_file(path)
		if sound == null: return
		_sound_cache[id] = sound
	var stream: AudioStream = _sound_cache[id]
	if id in ["catch", "select"]:
		_interface_sound.stream = stream
		_interface_sound.play()
		cue_started.emit(id)
		return
	_sounds.global_position = at
	_sounds.stream = stream
	_sounds.play()
	cue_started.emit(id)
