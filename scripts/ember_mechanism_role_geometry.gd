extends RefCounted
## Shared authored helper geometry, not another mechanism controller.
const WallPartition = preload("res://scripts/ember_destructible_wall.gd")
const BreakableProp = preload("res://scripts/ember_breakable_prop.gd")
const StoneFragments = preload("res://prefabs/items/lake_anchor_fragments.tscn")
const ShotTarget = preload("res://scripts/ember_mechanism_shot_target.gd")
static func object_for(target: Node3D) -> Node3D:
	if target != null and target.has_meta("mechanism_object_path"):
		return target.get_node_or_null(target.get_meta("mechanism_object_path")) as Node3D
	return target

static func bounds(target: Node3D) -> AABB:
	var result := AABB(); var started := false
	var nodes: Array[Node] = [target]; nodes.append_array(target.find_children("*", "MeshInstance3D", true, false))
	for node in nodes:
		if not node is MeshInstance3D or node.mesh == null: continue
		var box: AABB = (target.global_transform.affine_inverse() * node.global_transform) * node.mesh.get_aabb()
		result = result.merge(box) if started else box; started = true
	return result

static func helper_for(target: Node3D, id: String) -> Node3D:
	var object := object_for(target)
	if object == null: return null
	for child in object.get_children():
		if child.get_meta("mechanism_role_id", "") == id: return child as Node3D
	return null

static func generated_body_error(scene: Node3D, target: Node3D) -> String:
	if target.owner == null:
		return "Выбери исходный сохраняемый объект сцены, а не автоматически построенную часть."
	var ancestor := target.get_parent()
	while ancestor != null and ancestor != scene:
		if ancestor is PhysicsBody3D or ancestor.has_meta("mechanism_role_id"):
			return "Выбери исходный объект целиком, вне чужого физического тела или служебной зоны."
		ancestor = ancestor.get_parent()
	var size := bounds(target).size
	if size.x < 0.1 or size.y < 0.1 or size.z < 0.1:
		return "У объекта нет объёмной mesh-геометрии для расчёта зон."
	var bodies: Array[Node] = [target]
	bodies.append_array(target.find_children("*", "PhysicsBody3D", true, false))
	for body in bodies:
		if body is RigidBody3D or body is CharacterBody3D or body is AnimatableBody3D:
			return "Выбери обычный неподвижный объект; подвижным телом уже управляет другая физика."
	return ""

static func shape(parent: Node3D, size: Vector3, center: Vector3) -> void:
	var node := CollisionShape3D.new(); node.name = "Shape"; node.shape = BoxShape3D.new()
	node.shape.size = size.max(Vector3.ONE * 0.1); node.position = center; parent.add_child(node)

static func can_move_target(target: Node) -> bool:
	if not target is Node3D: return false
	if target is AnimatableBody3D: return not target.sync_to_physics
	if target is CollisionObject3D: return false
	return target.find_children("*", "CollisionObject3D", true, false).is_empty()

static func presence_zone_is_valid(target: Node) -> bool:
	return target is Area3D and target.monitoring and target.collision_mask != 0 and target.get_children().any(
		func(child): return child is CollisionShape3D and child.shape != null and not child.disabled
	)

static func make_presence_zone(size: Vector3, center: Vector3) -> Area3D:
	var zone := Area3D.new()
	zone.name = "PresenceZone"
	zone.collision_layer = 0
	zone.collision_mask = 2 | 4
	zone.monitorable = false
	shape(zone, size, center)
	return zone

