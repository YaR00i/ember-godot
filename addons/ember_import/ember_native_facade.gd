@tool
extends RefCounted
## Facade selection and geometry shared by the tools in the native construction panel.

const Plot = preload("res://addons/ember_import/ember_plot_construction.gd")
const LAMP = preload("res://prefabs/voxels/vox_vil_porch_lamp.tscn")
const SceneAssets = preload("res://addons/ember_import/ember_scene_asset_library.gd")
const OPENING_TOLERANCE_M := 0.01
const FRONT_FINISH := &"FacadeFinishFront"
const BACK_FINISH := &"FacadeFinishBack"
const MOUNT := &"FacadeLantern"
const FINISH_COLORS := [Color("ecdab5"), Color("c68d70"), Color("b2bd9d")]


static func pick(props: Node3D, house_meta: StringName, origin: Vector3, ray: Vector3, limit: float) -> Dictionary:
	var closest := {}
	var distance := limit
	for house in props.get_children():
		if not house is Node3D or not house.has_meta(house_meta) or not house.is_visible_in_tree():
			continue
		for wall in house.get_children():
			if not wall is Node3D or not wall.has_node("Wall") or not wall.is_visible_in_tree():
				continue
			var hit := Plot.wall_face_hit(wall, origin, ray, 1.0)
			if hit.is_empty() or hit.distance >= distance:
				continue
			distance = hit.distance
			var local: Vector3 = wall.to_local(origin + ray * distance)
			closest = {"wall": wall, "local": local, "side": signf(local.z),
				"opening": opening_contains(wall, Vector2(local.x, local.y))}
	return closest


static func opening_rect(wall: Node3D) -> Rect2:
	var options := Plot.placed_opening_options(wall, 1.0)
	if options.is_empty(): return Rect2()
	return Rect2(options.center - float(options.width) * 0.5, options.bottom, options.width, options.height)


static func opening_contains(wall: Node3D, point: Vector2) -> bool:
	var rect := opening_rect(wall)
	if not rect.has_point(point): return false
	var options: Dictionary = wall.get_meta(Plot.OPENING_META, {})
	var top := int(options.get("top_shape", 0))
	if top == 0: return true
	var rise := minf(rect.size.x * 0.5, rect.size.y * 0.45)
	if point.y <= rect.end.y - rise: return true
	var offset := absf(point.x - rect.get_center().x) / (rect.size.x * 0.5)
	var height := sqrt(maxf(0.0, 1.0 - offset * offset)) if top == Plot.TOP_ARCH else 1.0 - offset
	return point.y <= rect.end.y - rise + rise * height


static func side_walls(wall: Node3D) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for piece in wall.get_parent().get_children():
		if not piece is Node3D or not piece.has_node("Wall") or Plot.wall_end(piece) <= 0.0:
			continue
		var origin := wall.to_local(piece.global_position)
		if absf(origin.y) < 0.01 and absf(origin.z) < 0.01 and wall.global_basis.z.dot(piece.global_basis.z) > 0.999:
			result.append(piece)
	return result


static func finish_name(side: float) -> StringName:
	return FRONT_FINISH if side > 0.0 else BACK_FINISH


static func finish_surface(wall: Node3D, side: float, material: Material) -> MeshInstance3D:
	var plane := side * Plot.wall_depth(wall) * 0.5
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in Plot.finish_parts(wall):
		var faces := part.mesh.get_faces()
		var pose := (part.get_parent() as Node3D).transform * part.transform
		for index in range(0, faces.size(), 3):
			var a := pose * faces[index]
			var b := pose * faces[index + 1]
			var c := pose * faces[index + 2]
			if absf(a.z - plane) > 0.001 or absf(b.z - plane) > 0.001 or absf(c.z - plane) > 0.001:
				continue
			for point: Vector3 in [a, b, c]:
				surface.set_normal(Vector3(0, 0, side))
				surface.set_uv(Vector2(point.x, -point.y))
				surface.add_vertex(point + Vector3(0, 0, 0.002 * side))
	var mesh := surface.commit()
	if mesh == null: return null
	var layer := MeshInstance3D.new()
	layer.name = finish_name(side)
	layer.mesh = mesh
	layer.material_override = material
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return layer


