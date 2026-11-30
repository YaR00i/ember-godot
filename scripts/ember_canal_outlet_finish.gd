@tool
extends RefCounted

const Road = preload("res://scripts/ember_native_road_finish.gd")
const NAME := &"КаменныеПереходыРусла"


static func rebuild(bank: Node3D, regions: Array, streets: Array) -> void:
	var previous := bank.get_node_or_null(NodePath(NAME))
	if previous != null: previous.free()
	if bank.bank_style != 1 or not bank.street_paving or bank.open_ends == 0: return
	var canal := bank.get_parent() as Path3D
	var props := canal.get_parent() as Node3D
	var map := props.get_parent() as EmberMapLoader
	var terrain := map.authored_terrain3d as Terrain3D if map != null else null
	if terrain == null or terrain.data == null: return
	var id := "@/" + str(props.get_path_to(canal))
	var original := bank.closed_quay_meshes.get(&"КаменныйБорт") as Mesh
	var coping := bank.get_node_or_null("КаменнаяКладка/КаменныйБорт") as MeshInstance3D
	if original == null or coping == null: return
	var group := Node3D.new()
	group.name = NAME
	bank.add_child(group, false, Node.INTERNAL_MODE_BACK)
	var linked := 0
	for river: Dictionary in regions:
		if river.kind != "river" or not river.get("enabled", true): continue
		var source: Dictionary = river.get("native_water", {})
		var join: Dictionary = river.get("river_join", {})
		if source.get("source_host") == id: linked |= int(source.get("source_quay_end", 0))
		if join.get("host") == id: linked |= int(join.get("quay_end", 0))
	for end: int in [bank.START, bank.FINISH]:
		if (bank.open_ends & linked & end) == 0: continue
		_build(group, bank, terrain, original, coping, streets, end)


static func _build(group: Node3D, bank: Node3D, terrain: Terrain3D,
		original: Mesh, coping: MeshInstance3D, streets: Array, end: int) -> void:
	var frame: Transform3D = bank._end_frame(end)
	var to_frame := frame.affine_inverse()
	var section := [PackedVector2Array(), PackedVector2Array()]
	var half: float = bank.opening_width_m * 0.5
	var to_coping := to_frame * coping.global_transform
	for side in [-1.0, 1.0]:
		var seam := _cut_profile(original, to_coping, half * side)
		if seam.size() != 2: return
		section[0 if side < 0 else 1] = seam
	var wall := SurfaceTool.new()
	var apron := SurfaceTool.new()
	var curb := SurfaceTool.new()
	for surface in [wall, apron, curb]:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_smooth_group(-1)
	var to_group := group.global_transform.affine_inverse()
	var pose := to_group * frame
	var profile: Dictionary = Road.CURB_PROFILES.granite
	for side_index in 2:
		var side := -1.0 if side_index == 0 else 1.0
		var edge: PackedVector2Array = section[side_index]
		var x := half * side
		var terminal := _road_terminal(streets, frame, side)
		var height := edge[0].y
		# The promenade was built from the canal endpoint to the inner road vertex.
		var road_edge := terminal[0] if not terminal.is_empty() else Vector3(x + side * 1.8, height, 0.0)
		var paving_end := Vector3(x, height, road_edge.z * x / road_edge.x)
		var curb_start := edge[1].x + 0.01
		var curb_count := maxi(1, roundi(absf(curb_start - paving_end.z) / float(profile.length)))
		var curb_back := x + side * float(profile.width)
		for i in curb_count:
			var a_z := lerpf(curb_start, paving_end.z, float(i) / curb_count)
			var b_z := lerpf(curb_start, paving_end.z, float(i + 1) / curb_count)
			var stones := PackedVector3Array([
				pose * Vector3(x, height, a_z), pose * Vector3(x, height, b_z),
				pose * Vector3(curb_back, height, b_z), pose * Vector3(curb_back, height, a_z),
			])
			Road._block(curb, stones, profile.colors[(i + side_index) % profile.colors.size()], 0.075)
		var canal_edge := Vector3(x, height, edge[0].x)
		_wall_along(wall, pose, terrain, frame, canal_edge, paving_end, Vector3.RIGHT * side)
		var pavement_edge := Vector3(road_edge.x, height, road_edge.z)
		_wall_along(wall, pose, terrain, frame, paving_end, pavement_edge, Vector3.BACK)
		for index in range(1, terminal.size()):
			_wall_along(wall, pose, terrain, frame, terminal[index - 1], terminal[index], Vector3.BACK)

	var start := minf(section[0][0].x, section[1][0].x)
	var end_z := -2.8
	var rows := ceili((start - end_z) / 0.39)
	for row in rows:
		var t := float(row) / rows
		var z := lerpf(start, end_z, t)
		var edge_z := lerpf(start, end_z, (row + 0.87) / rows)
		var left := -half + 0.16
		var right := half - 0.16
		var cells := maxi(1, roundi((right - left) / 0.43))
		for col in cells:
			# Close-set stone at the mouth, breaking up into loose stones downstream.
			var random_seed := row * 43 + col * 17
			if t > 0.45 and float(random_seed % 31) / 31.0 < smoothstep(0.45, 1.0, t) * 0.88: continue
			var stagger := (0.32 if row % 2 == 1 else 0.0) + (float(random_seed % 7) - 3.0) * 0.047
			var first := lerpf(left, right, clampf((col + stagger + 0.09) / cells, 0.0, 1.0))
			var last := lerpf(left, right, clampf((col + stagger + 0.91) / cells, 0.0, 1.0))
			var center := Vector2((first + last) * 0.5, (z + edge_z) * 0.5)
			var yaw := (float(random_seed % 11) - 5.0) * 0.045
			if _ground(terrain, frame, center.x, center.y) > 0.08: continue
			var corners := PackedVector3Array()
			var low := INF
			var high := -INF
			for corner: Vector2 in [Vector2(first, z), Vector2(last, z), Vector2(last, edge_z), Vector2(first, edge_z)]:
				var point := center + (corner - center).rotated(yaw)
				point.x = clampf(point.x, left, right)
				var y := _ground(terrain, frame, point.x, point.y)
				if not is_finite(y): break
				low = minf(low, y)
				high = maxf(high, y)
				corners.append(pose * Vector3(point.x, y + 0.014, point.y))
			if corners.size() != 4 or high > 0.06 or high - low > 0.28: continue
			var color := Color("9d9b90").lerp(Color("79786e"), float(random_seed % 19) / 19.0)
			Road._block(apron, corners, color, lerpf(0.061, 0.034, t))
	var masonry := bank.channel_stone as StandardMaterial3D
	if masonry == null: masonry = bank.stone_material as StandardMaterial3D
	var material := masonry.duplicate() as StandardMaterial3D if masonry != null else StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_attach(group, wall, "Крылья_%d" % end, material, true)
	var granite := StandardMaterial3D.new()
	granite.vertex_color_use_as_albedo = true
	granite.vertex_color_is_srgb = true
	granite.roughness = 0.92
	_attach(group, apron, "КаменноеДно_%d" % end, granite)
	_attach(group, curb, "Борт_%d" % end, granite)