static func build(target: Node3D, kind: String, id: String) -> Node3D:
	var helper := Node3D.new(); helper.name = "MechanismRole_" + id
	helper.set_meta("mechanism_role_id", id); helper.set_meta("mechanism_role_kind", kind)
	if kind == "destroyed":
		var section := BreakableProp.new()
		section.name = "BreakableSection"
		section.collision_layer = 4
		section.collision_mask = 0
		section.destroyed_flag = "mechanism_destroyed_" + id
		section.fragments = StoneFragments
		section.set_meta("mechanism_object_path", NodePath("../.."))
		helper.add_child(section)
		var local_box := bounds(target)
		shape(section, local_box.size + Vector3.ONE * 0.06, local_box.get_center())
		section.get_node("Shape").name = "BodyShape"
		return helper
	if kind == "presence":
		var local_box := bounds(target)
		var map := target
		while map != null and not map is EmberMapLoader:
			map = map.get_parent() as Node3D
		var unit := float(map.imported_tile_size) if map != null and map.imported_tile_size > 0.0 else 1.0
		var size := local_box.size.max(Vector3(2, 2, 2) * unit)
		var receiver := make_presence_zone(size, Vector3(local_box.get_center().x, local_box.position.y + size.y * 0.5, local_box.get_center().z))
		receiver.set_meta("mechanism_object_path", NodePath("../.."))
		helper.add_child(receiver)
		return helper
	if kind == "shot_target":
		var receiver := ShotTarget.new()
		receiver.name = "ShotZone"
		receiver.collision_layer = ShotTarget.PROJECTILE_LAYER
		receiver.collision_mask = 0
		receiver.monitoring = false
		receiver.monitorable = false
		receiver.set_meta("mechanism_object_path", NodePath("../.."))
		helper.add_child(receiver)
		var face := target.get_node_or_null("Face") as MeshInstance3D
		var hit_box: AABB
		if face != null and face.mesh != null:
			receiver.transform = face.transform
			hit_box = face.mesh.get_aabb()
		else:
			hit_box = bounds(target)
		# Extend slightly in front of an existing solid surface.
		var margin := clampf(hit_box.size.length() * 0.09, 0.02, 1.0)
		shape(receiver, hit_box.size + Vector3.ONE * margin, hit_box.get_center())
		return helper
	var box := bounds(target)
	var body: StaticBody3D = AnimatableBody3D.new() if kind == "door" else StaticBody3D.new()
	body.name = "Body"; body.collision_layer = 1; body.collision_mask = 0
	if body is AnimatableBody3D: body.sync_to_physics = false
	helper.add_child(body); shape(body, box.size, box.get_center())
	var area := Area3D.new(); area.name = "Clearance" if kind == "door" else "PlateZone"
	area.collision_layer = 0; area.collision_mask = 2 | 4 if kind == "plate" else 1 | 2 | 4
	helper.add_child(area)
	if kind == "door":
		shape(area, box.size * Vector3(0.9, 0.95, 1.0) + Vector3(0, 0, 6), box.get_center())
	else:
		var height := maxf(12, box.size.y)
		shape(area, Vector3(box.size.x, height, box.size.z), Vector3(box.get_center().x, box.end.y + height * 0.5 - 0.05, box.get_center().z))
		area.set_meta("mechanism_object_path", NodePath("../.."))
	return helper

static func valid_destruction_target(kind: String, target: Node) -> bool:
	match kind:
		"destroyed":
			return target is StaticBody3D and target.has_method("is_destroyed") and not str(target.get("destroyed_flag")).strip_edges().is_empty()
		"release_rope":
			return target is Area3D and target.has_method("release_anchor") and not str(target.get("cut_flag")).strip_edges().is_empty()
	return true


static func can_author_breakable_section(target: Node3D) -> bool:
	if target == null or target is Marker3D or target.owner == null:
		return false
	var parent := target.get_parent()
	while parent != null:
		if parent is CollisionObject3D or parent.has_meta("mechanism_role_id"): return false
		parent = parent.get_parent()
	var colliders := target.find_children("*", "CollisionObject3D", true, false)
	if target is CollisionObject3D: colliders.push_front(target)
	if colliders.size() != 1: return false
	var collider: Node = colliders[0]
	if not collider is StaticBody3D or collider is AnimatableBody3D or collider.get_script() != null:
		return false
	if not collider.get_children().any(func(child): return child is CollisionShape3D and child.shape != null and not child.disabled):
		return false
	var size := bounds(target).size
	return size.x > 0.02 and size.y > 0.02 and size.z > 0.02

