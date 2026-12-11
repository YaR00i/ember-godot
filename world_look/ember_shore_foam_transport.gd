extends Node
## Keeps recent foam in world space while the camera moves between swash sites.

const STEP := preload("res://world_look/ember_shore_foam_transport.gdshader")
const GRID_SIZE := Vector2i(960, 960)
const FIELD_M := 76.8
const ORIGIN_STEP_M := 8.0
const UPDATE_INTERVAL := 1.0 / 32.0
const RESET_AFTER := 0.30
const MAX_WADING_CONTACTS := 8
const STEP_LIFETIME := 1.24
const WAKE_LIFETIME := 2.45
const SEA_FOAM_WIDTH := 27 + 25
const WATER_INPUTS: Array[StringName] = [
	&"runoff_shore_lookup", &"runoff_shore_layout", &"runoff_shore_atlas", &"shore_detail_ground",
	&"shore_detail_enabled", &"ember_levels", &"ember_flow", &"ember_floor", &"ember_sea", &"ember_cell", &"runoff_caustic_frame",
	&"ember_region_ids", &"ember_lake_bounds", &"ember_lake_level",
	&"ember_river_optics_mask", &"wave_a", &"wave_b", &"wave_move_direction_a", &"wave_move_direction_b",
	&"wave_noise_scale_a", &"wave_noise_scale_b", &"wave_time_scale_a", &"wave_time_scale_b",
	&"wave_height_scale",
]

var _surface: ShaderMaterial
var _ground: Terrain3DMaterial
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
var _scatter_look := false
var _stock_optics := false
var _ripples: Array[Dictionary] = []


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


func bind_ground(ground: Terrain3DMaterial) -> void:
	_ground = ground


func _publish_beach_foam(target: Texture2D, frame: Vector4, focus: Vector2) -> void:
	if not is_instance_valid(_ground): return
	_ground.set_shader_param(&"ember_beach_foam_enabled", _stock_optics)
	if not _stock_optics: return
	var tint: Variant = _surface.get_shader_parameter(&"border_color")
	var strength := float(_surface.get_shader_parameter(&"water_foam_strength"))
	if _surface.get_shader_parameter(&"ember_region_optics_enabled"):
		const SEA_COLOR := SEA_FOAM_WIDTH - 2
		const SEA_STRENGTH := SEA_FOAM_WIDTH - 1
		var regions: PackedVector4Array = _surface.get_shader_parameter(&"ember_region_optics")
		if regions.size() > SEA_STRENGTH:
			var sea := regions[SEA_COLOR]
			if sea.w > 0.0: tint = Vector3(sea.x, sea.y, sea.z)
			strength = lerpf(strength, regions[SEA_STRENGTH].x, regions[SEA_STRENGTH].w)
	_ground.set_shader_param(&"ember_beach_foam_history", target)
	_ground.set_shader_param(&"ember_beach_foam_frame", frame)
	_ground.set_shader_param(&"ember_beach_foam_focus", focus)
	_ground.set_shader_param(&"ember_beach_foam_strength", strength)
	_ground.set_shader_param(&"ember_beach_foam_tint", tint)


func set_profiles(profiles: PackedVector4Array) -> void:
	for painter in _passes:
		painter.set_shader_parameter(&"ember_foam_profiles", profiles)
		painter.set_shader_parameter(&"ember_region_motion", _surface.get_shader_parameter(&"ember_region_motion"))


func deposit_foot(at: Vector3, heading: Vector2, radius: float, strength: float,
		depth: float, current: Vector2) -> bool:
	if _previous_time < 0.0:
		return false
	if _stock_optics:
		_append_ripple(at, heading, radius, strength, current, clampf(sqrt(9.81 * depth), 0.75, 1.8))
		return true
	if _foot_count >= MAX_WADING_CONTACTS:
		return false
	_foot_marks[_foot_count] = Vector4(at.x, at.z, radius, strength)
	_foot_headings[_foot_count] = heading
	_foot_count += 1
	return true


func deposit_mover(at: Vector3, heading: Vector2, radius: float, speed: float, current: Vector2) -> bool:
	if not _stock_optics or _previous_time < 0.0:
		return false
	var spread := clampf(0.42 + speed * 0.28, 0.53, 2.1)
	var strength := lerpf(0.18, 0.78, smoothstep(0.18, 4.8, speed))
	_append_ripple(at, heading, radius, strength, current, -spread)
	return true


func _append_ripple(at: Vector3, heading: Vector2, radius: float, strength: float,
		current: Vector2, spread: float) -> void:
	var clock: float = _surface.get_shader_parameter(&"ember_surface_time")
	if _ripples.size() == MAX_WADING_CONTACTS:
		_ripples.pop_front()
	_ripples.append({
		"mark": Vector4(at.x, at.z, radius, strength),
		"motion": Vector4(current.x, current.y, clock, spread),
		"heading": heading,
		"expires": clock + (WAKE_LIFETIME if spread < 0.0 else STEP_LIFETIME),
	})
	_publish_ripples()