static func _road_terminal(streets: Array, frame: Transform3D, side: float) -> PackedVector3Array:
	var selected := PackedVector3Array()
	var best := INF
	for street: Dictionary in streets:
		var road := street.node as MeshInstance3D
		var to_frame := frame.affine_inverse() * road.global_transform
		var vertices: PackedVector3Array = street.vertices
		var stride: int = street.stride
		for row: int in [0, street.rows - 1]:
			var first := row * stride
			var a := to_frame * vertices[first]
			var b := to_frame * vertices[first + stride - 1]
			var center := a.lerp(b, 0.5)
			var distance := center.length_squared()
			if center.x * side <= 0.0 or distance >= best: continue
			best = distance
			selected.clear()
			for index in stride: selected.append(to_frame * vertices[first + index])
			if absf(a.x) > absf(b.x): selected.reverse()
	return selected


static func _wall_along(tool: SurfaceTool, pose: Transform3D, terrain: Terrain3D, frame: Transform3D,
		first: Vector3, last: Vector3, inward: Vector3) -> void:
	var span := Vector3(last.x - first.x, 0.0, last.z - first.z)
	if span.length_squared() < 0.0001: return
	var along := span.normalized()
	inward = (inward - along * along.dot(inward)).normalized() * 0.20
	var sections := maxi(1, ceili(span.length() / 0.32))
	for index in sections:
		var a := first.lerp(last, float(index) / sections) - Vector3.UP * 0.004
		var b := first.lerp(last, float(index + 1) / sections) - Vector3.UP * 0.004
		var back_a := a + inward
		var back_b := b + inward
		var low := minf(_ground(terrain, frame, a.x, a.z), _ground(terrain, frame, b.x, b.z))
		if not is_finite(low): low = -1.8
		var bottom := minf(low - 0.30, minf(a.y, b.y) - 0.12)
		_quad(tool, pose, a, b, Vector3(b.x, bottom, b.z), Vector3(a.x, bottom, a.z))
		_quad(tool, pose, back_a, back_b, b, a)
		_quad(tool, pose, a, back_a, Vector3(back_a.x, bottom, back_a.z), Vector3(a.x, bottom, a.z))
		_quad(tool, pose, back_b, b, Vector3(b.x, bottom, b.z), Vector3(back_b.x, bottom, back_b.z))


static func _cut_profile(mesh: Mesh, pose: Transform3D, x: float) -> PackedVector2Array:
	var first := INF
	var last := -INF
	var top := -INF
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		for j in 3:
			var a := pose * faces[i + j]
			var b := pose * faces[i + (j + 1) % 3]
			if (a.x - x) * (b.x - x) >= 0.0: continue
			var hit := a.lerp(b, inverse_lerp(a.x, b.x, x))
			if hit.z < -0.3 or hit.z > 4.0: continue
			first = minf(first, hit.z)
			last = maxf(last, hit.z)
			top = maxf(top, hit.y)
	return PackedVector2Array([Vector2(last, top), Vector2(first, top)]) if is_finite(first) and last - first > 0.02 else PackedVector2Array()


static func _ground(terrain: Terrain3D, frame: Transform3D, x: float, z: float) -> float:
	return terrain.data.get_surface_height(frame * Vector3(x, 0, z)) - frame.origin.y


static func _quad(tool: SurfaceTool, pose: Transform3D, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for point: Vector3 in [a, b, c, a, c, d]: tool.add_vertex(pose * point)


static func _attach(group: Node3D, tool: SurfaceTool, title: String, material: Material, collidable := false) -> void:
	tool.generate_normals()
	var mesh := tool.commit()
	if mesh == null: return
	var visual := MeshInstance3D.new()
	visual.name = title
	visual.mesh = mesh
	visual.material_override = material
	group.add_child(visual)
	if collidable:
		var body := StaticBody3D.new()
		var collider := CollisionShape3D.new()
		var shape := mesh.create_trimesh_shape()
		shape.backface_collision = true
		collider.shape = shape
		body.add_child(collider)
		visual.add_child(body)