## A single static wall with a closed mesh and its own collision.
static func wall_box(target: Node3D) -> Dictionary:
	if not target is StaticBody3D or target is AnimatableBody3D or target.get_script() != null or target.owner == null:
		return {}
	var visual: MeshInstance3D = null
	var collision: CollisionShape3D = null
	for node in target.get_children():
		if node.has_meta("mechanism_role_id") or node.name == "WallPartition": continue
		if node is MeshInstance3D and node.mesh != null and visual == null:
			visual = node
		elif node is CollisionShape3D and (node.shape is BoxShape3D or node.shape is ConcavePolygonShape3D or node.shape is ConvexPolygonShape3D) and collision == null and not node.disabled:
			collision = node
		elif node is Node3D:
			return {}
	if visual == null or collision == null or not visual.transform.is_equal_approx(collision.transform):
		return {}
	var local_bounds: AABB = visual.mesh.get_aabb()
	var size := local_bounds.size
	if size.y < 0.3 or size.z < 0.02 or size.x < 0.02:
		return {}
	if visual.mesh is BoxMesh and collision.shape is BoxShape3D and not size.is_equal_approx(collision.shape.size):
		return {}
	if not visual.mesh is BoxMesh and collision.shape is BoxShape3D:
		return {}
	var axis := 0 if size.x >= size.z else 2
	if size[axis] < 0.3:
		return {}
	return {"visual": visual, "collision": collision, "size": size, "axis": axis, "center": local_bounds.get_center()}

static func wall_frame(wall: Dictionary) -> Transform3D:
	return wall.visual.global_transform.translated_local(wall.center)

## An asymmetric outline with taller clearance in the middle and a flat base
## when the selected part reaches the ground.
static func breach_outline(opening: Rect2, wall: Dictionary, variant: int) -> PackedVector2Array:
	if opening.size.x < 0.2 or opening.size.y < 0.2: return PackedVector2Array()
	var random := RandomNumberGenerator.new()
	random.seed = 26357 + variant
	var amp := clampf(minf(opening.size.x, opening.size.y) * 0.13, 0.03, 0.34)
	var a := opening.position
	var b := opening.end
	var lower := a.y - 0.045 if is_equal_approx(a.y, -wall.size.y * 0.5) else a.y
	return PackedVector2Array([
		Vector2(a.x + amp * 0.35, lower),
		Vector2(a.x + amp * random.randf_range(0.0, 0.6), a.y + opening.size.y * 0.26),
		Vector2(a.x + amp * random.randf_range(0.3, 1.05), a.y + opening.size.y * 0.61),
		Vector2(a.x + amp * random.randf_range(0.2, 0.75), b.y - amp * 0.95),
		Vector2(a.x + opening.size.x * 0.27, b.y - amp * random.randf_range(0.05, 0.75)),
		Vector2(a.x + opening.size.x * 0.56, b.y - amp * random.randf_range(0.0, 0.45)),
		Vector2(a.x + opening.size.x * 0.79, b.y - amp * random.randf_range(0.3, 1.0)),
		Vector2(b.x - amp * random.randf_range(0.1, 0.65), b.y - amp * 1.22),
		Vector2(b.x - amp * random.randf_range(0.3, 1.25), a.y + opening.size.y * 0.62),
		Vector2(b.x - amp * random.randf_range(0.0, 0.75), a.y + opening.size.y * 0.24),
		Vector2(b.x - amp * 0.46, lower),
	])

static func wall_opening(wall: Dictionary, first: Vector2, second: Vector2) -> Rect2:
	var size: Vector3 = wall.size
	var half := Vector2(size[wall.axis], size.y) * 0.5
	if not first.is_finite() or not second.is_finite(): return Rect2()
	var min_point := first.min(second).clamp(-half, half)
	var max_point := first.max(second).clamp(-half, half)
	return Rect2(min_point, max_point - min_point)

