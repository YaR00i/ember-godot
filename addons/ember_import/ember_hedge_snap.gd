@tool
extends RefCounted
## A connection is defined in the same block coordinates as the leaf mesh.
const Volume = preload("res://scripts/ember_shrub_foliage_volume.gd")
const Creation = preload("res://addons/ember_import/ember_voxel_tree_object_creation.gd")


static func profile(prop: EmberVoxelProp) -> Vector4:
	var visual := prop.get_node_or_null("Mesh") as MeshInstance3D
	if visual == null or visual.mesh == null:
		return Vector4.ZERO
	if visual.mesh.has_meta(Volume.MODULE_META):
		return visual.mesh.get_meta(Volume.MODULE_META)
	# Prefabs published before socket metadata can use their saved recipe.
	if str(visual.mesh.get_meta("tree_surface_contract", "")).ends_with(":foliage-volume-v1"):
		return recipe_profile(prop.model_id)
	return Vector4.ZERO


static func recipe_profile(id: String) -> Vector4:
	var recipe := Creation.load_recipe(id)
	return Volume.module_profile(recipe.parameters) if recipe != null else Vector4.ZERO


static func crown_settings(prop: EmberVoxelProp, mesh: Mesh) -> Vector2:
	if mesh.has_meta(Volume.CROWN_SETTINGS_META):
		return mesh.get_meta(Volume.CROWN_SETTINGS_META)
	var recipe := Creation.load_recipe(prop.model_id)
	return Vector2(recipe.parameters.foliage_density, recipe.parameters.leaf_size) if recipe != null else Vector2(94, 100)


static func scene_ports(parent: Node3D, profiles: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for child in parent.find_children("*", "Node3D", true, false):
		if not child is EmberVoxelProp or not child.is_visible_in_tree():
			continue
		if not profiles.has(child.model_id):
			profiles[child.model_id] = profile(child)
		var shape: Vector4 = profiles[child.model_id]
		if shape == Vector4.ZERO:
			continue
		var visual := child.get_node_or_null("Mesh") as MeshInstance3D
		if visual == null or not visual.is_visible_in_tree():
			continue
		var pose := visual.global_transform
		var units := pose.basis.get_scale() / float(child.voxels_per_block)
		if not units.is_finite() or units.x <= 0.0 or units.y <= 0.0 or not is_equal_approx(units.x, units.z):
			continue
		if pose.basis.y.normalized().dot(Vector3.UP) < 0.999:
			continue
		var size := Vector2(shape.z * units.y, shape.w * units.x)
		var ports := Volume.module_ports(shape, 1.0 / child.voxels_per_block)
		for index in ports.size():
			var port: Dictionary = ports[index]
			result.append({"position": pose * port.position, "out": (pose.basis * port.out).normalized(),
				"size": size, "unit": units.x, "node": child, "index": index, "profile": shape,
				"visual": visual, "pose": pose})
	return result


static func placement(point: Vector3, module: Vector4, units: float, preferred_yaw: float,
		ports: Array[Dictionary]) -> Dictionary:
	var own_ports := Volume.module_ports(module, units)
	var size := Vector2(module.z, module.w) * units
	var nearest := maxf(size.y * 0.75, units * 8.0)
	var best_turn := INF
	var near_port := false
	var best := {}
	for port in ports:
		var delta: Vector3 = port.position - point
		var distance := Vector2(delta.x, delta.z).length()
		if distance > nearest or absf(delta.y) > size.x:
			continue
		near_port = true
		if not size.is_equal_approx(port.size) or not _free(port, ports):
			continue
		for own: Dictionary in own_ports:
			var out: Vector3 = own.out
			var angle := out.signed_angle_to(-Vector3(port.out), Vector3.UP)
			var turn := absf(angle_difference(preferred_yaw, angle))
			if is_equal_approx(distance, nearest) and turn >= best_turn:
				continue
			var basis := Basis(Vector3.UP, angle)
			best = {"basis": basis, "origin": port.position - basis * own.position, "port": port.position, "node": port.node}
			best_turn = turn
			nearest = distance
	if best.is_empty() and near_port:
		return {"blocked": true}
	return best


static func joined(first: Dictionary, other: Dictionary) -> bool:
	if other.node == first.node or Vector3(first.out).dot(other.out) >= -0.99:
		return false
	var epsilon := minf(first.unit, other.unit) * 0.20
	return Vector3(first.position).distance_squared_to(other.position) <= epsilon * epsilon


static func _free(port: Dictionary, ports: Array[Dictionary]) -> bool:
	for other in ports:
		if joined(port, other):
			return false
	return true

