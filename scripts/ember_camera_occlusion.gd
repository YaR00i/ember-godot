extends RefCounted
## World props opt in with a group on the prop or on an individual mesh.
## Only their presentation fades. Physics, shadow casters and materials stay in place.

const GROUP := &"ember_camera_occluder"
const SAMPLE_INTERVAL := 0.06
const FADE_OUT_SECONDS := 0.22
const RESTORE_SECONDS := 0.30
const HIDDEN_TRANSPARENCY := 0.98

var _next_sample := 0.0
var _occluded: Dictionary[MeshInstance3D, bool] = {}
var _original: Dictionary[MeshInstance3D, float] = {}


func update(camera: Camera3D, actor: EmberPlayer, map: Node3D, dt: float, active: bool,
		fishing_point := Vector3.INF) -> void:
	active = active and is_instance_valid(map) and RenderingServer.get_current_rendering_method() == "forward_plus"
	_next_sample -= dt
	if not active:
		_occluded.clear()
		_next_sample = 0.0
	elif _next_sample <= 0.0:
		_occluded = _find_blockers(camera, actor, map, fishing_point)
		_next_sample = SAMPLE_INTERVAL
	for mesh in _occluded:
		if is_instance_valid(mesh) and not _original.has(mesh):
			_original[mesh] = mesh.transparency
	for mesh in _original.keys():
		if not is_instance_valid(mesh):
			_original.erase(mesh)
			continue
		var original := _original[mesh]
		var blocked := _occluded.has(mesh)
		var faded := maxf(original, HIDDEN_TRANSPARENCY)
		var goal := faded if blocked else original
		var duration := FADE_OUT_SECONDS if blocked else RESTORE_SECONDS
		_set_fade(mesh, move_toward(mesh.transparency, goal, dt * (faded - original) / duration), original)
		if not blocked and is_equal_approx(mesh.transparency, original):
			_original.erase(mesh)


func restore() -> void:
	for mesh in _original:
		if is_instance_valid(mesh):
			_set_fade(mesh, _original[mesh], _original[mesh])
	_original.clear()
	_occluded.clear()


func _set_fade(mesh: MeshInstance3D, transparency: float, original: float) -> void:
	mesh.transparency = transparency
	var geometry := mesh.mesh as ArrayMesh
	if geometry != null and geometry.surface_find_by_name("tree_leaves") >= 0:
		mesh.set_instance_shader_parameter(&"ember_camera_leaf_fade", clampf(transparency - original, 0.0, 1.0))


func _find_blockers(camera: Camera3D, actor: EmberPlayer, map: Node3D, fishing_point: Vector3) -> Dictionary[MeshInstance3D, bool]:
	var hit_meshes: Dictionary[MeshInstance3D, bool] = {}
	var unit := actor.tile_size
	var torso := actor.global_position + Vector3.UP * unit * 0.8
	var head := torso + Vector3.UP * unit * 0.52
	var side := camera.global_basis.x * unit * 0.18
	var subjects: Array[Vector3] = [torso, head, torso - side, torso + side]
	if fishing_point.is_finite():
		var surface := fishing_point + Vector3.UP * 0.18 * unit
		subjects.append_array([surface, surface - side, surface + side, torso.lerp(surface, 0.55)])
	var points: Array[Vector3] = []
	for point: Vector3 in subjects:
		if camera.is_position_in_frustum(point):
			points.append(point)
	if points.is_empty():
		return hit_meshes
	var tree := map.get_tree()
	for prop in tree.get_nodes_in_group(GROUP):
		if not map.is_ancestor_of(prop) or not prop is Node3D or not prop.is_visible_in_tree():
			continue
		var meshes: Array[Node] = []
		if prop is MeshInstance3D:
			meshes.append(prop)
		else:
			meshes = prop.find_children("*", "MeshInstance3D", true, false)
		for child in meshes:
			var mesh := child as MeshInstance3D
			if _blocks_view(mesh, camera, points):
				for part in meshes:
					hit_meshes[part as MeshInstance3D] = true
				break
	return hit_meshes


func _blocks_view(mesh: MeshInstance3D, camera: Camera3D, points: Array[Vector3]) -> bool:
	if mesh.mesh == null or not mesh.is_visible_in_tree() or (mesh.layers & camera.cull_mask) == 0:
		return false
	if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		return false
	var to_local := mesh.global_transform.affine_inverse()
	var bounds := mesh.get_aabb().grow(0.001)
	var triangles: TriangleMesh
	for point in points:
		var screen := camera.unproject_position(point)
		var start := to_local * camera.project_position(screen, camera.near)
		var end := to_local * point
		if bounds.intersects_segment(start, end) == null:
			continue
		if triangles == null:
			triangles = mesh.mesh.generate_triangle_mesh()
			if triangles == null:
				return false
		if not triangles.intersect_segment(start, end).is_empty():
			return true
	return false
