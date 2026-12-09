extends Node
## Keeps recent foam in world space while the camera moves between swash sites.

const STEP := preload("res://world_look/ember_shore_foam_transport.gdshader")
const GRID_SIZE := Vector2i(960, 960)
const FIELD_M := 76.8
const ORIGIN_STEP_M := 8.0
const UPDATE_INTERVAL := 1.0 / 32.0
const RESET_AFTER := 0.30
const MAX_WADING_CONTACTS := 8
const SEA_FOAM_WIDTH := 27 + 25
const WATER_INPUTS: Array[StringName] = [
	&"runoff_shore_lookup", &"runoff_shore_layout", &"runoff_shore_atlas", &"shore_detail_ground",
	&"shore_detail_enabled", &"ember_levels", &"ember_flow", &"ember_floor", &"ember_sea", &"runoff_caustic_frame",
	&"ember_region_ids", &"ember_lake_bounds", &"ember_lake_level",
]

var _surface: ShaderMaterial
var _water_bounds: Rect2
var _sea_level := 0.0
var _targets: Array[SubViewport] = []
var _passes: Array[ShaderMaterial] = []
var _read_index := 0
var _previous_frame := Vector4(0.0, 0.0, FIELD_M, FIELD_M)
var _previous_time := -1.0
var _foot_marks := PackedVector4Array()
var _foot_headings := PackedVector2Array()
var _foot_count := 0


func bind_water(surface: ShaderMaterial, water_bounds: Rect2) -> void:
	_surface = surface
	_water_bounds = water_bounds
	_sea_level = float(_surface.get_shader_parameter(&"ember_sea"))
	if _targets.is_empty():
		_foot_marks.resize(MAX_WADING_CONTACTS)
		_foot_headings.resize(MAX_WADING_CONTACTS)
		for i in 2:
			_build_pass()
	for painter in _passes:
		for key in WATER_INPUTS:
			painter.set_shader_parameter(key, _surface.get_shader_parameter(key))
	_surface.set_shader_parameter(&"ember_live_foam", _previous_time >= 0.0)
	_surface.set_shader_parameter(&"ember_foam_frame", _previous_frame)
	_surface.set_shader_parameter(&"ember_foam_history", _targets[_read_index].get_texture())


func set_profiles(profiles: PackedVector4Array) -> void:
	for painter in _passes:
		painter.set_shader_parameter(&"ember_foam_profiles", profiles)


func deposit_foot(at: Vector3, heading: Vector2, radius: float, strength: float) -> bool:
	if _previous_time < 0.0 or _foot_count >= MAX_WADING_CONTACTS:
		return false
	_foot_marks[_foot_count] = Vector4(at.x, at.z, radius, strength)
	_foot_headings[_foot_count] = heading
	_foot_count += 1
	return true


func advance(camera: Camera3D, water_time: float) -> void:
	if camera == null or _surface == null:
		return
	var aim := camera.global_position
	var direction := -camera.global_basis.z
	# An orthographic camera can be far from what it shows. Locate the
	# center ray on the sea plane so the field follows the visible water.
	if direction.y < -0.035 and aim.y > _sea_level:
		aim += direction * ((aim.y - _sea_level) / -direction.y)
	var focus := Vector2(aim.x, aim.z)
	if not _water_bounds.grow(FIELD_M * 0.5).has_point(focus):
		_foot_count = 0
		return
	_surface.set_shader_parameter(&"ember_foam_focus", focus)
	var elapsed := water_time - _previous_time
	var clear := _previous_time < 0.0 or elapsed < 0.0 or elapsed > RESET_AFTER
	if not clear and elapsed < UPDATE_INTERVAL - 0.0001:
		return

	var origin := focus.snapped(Vector2.ONE * ORIGIN_STEP_M) - Vector2.ONE * (FIELD_M * 0.5)
	var frame := Vector4(origin.x, origin.y, FIELD_M, FIELD_M)
	var write_index := 1 - _read_index
	var painter := _passes[write_index]
	painter.set_shader_parameter(&"clear_state", clear)
	painter.set_shader_parameter(&"step_seconds", minf(elapsed, 0.11) if not clear else UPDATE_INTERVAL)
	painter.set_shader_parameter(&"foam_frame", frame)
	painter.set_shader_parameter(&"previous_frame", _previous_frame)
	painter.set_shader_parameter(&"previous_foam", _targets[_read_index].get_texture())
	painter.set_shader_parameter(&"foam_line_width", _foam_width())
	painter.set_shader_parameter(&"foot_count", _foot_count)
	if _foot_count > 0:
		painter.set_shader_parameter(&"foot_marks", _foot_marks)
		painter.set_shader_parameter(&"foot_headings", _foot_headings)
	_foot_count = 0
	_targets[write_index].render_target_update_mode = SubViewport.UPDATE_ONCE

	_surface.set_shader_parameter(&"ember_foam_frame", frame)
	_surface.set_shader_parameter(&"ember_foam_history", _targets[write_index].get_texture())
	_surface.set_shader_parameter(&"ember_live_foam", true)
	_read_index = write_index
	_previous_time = water_time
	_previous_frame = frame


func _foam_width() -> float:
	var configured: Variant = _surface.get_shader_parameter(&"water_foam_width")
	var base := 1.0 if configured == null else float(configured)
	if not _surface.get_shader_parameter(&"ember_region_optics_enabled"):
		return base
	var regions: PackedVector4Array = _surface.get_shader_parameter(&"ember_region_optics")
	if regions.size() <= SEA_FOAM_WIDTH:
		return base
	var sea := regions[SEA_FOAM_WIDTH]
	return lerpf(base, sea.x, sea.w)


func _build_pass() -> void:
	var target := SubViewport.new()
	target.disable_3d = true
	target.use_hdr_2d = true
	target.transparent_bg = true
	target.size = GRID_SIZE
	target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var draw := ColorRect.new()
	draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw.size = Vector2(GRID_SIZE)
	var painter := ShaderMaterial.new()
	painter.shader = STEP
	draw.material = painter
	target.add_child(draw)
	add_child(target)
	_targets.append(target)
	_passes.append(painter)
