@tool
extends RefCounted

const STYLES_META := &"_ember_construction_styles"
const EDITS := "mesh_edits"
const ORIGINAL := &"_ember_mesh_edit_original"
const APPLIED := &"_ember_mesh_edit_applied"
const SOURCE_DIR := "res://content/mesh_models/house_parts"


static func parts(house: Node3D) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	_collect(house, "", "", result)
	return result


static func _collect(parent: Node, key: String, label: String, result: Array[Dictionary]) -> void:
	var seen := {}
	for child in parent.get_children():
		if not child is Node3D: continue
		var name := str(child.name)
		if name.begins_with("@") or name.begins_with("_" + child.get_class() + "_"):
			name = child.get_class()
		var count: int = seen.get(name, 0) + 1
		seen[name] = count
		var stem := name + "#" + str(count)
		var child_key := stem if key.is_empty() else key + "/" + stem
		var heading := _label(name)
		if count > 1: heading += " " + str(count)
		var title := heading if label.is_empty() else label + " / " + heading
		if child is GeometryInstance3D and base_mesh(child) != null:
			result.append({"key": child_key, "label": title, "node": child})
		_collect(child, child_key, title, result)


static func _label(name: String) -> String:
	if name.begins_with("ContourWallUpper"): return "Стена второго этажа " + name.trim_prefix("ContourWallUpper")
	if name.begins_with("ContourWall"): return "Стена первого этажа " + name.trim_prefix("ContourWall")
	if name.begins_with("GableWall"): return "Фронтон " + name.trim_prefix("GableWall")
	return {"PlotFloor": "Первый этаж", "PlotFloor2": "Перекрытие и терраса", "PlotRoof": "Крыша",
		"CanopySupports": "Опоры", "EaveFascia": "Кромка карниза", "EaveTie": "Обвязка",
		"Slopes": "Скаты", "TopDeck": "Плоский верх", "Gable": "Заполнение фронтона",
		"GableTie": "Нижняя балка", "GableTimber": "Наклонная балка", "GableBrace": "Стойка",
		"GableBraceLeft": "Левый раскос", "GableBraceRight": "Правый раскос",
		"Wall": "Стена", "Surface": "Поверхность", "MultiMeshInstance3D": "Повторяемый меш",
		"MeshInstance3D": "Меш"}.get(name, name)


static func edits(house: Node3D) -> Dictionary:
	return house.get_meta(STYLES_META, {}).get(EDITS, {})


static func base_mesh(node: GeometryInstance3D) -> Mesh:
	if node.has_meta(ORIGINAL): return node.get_meta(ORIGINAL).mesh
	return current_mesh(node)


static func current_mesh(node: GeometryInstance3D) -> Mesh:
	if node is MeshInstance3D: return node.mesh
	if node is MultiMeshInstance3D and node.multimesh != null: return node.multimesh.mesh
	return null


static func part_shape(mesh: Mesh) -> String:
	var center := mesh.get_aabb().get_center()
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normalized := PackedVector3Array()
		for vertex in vertices:
			normalized.append((vertex - center).snapped(Vector3.ONE * 0.001))
		digest.update(normalized.to_byte_array())
	return digest.finish().hex_encode()


static func source_folder(scene: Node, house: Node3D, key: String) -> String:
	var scope := (scene.scene_file_path + "|" + str(scene.get_path_to(house))).sha256_text().left(20)
	return SOURCE_DIR.path_join(scope).path_join(key.sha256_text().left(20))


static func part_profile(house: Node3D, node: GeometryInstance3D) -> Dictionary:
	var mesh := base_mesh(node)
	var pose: Transform3D = node.transform
	var parent := node.get_parent()
	while parent != house and parent is Node3D:
		pose = parent.transform * pose
		parent = parent.get_parent()
	var structural_floor := house.get_node_or_null("PlotFloor") as Node3D
	var anchor := Vector3.ZERO
	if structural_floor != null:
		var visual := structural_floor.get_node_or_null("Surface") as MeshInstance3D
		anchor = structural_floor.position
		if visual != null: anchor = structural_floor.transform * (visual.transform * base_mesh(visual).get_aabb().get_center())
	var center := (pose * mesh.get_aabb().get_center() - anchor).snapped(Vector3.ONE * 0.01)
	return {"shape": part_shape(mesh), "center": center, "basis": pose.basis}


static func fits(house: Node3D, node: GeometryInstance3D, record: Dictionary) -> bool:
	var fingerprint := part_profile(house, node)
	return fingerprint.shape == record.get("shape") and fingerprint.center.distance_to(record.center) <= 0.03 \
		and fingerprint.basis.is_equal_approx(record.basis)


