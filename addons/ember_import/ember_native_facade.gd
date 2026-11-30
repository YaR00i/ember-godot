@tool
extends RefCounted
## Facade selection and geometry shared by the tools in the native construction panel.

const Plot = preload("res://addons/ember_import/ember_plot_construction.gd")
const LAMP = preload("res://prefabs/voxels/vox_vil_porch_lamp.tscn")
const WallDecor = preload("res://scripts/ember_wall_decor.gd")
const SceneAssets = preload("res://addons/ember_import/ember_scene_asset_library.gd")
const OPENING_TOLERANCE_M := 0.01
const FRONT_FINISH := &"FacadeFinishFront"
const BACK_FINISH := &"FacadeFinishBack"
const WALL_SECTION := &"_ember_facade_wall_section"
const DOOR_INSERT := &"FacadeDoor"
const MOUNT := &"FacadeLantern"
const MOUNT_ASSET := &"_ember_wall_decor_asset"
const FINISH_COLORS := [Color("ecdab5"), Color("c68d70"), Color("b2bd9d")]


static func pick(props: Node3D, house_meta: StringName, origin: Vector3, ray: Vector3, limit: float, level := -1) -> Dictionary:
	var closest := {}
	var distance := limit
	for house in props.get_children():
		if not house is Node3D or not house.has_meta(house_meta) or not house.is_visible_in_tree():
			continue
		for wall in house.get_children():
			if not wall is Node3D or not wall.has_node("Wall") or not wall.is_visible_in_tree():
				continue
			if level >= 0 and int(wall.get_meta(Plot.LEVEL_META, 0)) != level: continue
			var hit := Plot.wall_face_hit(wall, origin, ray, 1.0)
			if hit.is_empty() or hit.distance >= distance:
				continue
			distance = hit.distance
			var local: Vector3 = wall.to_local(origin + ray * distance)
			var through: Vector3 = wall.global_basis.inverse() * ray
			var center_hit := local - through * (local.z / through.z)
			closest = {"wall": wall, "local": local, "side": signf(local.z),
				"opening": opening_contains(wall, Vector2(local.x, local.y))
					or opening_contains(wall, Vector2(center_hit.x, center_hit.y))}
	return closest


static func opening_rect(wall: Node3D) -> Rect2:
	return opening_bounds(Plot.placed_opening_options(wall, 1.0))


static func opening_bounds(options: Dictionary) -> Rect2:
	if options.is_empty(): return Rect2()
	return Rect2(options.center - float(options.width) * 0.5, options.bottom, options.width, options.height)


static func opening_contains(wall: Node3D, point: Vector2) -> bool:
	var rect := opening_rect(wall)
	if not rect.has_point(point): return false
	var options: Dictionary = wall.get_meta(Plot.OPENING_META, {})
	if options.has("asset_outline"):
		return Geometry2D.is_point_in_polygon(point, Plot.asset_opening_outline(options))
	var top := int(options.get("top_shape", 0))
	if top == 0: return true
	var rise := minf(rect.size.x * 0.5, rect.size.y * 0.45)
	if point.y <= rect.end.y - rise: return true
	var offset := absf(point.x - rect.get_center().x) / (rect.size.x * 0.5)
	var height := sqrt(maxf(0.0, 1.0 - offset * offset)) if top == Plot.TOP_ARCH else 1.0 - offset
	return point.y <= rect.end.y - rise + rise * height


static func wall_split_error(wall: Node3D, at: float) -> String:
	if wall_module(wall) != null: return "Перед разрезом верни обычную стену."
	if at < 1.0 or Plot.wall_end(wall) - at < 1.0:
		return "Оставьте не меньше метра с каждой стороны."
	var opening := Plot.placed_opening_options(wall, 1.0)
	if not opening.is_empty() and absf(float(opening.center) - at) < Plot.opening_horizontal_margin(opening):
		return "Сдвиньте точку дальше от проёма."
	for part in wall.get_children():
		if part is Node3D and part.name not in [&"Wall", FRONT_FINISH, BACK_FINISH]:
			var bounds := mount_bounds(part)
			if bounds.position.x - 0.002 <= at and at <= bounds.end.x + 0.002:
				return "Сдвиньте точку дальше от настенной детали."
	return ""


static func side_walls(wall: Node3D) -> Array[Node3D]:
	if wall.has_meta(WALL_SECTION): return [wall]
	var result: Array[Node3D] = []
	for piece in wall.get_parent().get_children():
		if not piece is Node3D or piece.has_meta(WALL_SECTION) or not piece.has_node("Wall") or Plot.wall_end(piece) <= 0.0:
			continue
		var origin := wall.to_local(piece.global_position)
		if absf(origin.y) < 0.01 and absf(origin.z) < 0.01 and wall.global_basis.z.dot(piece.global_basis.z) > 0.999:
			result.append(piece)
	return result