func advance(camera: Camera3D, water_time: float, surface_at: Callable) -> void:
	if camera == null or _surface == null:
		return
	var changed := _sync_look()
	if not _ripples.is_empty():
		var clock: float = _surface.get_shader_parameter(&"ember_surface_time")
		var removed := false
		for index in range(_ripples.size() - 1, -1, -1):
			if clock < _ripples[index].expires:
				continue
			_ripples.remove_at(index)
			removed = true
		if removed:
			_publish_ripples()
	var elapsed := water_time - _previous_time
	var clear := changed or _previous_time < 0.0 or elapsed < 0.0 or elapsed > RESET_AFTER
	if _scatter_look and not clear and elapsed < UPDATE_INTERVAL - 0.0001:
		return
	var aim := camera.global_position
	var direction := -camera.global_basis.z
	# An orthographic camera can be far from what it shows. Locate the
	# center ray on the sea plane so the field follows the visible water.
	if direction.y < -0.035 and aim.y > _sea_level:
		aim += direction * ((aim.y - _sea_level) / -direction.y)
	var focus := Vector2(aim.x, aim.z)
	if _scatter_look and direction.y < -0.035:
		focus = _local_water_focus(camera.global_position, direction, focus, surface_at)
	if not _water_bounds.grow(FIELD_M * 0.5).has_point(focus):
		_foot_count = 0
		return
	_surface.set_shader_parameter(&"ember_foam_focus", focus)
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
	if _scatter_look:
		var pinned: Variant = _surface.get_shader_parameter(&"ember_river_probe_time")
		var wave_time: Variant = _surface.get_shader_parameter(&"ember_surface_time")
		if pinned != null and float(pinned) >= 0.0:
			wave_time = pinned
		painter.set_shader_parameter(&"visible_wave_time", wave_time)
	painter.set_shader_parameter(&"foot_count", _foot_count)
	if _foot_count > 0:
		painter.set_shader_parameter(&"foot_marks", _foot_marks)
		painter.set_shader_parameter(&"foot_headings", _foot_headings)
	_foot_count = 0
	_targets[write_index].render_target_update_mode = SubViewport.UPDATE_ONCE

	_surface.set_shader_parameter(&"ember_foam_frame", frame)
	_surface.set_shader_parameter(&"ember_foam_history", _targets[write_index].get_texture())
	_surface.set_shader_parameter(&"ember_live_foam", true)
	_publish_beach_foam(_targets[write_index].get_texture(), frame, focus)
	_read_index = write_index
	_previous_time = water_time
	_previous_frame = frame


func _sync_look() -> bool:
	var enabled: bool = _surface.get_shader_parameter(&"ember_scatter_water_look") == true
	var stock: bool = _surface.get_shader_parameter(&"ember_scatter_stock_optics") == true
	if enabled == _scatter_look and stock == _stock_optics:
		return false
	_scatter_look = enabled
	if stock != _stock_optics:
		_stock_optics = stock
		if not stock and is_instance_valid(_ground):
			_ground.set_shader_param(&"ember_beach_foam_enabled", false)
		_ripples.clear()
		_publish_ripples()
	for painter in _passes:
		painter.set_shader_parameter(&"ember_scatter_water_look", enabled)
		painter.set_shader_parameter(&"ember_scatter_stock_optics", stock)
		painter.set_shader_parameter(&"ember_scatter_foam_noise",
			_surface.get_shader_parameter(&"ember_scatter_foam_noise"))
		painter.set_shader_parameter(&"ember_scatter_foam_lace",
			_surface.get_shader_parameter(&"ember_scatter_foam_lace"))
	return true


func _publish_ripples() -> void:
	_surface.set_shader_parameter(&"ember_step_count", _ripples.size())
	if _ripples.is_empty():
		return
	var marks := PackedVector4Array()
	var motions := PackedVector4Array()
	var headings := PackedVector2Array()
	marks.resize(MAX_WADING_CONTACTS)
	motions.resize(MAX_WADING_CONTACTS)
	headings.resize(MAX_WADING_CONTACTS)
	var area: Rect2
	for index in _ripples.size():
		var ripple := _ripples[index]
		marks[index] = ripple.mark
		motions[index] = ripple.motion
		headings[index] = ripple.heading
		var point := Vector2(marks[index].x, marks[index].y)
		var wake := motions[index].w < 0.0
		var lifetime := WAKE_LIFETIME if wake else STEP_LIFETIME
		var drift := Vector2(motions[index].x, motions[index].y) * lifetime
		var reach := marks[index].z + absf(motions[index].w) * lifetime + (3.2 if wake else 0.42)
		var extent := Rect2(point.min(point + drift), drift.abs()).grow(reach)
		area = extent if index == 0 else area.merge(extent)
	_surface.set_shader_parameter(&"ember_step_marks", marks)
	_surface.set_shader_parameter(&"ember_step_motion", motions)
	_surface.set_shader_parameter(&"ember_step_heading", headings)
	_surface.set_shader_parameter(&"ember_step_area", Vector4(area.position.x, area.position.y, area.end.x, area.end.y))


func _local_water_focus(origin: Vector3, direction: Vector3, fallback: Vector2, surface_at: Callable) -> Vector2:
	# The sea plane can put the foam atlas beyond an elevated lake.
	var lake_bounds: Variant = _surface.get_shader_parameter(&"ember_lake_bounds")
	var saved_level: Variant = _surface.get_shader_parameter(&"ember_lake_level")
	var lake_level: float = _sea_level if saved_level == null else float(saved_level)
	if lake_bounds is Vector4 and lake_level > _sea_level + 0.32 and lake_level < origin.y:
		var point := origin + direction * ((lake_level - origin.y) / direction.y)
		var lake := Rect2(Vector2(lake_bounds.x, lake_bounds.y),
			Vector2(lake_bounds.z - lake_bounds.x, lake_bounds.w - lake_bounds.y))
		var xz := Vector2(point.x, point.z)
		if lake.grow(4.0).has_point(xz):
			return xz
	for distance: float in [7.0, 15.0, 26.0, 41.0, 62.0]:
		var level: float = surface_at.call(origin + direction * distance)
		if not is_finite(level) or level <= _sea_level + 0.32 or level >= origin.y:
			continue
		var hit := origin + direction * ((level - origin.y) / direction.y)
		var surface: float = surface_at.call(hit)
		if is_finite(surface) and absf(level - surface) < 0.7:
			return Vector2(hit.x, hit.z)
	return fallback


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