static func apply(house: Node3D) -> void:
	var records := edits(house)
	for part in parts(house):
		var node: GeometryInstance3D = part.node
		var saved: Dictionary = records.get(part.key, {})
		var original := base_mesh(node)
		if saved.is_empty() or not fits(house, node, saved):
			_restore(node)
		elif not node.has_meta(APPLIED) or node.get_meta(APPLIED) != saved.mesh:
			_apply_part(node, saved.mesh, original)


static func _apply_part(node: GeometryInstance3D, replacement: Mesh, original: Mesh) -> void:
	if not node.has_meta(ORIGINAL):
		var materials: Array[Material] = []
		if node is MeshInstance3D:
			for i in original.get_surface_count(): materials.append(node.get_surface_override_material(i))
		node.set_meta(ORIGINAL, {"mesh": original, "material": node.material_override, "surfaces": materials})
	_clear_surfaces(node)
	node.material_override = null
	var mesh := _copy_surfaces(replacement, Transform3D(Basis.IDENTITY, original.get_aabb().get_center()))
	_set_mesh(node, mesh)
	node.set_meta(APPLIED, replacement)


static func _restore(node: GeometryInstance3D) -> void:
	if not node.has_meta(ORIGINAL): return
	var stored: Dictionary = node.get_meta(ORIGINAL)
	_clear_surfaces(node)
	_set_mesh(node, stored.mesh)
	node.material_override = stored.material
	if node is MeshInstance3D:
		for i in stored.surfaces.size(): node.set_surface_override_material(i, stored.surfaces[i])
	node.remove_meta(ORIGINAL)
	node.remove_meta(APPLIED)


static func _clear_surfaces(node: GeometryInstance3D) -> void:
	if node is MeshInstance3D:
		for i in node.get_surface_override_material_count(): node.set_surface_override_material(i, null)


static func _set_mesh(node: GeometryInstance3D, mesh: Mesh) -> void:
	if node is MeshInstance3D:
		node.mesh = mesh
	elif node is MultiMeshInstance3D:
		var instances := node.multimesh.duplicate() as MultiMesh
		instances.mesh = mesh
		node.multimesh = instances


static func _copy_surfaces(mesh: Mesh, pose: Transform3D, materials: Array[Material] = []) -> ArrayMesh:
	var result := ArrayMesh.new()
	for i in mesh.get_surface_count():
		var builder := SurfaceTool.new()
		builder.append_from(mesh, i, pose)
		builder.set_material(materials[i] if i < materials.size() else mesh.surface_get_material(i))
		builder.commit(result)
	return result


static func export_glb(node: GeometryInstance3D, file: String) -> Error:
	var base := base_mesh(node)
	var mesh := current_mesh(node)
	var materials: Array[Material] = []
	for i in mesh.get_surface_count():
		materials.append(node.get_active_material(i) if node is MeshInstance3D
			else (node.material_override if node.material_override != null else mesh.surface_get_material(i)))
	var source := MeshInstance3D.new()
	source.name = "Detail"
	source.mesh = _copy_surfaces(mesh, Transform3D(Basis.IDENTITY, -base.get_aabb().get_center()), materials)
	var doc := GLTFDocument.new()
	var data := GLTFState.new()
	var error := doc.append_from_scene(source, data)
	if error == OK: error = doc.write_to_filesystem(data, ProjectSettings.globalize_path(file))
	source.free()
	return error


static func import_glb(file: String) -> ArrayMesh:
	var doc := GLTFDocument.new()
	var data := GLTFState.new()
	data.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_UNCOMPRESSED
	if doc.append_from_file(ProjectSettings.globalize_path(file), data) != OK: return null
	var tree := doc.generate_scene(data) as Node3D
	if tree == null: return null
	var result: ArrayMesh
	for node: Node in [tree] + tree.find_children("*", "Node3D", true, false):
		var mesh: Mesh
		if node is MeshInstance3D: mesh = node.mesh
		if node is ImporterMeshInstance3D and node.mesh != null: mesh = node.mesh.get_mesh()
		if mesh == null: continue
		if result != null:
			result = null
			break
		var pose: Transform3D = node.transform
		var parent := node.get_parent()
		while parent is Node3D:
			pose = parent.transform * pose
			parent = parent.get_parent()
		result = _copy_surfaces(mesh, pose)
	tree.free()
	return result if result != null and result.get_surface_count() > 0 and result.get_aabb().size.is_finite() else null