static func library_parts() -> Dictionary:
	var parts := {"window": [], "decor": []}
	for entry in SceneAssets.entries():
		var slot: String = entry.facade_slot
		if not parts.has(slot): continue
		var model := _instantiate_part(entry.previewPath)
		if model == null: continue
		var bounds := SceneAssets.mesh_bounds(model)
		model.free()
		if bounds.size.is_finite() and bounds.size.x > 0.0 and bounds.size.y > 0.0:
			entry.bounds = bounds
			parts[slot].append(entry)
	return parts


static func window_fits(wall: Node3D, bounds: AABB) -> bool:
	var opening := opening_rect(wall).size
	return absf(opening.x - bounds.size.x) <= OPENING_TOLERANCE_M and absf(opening.y - bounds.size.y) <= OPENING_TOLERANCE_M


static func make_window_insert(wall: Node3D, path: String) -> Node3D:
	var model := _instantiate_part(path)
	if model == null: return null
	var bounds := SceneAssets.mesh_bounds(model)
	if not window_fits(wall, bounds):
		model.free()
		return null
	var rect := opening_rect(wall)
	model.name = "FacadeWindow"
	model.position += Vector3(rect.get_center().x - bounds.get_center().x, rect.position.y - bounds.position.y, -bounds.get_center().z)
	return model


static func wall_part_fits(wall: Node3D, point: Vector3, bounds: AABB) -> bool:
	var size := Vector2(bounds.size.x, bounds.size.y)
	var rect := Rect2(Vector2(point.x, point.y) - size * 0.5, size)
	var margin := 0.04
	var surface := Rect2(margin, margin, Plot.wall_end(wall) - margin * 2.0, Plot.WALL_HEIGHT_M - margin * 2.0)
	var opening := opening_rect(wall)
	return surface.encloses(rect) and (not opening.has_area() or not opening.grow(0.13).intersects(rect))


static func make_wall_part(wall: Node3D, point: Vector3, side: float, path: String) -> Node3D:
	var model := _instantiate_part(path)
	if model == null: return null
	var bounds := SceneAssets.mesh_bounds(model)
	if not wall_part_fits(wall, point, bounds):
		model.free()
		return null
	var mount := Node3D.new()
	mount.name = MOUNT
	mount.position = point
	mount.rotation.y = 0.0 if side > 0.0 else PI
	model.position += Vector3(-bounds.get_center().x, -bounds.get_center().y, -bounds.position.z)
	mount.add_child(model)
	return mount


static func _instantiate_part(path: String) -> Node3D:
	var packed := ResourceLoader.load(path, "PackedScene") as PackedScene
	if packed == null: return null
	return packed.instantiate() as Node3D


static func lantern_fits(wall: Node3D, point: Vector3) -> bool:
	var margin := 0.2
	if point.x < margin or point.x > Plot.wall_end(wall) - margin or point.y < 0.85 or point.y > 2.75:
		return false
	var opening := opening_rect(wall)
	return not opening.has_area() or not opening.grow(margin).intersects(Rect2(point.x - 0.12, point.y - 0.62, 0.24, 0.64))


static func make_lantern(point: Vector3, side: float) -> Node3D:
	var mount := Node3D.new()
	mount.name = MOUNT
	mount.position = point
	mount.rotation.y = 0.0 if side > 0.0 else PI
	var metal := Plot.wall_material(Color("40352d"))
	Plot.add_wall_box(mount, "WallPlate", Vector3(-0.055, -0.13, 0), Vector3(0.055, 0.055, 0.035), metal, 1.0, false)
	Plot.add_wall_box(mount, "Arm", Vector3(-0.024, -0.024, 0.03), Vector3(0.024, 0.024, 0.26), metal, 1.0, false)
	var source := LAMP.instantiate() as EmberVoxelProp
	source.configure_voxel_scale(source.voxels_per_block, 1.0)
	var lamp := Node3D.new()
	lamp.name = "Lantern"
	lamp.position = Vector3(0, -1.0, 0.24)
	var visual := source.get_node("Mesh").duplicate() as MeshInstance3D
	var light := source.get_node("Omni").duplicate() as OmniLight3D
	light.light_energy = 1.1
	light.set_meta(&"ember_keep_light_settings", true)
	lamp.add_child(visual)
	lamp.add_child(light)
	source.free()
	mount.add_child(lamp)
	return mount