static func wall_openings(target: Node3D, excluding: String) -> Dictionary:
	var outlines := {}
	for child in target.get_children():
		var id := str(child.get_meta("mechanism_role_id", ""))
		if id.is_empty() or id == excluding: continue
		if child.has_meta("wall_outline"):
			outlines[id] = child.get_meta("wall_outline")
		elif child.has_meta("wall_opening"):
			var rect: Rect2 = child.get_meta("wall_opening")
			var start := rect.position - Vector2(0, 0.045)
			outlines[id] = PackedVector2Array([start, Vector2(rect.end.x, start.y),
				rect.end, Vector2(rect.position.x, rect.end.y)])
	return outlines

static func opening_overlaps(outline: PackedVector2Array, outlines: Dictionary) -> bool:
	for previous: PackedVector2Array in outlines.values():
		if not Geometry2D.intersect_polygons(outline, previous).is_empty(): return true
		for i in outline.size():
			for j in previous.size():
				if Geometry2D.segment_intersects_segment(outline[i], outline[(i + 1) % outline.size()],
					previous[j], previous[(j + 1) % previous.size()]) != null:
					return true
	return false

## CSG is temporary. Store one common remainder and one removable solid per opening.
static func bake_wall_partition(wall: Dictionary, outlines: Dictionary, host: Node) -> Dictionary:
	if outlines.is_empty() or not is_instance_valid(host) or not host.is_inside_tree(): return {}
	var visual: MeshInstance3D = wall.visual
	if visual.mesh.get_faces().size() > 90000: return {}
	var remainder := _wall_csg(visual)
	var plugs := {}
	for id in outlines:
		_add_cutter(remainder, wall, outlines[id], CSGShape3D.OPERATION_SUBTRACTION)
		var plug := _wall_csg(visual)
		_add_cutter(plug, wall, outlines[id], CSGShape3D.OPERATION_INTERSECTION)
		plugs[id] = plug
	remainder.hide()
	host.add_child(remainder)
	for plug: CSGMesh3D in plugs.values():
		plug.hide()
		host.add_child(plug)
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	if not is_instance_valid(remainder): return {}
	var mesh := remainder.bake_static_mesh()
	remainder.queue_free()
	var meshes := {}
	for id in plugs:
		var plug: CSGMesh3D = plugs[id]
		meshes[id] = plug.bake_static_mesh()
		plug.queue_free()
	if mesh == null or mesh.get_surface_count() == 0: return {}
	var remaining := _mesh_volume(mesh)
	var original := _mesh_volume(visual.mesh)
	if remaining < 0.00001 or remaining >= original - maxf(original * 0.00001, 0.00001): return {}
	var sum := remaining
	for plug: ArrayMesh in meshes.values():
		if plug == null or plug.get_surface_count() == 0: return {}
		var volume := _mesh_volume(plug)
		if volume < 0.00001: return {}
		sum += volume
	if absf(sum - original) > maxf(original * 0.001, 0.0001): return {}
	return {"remainder": mesh, "plugs": meshes}

static func _wall_csg(visual: MeshInstance3D) -> CSGMesh3D:
	var source := CSGMesh3D.new()
	source.mesh = visual.mesh
	if visual.material_override != null:
		source.material = visual.material_override
	else:
		var overridden := false
		for i in visual.mesh.get_surface_count():
			if visual.get_surface_override_material(i) != null:
				overridden = true
				break
		if overridden:
			var materials := ArrayMesh.new()
			for i in visual.mesh.get_surface_count():
				materials.add_surface_from_arrays(visual.mesh.surface_get_primitive_type(i), visual.mesh.surface_get_arrays(i))
				var material := visual.get_surface_override_material(i)
				materials.surface_set_material(i, material if material != null else visual.mesh.surface_get_material(i))
			source.mesh = materials
	return source