static func finish_name(side: float) -> StringName:
	return FRONT_FINISH if side > 0.0 else BACK_FINISH


static func finish_surface(wall: Node3D, side: float, material: Material, installed: Node3D = null) -> MeshInstance3D:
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
			_add_finish_triangle(surface, a, b, c, side)
	_finish_corner_caps(surface, installed if installed != null else wall, plane, side)
	var mesh := surface.commit()
	if mesh == null: return null
	var layer := MeshInstance3D.new()
	layer.name = finish_name(side)
	layer.mesh = mesh
	layer.material_override = material
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return layer


static func _add_finish_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, side: float) -> void:
	for point: Vector3 in [a, b, c]:
		surface.set_normal(Vector3(0, 0, side))
		surface.set_uv(Vector2(point.x, -point.y))
		surface.add_vertex(point + Vector3(0, 0, 0.002 * side))


static func _finish_corner_caps(surface: SurfaceTool, wall: Node3D, plane: float, side: float) -> void:
	if wall.get_parent() == null: return
	var span := Plot.wall_end(wall)
	var inverse := wall.transform.affine_inverse()
	for neighbor in wall.get_parent().get_children():
		if not neighbor is Node3D or not neighbor.has_node("Wall"):
			continue
		var local: Transform3D = inverse * neighbor.transform
		if absf(local.origin.y) > 0.01 or absf(local.basis.z.z) > 0.01:
			continue
		var margin := Plot.wall_depth(neighbor) * 0.5 + 0.002
		var height := Plot.wall_height(wall)
		for part in Plot.finish_parts(neighbor):
			var pose := local * (part.get_parent() as Node3D).transform * part.transform
			var faces := part.mesh.get_faces()
			for i in range(0, faces.size(), 3):
				var a := pose * faces[i]
				var b := pose * faces[i + 1]
				var c := pose * faces[i + 2]
				if absf(a.z - plane) > 0.001 or absf(b.z - plane) > 0.001 or absf(c.z - plane) > 0.001:
					continue
				var face := PackedVector2Array([Vector2(a.x, a.y), Vector2(b.x, b.y), Vector2(c.x, c.y)])
				for x in [-margin, span]:
					var cap := PackedVector2Array([Vector2(x, 0), Vector2(x + margin, 0),
						Vector2(x + margin, height), Vector2(x, height)])
					for polygon in Geometry2D.intersect_polygons(face, cap):
						var clockwise := Geometry2D.is_polygon_clockwise(polygon)
						for j in range(1, polygon.size() - 1):
							var p := polygon[0]
							var q := polygon[j]
							var r := polygon[j + 1]
							if clockwise != (side > 0.0):
								var swap := q
								q = r
								r = swap
							_add_finish_triangle(surface, Vector3(p.x, p.y, plane),
								Vector3(q.x, q.y, plane), Vector3(r.x, r.y, plane), side)


static func wall_module(wall: Node3D) -> Node3D:
	return wall.get_node_or_null("Wall/WallModule") as Node3D if is_instance_valid(wall) else null


static func wall_module_layout(profile: Dictionary, span: float, height: float) -> Dictionary:
	var size: Vector2 = profile.size
	var scale := Vector2(span, height) / size
	if not profile.has("cutout"):
		return {"kind": Plot.WALL_SOLID, "options": {}}
	var opening_size: Vector2 = profile.cutout_size * scale
	var options := Plot.opening_defaults(Plot.WALL_PASSAGE)
	options.merge({"width": opening_size.x, "height": opening_size.y, "bottom": 0.0,
		"center": profile.cutout_center * scale.x, "asset_outline": Transform2D(0, scale, 0, Vector2.ZERO) * profile.cutout}, true)
	var center: float = options.center
	var clearance := PackedVector2Array([Vector2(center - 0.40, 0.002), Vector2(center + 0.40, 0.002),
		Vector2(center + 0.40, 1.78), Vector2(center - 0.40, 1.78)])
	if not Plot.opening_fits(options, height) or not Plot.opening_position_fits(options, span) \
			or not Geometry2D.clip_polygons(clearance, Plot.asset_opening_outline(options)).is_empty():
		return {"error": "У арки должно остаться не меньше 0,8 × 1,78 м свободного прохода."}
	return {"kind": Plot.WALL_PASSAGE, "options": options}


static func fit_wall_module(wall: Node3D, model: Node3D, profile: Dictionary) -> void:
	var size: Vector2 = profile.size
	var scale := Vector3(Plot.wall_end(wall) / size.x, Plot.wall_height(wall) / size.y,
		Plot.wall_depth(wall) / (2.0 * profile.half_depth))
	model.name = "WallModule"
	model.transform = Transform3D(Basis.from_scale(scale), Vector3(-float(profile.start) * scale.x, 0, 0))
	var body := wall.get_node("Wall")
	for child in body.get_children():
		if child is MeshInstance3D and str(child.name).begins_with("Plaster"): child.hide()
	body.add_child(model)


