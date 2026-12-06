extends Node
## One demand-driven planar capture for local silhouettes on the active water level.

const REFLECTION_LAYER := 1 << 19
const RANGE := 48.0
const MOVING_INTERVAL := 1.0 / 30.0
const STILL_INTERVAL := 1.0 / 12.0

var enabled := false
var test_level := NAN
var frames_rendered := 0
var _source_water: Node
var _subject_roots: Array[Node]
var _actors: Array[Node]
var _viewport: SubViewport
var _camera: Camera3D
var _registered: Dictionary
var _chosen_level := NAN
var _anchor := Vector3.INF
var _elapsed := 1.0
var _last_camera := Transform3D.IDENTITY
var _visible_last_frame := false


func setup(level_owner: Node, props: Node, actors: Array[Node]) -> void:
	_source_water = level_owner
	_subject_roots = [props]
	_actors = actors
	_viewport = SubViewport.new()
	_viewport.name = "NatureReflection"
	_viewport.size = Vector2i(640, 360)
	_viewport.transparent_bg = true
	_viewport.canvas_cull_mask = 0
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.positional_shadow_atlas_size = 0
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.cull_mask = REFLECTION_LAYER
	_camera.environment = Environment.new()
	var source := get_viewport().get_camera_3d()
	if source != null and source.get_world_3d().environment != null:
		_camera.environment = source.get_world_3d().environment.duplicate()
	_camera.environment.background_mode = Environment.BG_CLEAR_COLOR
	_camera.environment.ssr_enabled = false
	_camera.environment.ssao_enabled = false
	_camera.environment.ssil_enabled = false
	_camera.environment.glow_enabled = false
	_viewport.add_child(_camera)
	RenderingServer.global_shader_parameter_set(&"ember_nature_mirror", _viewport.get_texture())


func _exit_tree() -> void:
	_restore_masks()
	RenderingServer.global_shader_parameter_set(&"ember_nature_mirror_plane", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"ember_nature_mirror", null)


func _process(delta: float) -> void:
	if _viewport == null:
		return
	if not enabled or not is_instance_valid(_source_water):
		_disable_capture()
		return
	var source := get_viewport().get_camera_3d()
	if source == null:
		_disable_capture()
		return
	_elapsed += delta
	var interval := STILL_INTERVAL if source.global_transform.is_equal_approx(_last_camera) else MOVING_INTERVAL
	if _elapsed < interval:
		return
	_elapsed = 0.0
	var level := _water_in_view(source)
	if not is_finite(level) or source.global_position.y < level + 0.12:
		_disable_capture()
		return
	if not _anchor.is_finite() or _anchor.distance_squared_to(source.global_position) > 25.0 \
			or not is_finite(_chosen_level) or absf(level - _chosen_level) > 0.48:
		_update_subjects(source.global_position, level)
		_anchor = source.global_position
		_chosen_level = level
	_render(source, _chosen_level)


func _disable_capture() -> void:
	if _visible_last_frame:
		_visible_last_frame = false
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		RenderingServer.global_shader_parameter_set(&"ember_nature_mirror_plane", Vector4.ZERO)


func _water_in_view(source: Camera3D) -> float:
	if is_finite(test_level):
		return test_level
	var runoff: Node = _source_water.get("runoff")
	if not is_instance_valid(runoff):
		return -INF
	# Sample the existing surface along the view, including the low sea plane.
	var size := get_viewport().get_visible_rect().size
	for fractions in [Vector2(0.5, 0.60), Vector2(0.5, 0.81), Vector2(0.29, 0.68), Vector2(0.71, 0.68)]:
		var ray := source.project_ray_normal(size * fractions)
		if ray.y >= -0.035:
			continue
		var origin := source.project_ray_origin(size * fractions)
		for meters in [3.0, 5.0, 9.0, 15.0, 24.0, 37.0]:
			var point := origin + ray * float(meters)
			var surface: float = runoff.surface_at(point)
			if not is_finite(surface) and runoff.bounds.has_point(Vector2(point.x, point.z)):
				continue
			if not is_finite(surface):
				surface = runoff.sea_level
			if absf(surface - point.y) < maxf(0.72, float(meters) * 0.06):
				return surface
	return -INF


func _restore_masks() -> void:
	for mesh: MeshInstance3D in _registered:
		if is_instance_valid(mesh):
			mesh.layers = _registered[mesh]
	_registered.clear()


func _update_subjects(at: Vector3, level: float) -> void:
	_restore_masks()
	for branch in _subject_roots + _actors:
		if not is_instance_valid(branch):
			continue
		for mesh: MeshInstance3D in branch.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null or not mesh.is_visible_in_tree() or mesh.name == &"Water":
				continue
			if Vector2(mesh.global_position.x - at.x, mesh.global_position.z - at.z).length_squared() > RANGE * RANGE:
				continue
			var box := mesh.global_transform * mesh.get_aabb()
			if box.end.y < level + 0.13 or box.position.y < level - 2.4 or box.size.y < 0.15:
				continue
			_registered[mesh] = mesh.layers
			mesh.layers |= REFLECTION_LAYER


func _render(source: Camera3D, level: float) -> void:
	# A right-handed mirror transform is shared with the existing planar study.
	var transform := source.get_camera_transform()
	var basis := transform.basis
	var position := transform.origin
	position.y = 2.0 * level - position.y
	var mirrored := Basis(Vector3(-basis.x.x, basis.x.y, -basis.x.z),
		Vector3(basis.y.x, -basis.y.y, basis.y.z), Vector3(basis.z.x, -basis.z.y, basis.z.z))
	_camera.global_transform = Transform3D(mirrored, position)
	_camera.projection = source.projection
	_camera.fov = source.fov
	_camera.size = source.size
	_camera.keep_aspect = source.keep_aspect
	_camera.near = maxf(0.08, source.near)
	_camera.far = minf(source.far, RANGE * 1.5)
	var clip := _camera.get_camera_projection() * Projection(_camera.get_camera_transform().affine_inverse())
	RenderingServer.global_shader_parameter_set(&"ember_nature_mirror_clip", clip)
	RenderingServer.global_shader_parameter_set(&"ember_nature_mirror_plane", Vector4(level, 0.47, 0.87, RANGE))
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_last_camera = source.global_transform
	_visible_last_frame = true
	frames_rendered += 1