static func _add_cutter(source: CSGMesh3D, wall: Dictionary, outline: PackedVector2Array, operation: int) -> void:
	var cut := CSGPolygon3D.new()
	cut.operation = operation as CSGShape3D.Operation
	cut.polygon = outline
	cut.depth = wall.size[2 - wall.axis] + 0.2
	var depth := cut.depth * 0.5
	if wall.axis == 0:
		cut.position = wall.center + Vector3(0, 0, depth)
	else:
		cut.rotation.y = -PI * 0.5
		cut.position = wall.center - Vector3(depth, 0, 0)
	if source.material != null:
		cut.material = source.material
	elif source.mesh.get_surface_count() > 0:
		cut.material = source.mesh.surface_get_material(0)
	source.add_child(cut)

static func _mesh_volume(mesh: Mesh) -> float:
	var vertices := mesh.get_faces()
	var volume := 0.0
	for i in range(0, vertices.size(), 3):
		volume += vertices[i].dot(vertices[i + 1].cross(vertices[i + 2]))
	return absf(volume / 6.0)

static func build_wall_opening(target: Node3D, id: String, outline: PackedVector2Array) -> Node3D:
	var wall := wall_box(target)
	if wall.is_empty() or outline.size() < 3: return null
	var helper := Node3D.new()
	helper.name = "MechanismRole_" + id
	helper.set_meta("mechanism_role_id", id)
	helper.set_meta("mechanism_role_kind", "destroyed")
	helper.set_meta("wall_outline", outline)
	helper.transform = wall.visual.transform
	var section := BreakableProp.new()
	section.name = "BreakableSection"
	section.collision_layer = 4
	section.collision_mask = 0
	section.destroyed_flag = "mechanism_destroyed_" + id
	section.fragments = StoneFragments
	section.set_meta("mechanism_object_path", NodePath("../.."))
	helper.add_child(section)
	var region := Rect2(outline[0], Vector2.ZERO)
	for point in outline: region = region.expand(point)
	var opening_center: Vector3 = wall.center + _wall_vector(wall.axis, region.get_center(), 0.0)
	var strike := CollisionShape3D.new()
	strike.name = "BodyShape"
	strike.position = opening_center
	var polygon := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for index in Geometry2D.triangulate_polygon(outline):
		var point := outline[index]
		var depth: float = wall.size[2 - wall.axis] * 0.5 + 0.06
		points.append(wall.center + _wall_vector(wall.axis, point, depth) - opening_center)
		points.append(wall.center + _wall_vector(wall.axis, point, -depth) - opening_center)
	polygon.points = points
	strike.shape = polygon
	section.add_child(strike)
	section.set_meta("wall_fragment_size", _wall_vector(wall.axis, region.size, wall.size[2 - wall.axis]))
	section.set_meta("wall_axis", wall.axis)
	return helper

static func build_wall_partition(target: Node3D, baked: Dictionary) -> Node3D:
	var wall := wall_box(target)
	if wall.is_empty() or baked.is_empty(): return null
	var partition := WallPartition.new()
	partition.name = "WallPartition"
	partition.transform = wall.visual.transform
	partition.visual_path = NodePath("../" + str(wall.visual.name))
	partition.collision_path = NodePath("../" + str(wall.collision.name))
	partition.add_child(_partition_piece("Remainder", baked.remainder))
	for id in baked.plugs:
		var plug := _partition_piece(id, baked.plugs[id])
		plug.set_meta("wall_opening_id", id)
		partition.add_child(plug)
	return partition

static func _partition_piece(piece_name: String, mesh: ArrayMesh) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = piece_name
	body.visible = false
	body.collision_layer = 0
	body.collision_mask = 0
	var visual := MeshInstance3D.new()
	visual.name = "Mesh"
	visual.mesh = mesh
	body.add_child(visual)
	var collision := CollisionShape3D.new()
	collision.name = "Shape"
	collision.shape = mesh.create_trimesh_shape()
	body.add_child(collision)
	return body

static func _wall_vector(axis: int, point: Vector2, depth: float) -> Vector3:
	return Vector3(point.x, point.y, depth) if axis == 0 else Vector3(depth, point.y, point.x)

static func is_wall_breach(bound: Node3D) -> bool:
	if bound == null or bound.get_parent() == null: return false
	var role := bound.get_parent()
	return role.has_meta("wall_outline") or role.has_meta("wall_opening")