static func library_parts() -> Dictionary:
	var parts := {"window": [], "door": [], "decor": [], "furnish": [], "room_surface": [], "pendant": [], "room_decor": [], "lot_fence": [], "wall": [], "roof_ridge": [], "roof_eave": []}
	var wall_lights := []
	for entry in SceneAssets.entries():
		var slot: String = entry.facade_slot
		if not parts.has(slot) or (slot == "lot_fence" and not entry.authoring.has("start")) \
				or (slot == "wall" and not entry.authoring.has("half_depth")) \
				or (slot in ["roof_ridge", "roof_eave"] and not entry.authoring.has("pitch")): continue
		var model := _instantiate_part(entry.previewPath)
		if model == null: continue
		var bounds := SceneAssets.mesh_bounds(model)
		var wall_light := slot == "decor" and mount_light(model) != null
		model.free()
		if bounds.size.is_finite() and bounds.size.x > 0.0 and bounds.size.y > 0.0:
			entry.bounds = bounds
			parts[slot].append(entry)
			if wall_light and bounds.size.z > 0.0: wall_lights.append(entry)
	parts.room_decor.append_array(wall_lights)
	return parts


static func use_authored_profile(options: Dictionary, profile: Dictionary) -> void:
	options.width = profile.size.x
	options.height = profile.size.y
	options.asset_outline = profile.outline
	if profile.has("hinge"): options.asset_hinge = profile.hinge
	for key in ["top_shape", "double_leaf", "casing", "sill", "flower_box", "grid", "shutters"]:
		options.erase(key)


static func fit_authored_model(model: Node3D, profile: Dictionary, rect: Rect2) -> bool:
	var size: Vector2 = profile.size
	if size.distance_to(rect.size) > OPENING_TOLERANCE_M: return false
	var origin: Vector2 = profile.origin
	model.position += Vector3(rect.get_center().x - origin.x, rect.position.y - origin.y, 0.0)
	return true


static func window_fits(wall: Node3D, bounds: AABB) -> bool:
	var opening := opening_rect(wall).size
	return absf(opening.x - bounds.size.x) <= OPENING_TOLERANCE_M and absf(opening.y - bounds.size.y) <= OPENING_TOLERANCE_M


static func make_window_insert(wall: Node3D, path: String, rect := Rect2()) -> Node3D:
	var model := _instantiate_part(path)
	if model == null: return null
	var bounds := SceneAssets.mesh_bounds(model)
	if not rect.has_area(): rect = opening_rect(wall)
	var profile: Dictionary = model.get_meta(SceneAssets.FACADE_AUTHOR_META, {})
	if not profile.is_empty():
		if fit_authored_model(model, profile, rect):
			model.name = "FacadeWindow"
			return model
		model.free()
		return null
	if absf(rect.size.x - bounds.size.x) > OPENING_TOLERANCE_M or absf(rect.size.y - bounds.size.y) > OPENING_TOLERANCE_M:
		model.free()
		return null
	model.name = "FacadeWindow"
	model.position += Vector3(rect.get_center().x - bounds.get_center().x, rect.position.y - bounds.position.y, -bounds.get_center().z)
	return model


static func mount_bounds(mount: Node3D) -> Rect2:
	var box: AABB = mount.transform * SceneAssets.mesh_bounds(mount)
	return Rect2(Vector2(box.position.x, box.position.y), Vector2(box.size.x, box.size.y))


static func is_mount(node: Node) -> bool:
	return node is Node3D and str(node.name).begins_with(str(MOUNT))


static func mount_asset(mount: Node3D) -> String:
	if mount.has_meta(MOUNT_ASSET): return mount.get_meta(MOUNT_ASSET)
	# Previously placed imported models are children of the mount wrapper.
	for child in mount.get_children():
		if not child.scene_file_path.is_empty(): return child.scene_file_path
	return ""


static func pick_mount(props: Node3D, house_meta: StringName, origin: Vector3, ray: Vector3, limit: float, wall_hit: Dictionary) -> Node3D:
	var best: Node3D
	var max_distance := limit
	if not wall_hit.is_empty(): max_distance = origin.distance_to(wall_hit.wall.to_global(wall_hit.local)) + 0.025
	var end := origin + ray * max_distance
	for house in props.get_children():
		if not house is Node3D or not house.has_meta(house_meta) or not house.is_visible_in_tree(): continue
		for wall in house.get_children():
			if not wall is Node3D or not wall.has_node("Wall") or not wall.is_visible_in_tree(): continue
			for item in wall.get_children():
				if not is_mount(item) or not item.is_visible_in_tree(): continue
				var model := item as Node3D
				var box := SceneAssets.mesh_bounds(model)
				if not box.has_surface(): continue
				var hit: Variant = box.grow(0.025).intersects_segment(model.to_local(origin), model.to_local(end))
				if hit == null: continue
				var distance := origin.distance_to(model.to_global(hit))
				if distance > max_distance: continue
				max_distance = distance
				best = model
	return best


static func mount_side(mount: Node3D) -> float:
	return 1.0 if mount.transform.basis.z.z >= 0.0 else -1.0


static func mount_position(wall: Node3D, point: Vector3, side: float) -> Vector3:
	return Vector3(point.x, point.y, side * Plot.wall_depth(wall) * 0.5)


static func mount_error(wall: Node3D, mount: Node3D, ignored: Node3D = null) -> String:
	return _mount_rect_error(wall, mount_bounds(mount), mount_side(mount), ignored)


static func mount_placement_error(wall: Node3D, mount: Node3D, point: Vector3, side: float, moving: bool) -> String:
	var pose := Transform3D(Basis(Vector3.UP, 0.0 if side > 0.0 else PI), mount_position(wall, point, side))
	var box := pose * SceneAssets.mesh_bounds(mount)
	return _mount_rect_error(wall, Rect2(Vector2(box.position.x, box.position.y), Vector2(box.size.x, box.size.y)), side, mount if moving else null)


static func _mount_rect_error(wall: Node3D, rect: Rect2, side: float, ignored: Node3D) -> String:
	var surface := Rect2(0.035, 0.035, Plot.wall_end(wall) - 0.07, Plot.wall_height(wall) - 0.07)
	if not rect.has_area() or not surface.encloses(rect): return "Деталь не помещается на выбранной стене."
	var opening := opening_rect(wall)
	if opening.has_area() and opening.grow(0.06).intersects(rect):
		return "Деталь заходит на окно или дверь."
	if side > 0.0:
		for path in ["Wall/ShutterLeft", "Wall/ShutterRight"]:
			var leaf := wall.get_node_or_null(path) as MeshInstance3D
			if leaf == null: continue
			var box := leaf.transform * leaf.get_aabb()
			if Rect2(Vector2(box.position.x, box.position.y), Vector2(box.size.x, box.size.y)).intersects(rect.grow(0.04)):
				return "Деталь заходит на ставни."
	for other in wall.get_children():
		if other != ignored and is_mount(other) and mount_side(other) == side and rect.grow(0.04).intersects(mount_bounds(other)):
			return "Здесь уже висит другая деталь."
	return ""


static func mount_light(mount: Node3D) -> Light3D:
	return WallDecor.find_light(mount)


static func configure_mount_light(mount: Node3D, settings: Dictionary) -> void:
	if mount.get_script() != WallDecor: mount.set_script(WallDecor)
	mount.set("light_settings", settings.duplicate())


static func window_mount_conflict(wall: Node3D, rect: Rect2) -> bool:
	for mount in wall.get_children():
		if is_mount(mount) and rect.intersects(mount_bounds(mount)):
			return true
	return false


static func make_door_insert(wall: Node3D, path: String) -> Node3D:
	var panel := wall.get_node_or_null("Wall/DoorPanel") as MeshInstance3D
	if panel == null or panel.mesh == null: return null
	var model := _instantiate_part(path)
	if model == null: return null
	var profile: Dictionary = model.get_meta(SceneAssets.FACADE_AUTHOR_META, {})
	if not profile.is_empty():
		if fit_authored_model(model, profile, opening_rect(wall)):
			model.name = DOOR_INSERT
			return model
		model.free()
		return null
	var bounds := SceneAssets.mesh_bounds(model)
	var opening := panel.get_aabb()
	if absf(bounds.size.x - opening.size.x) > OPENING_TOLERANCE_M or absf(bounds.size.y - opening.size.y) > OPENING_TOLERANCE_M:
		model.free()
		return null
	model.name = DOOR_INSERT
	model.position += panel.position + opening.get_center() - bounds.get_center()
	return model


static func wall_part_fits(wall: Node3D, point: Vector3, bounds: AABB) -> bool:
	var size := Vector2(bounds.size.x, bounds.size.y)
	var rect := Rect2(Vector2(point.x, point.y) - size * 0.5, size)
	var margin := 0.04
	var surface := Rect2(margin, margin, Plot.wall_end(wall) - margin * 2.0, Plot.wall_height(wall) - margin * 2.0)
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
	mount.set_meta(MOUNT_ASSET, path)
	mount.position = mount_position(wall, point, side)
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
	light.set_meta(&"ember_facade_light", true)
	lamp.add_child(visual)
	lamp.add_child(light)
	source.free()
	mount.add_child(lamp)
	return mount
