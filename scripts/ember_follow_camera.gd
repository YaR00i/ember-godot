class_name EmberFollowCamera
extends Node3D
## Play follow camera. Same fields as JOI `emberCamera.ts` (iso JRPG).
const CameraTuning := preload("res://scripts/ember_camera_tuning.gd")
const CameraOcclusion := preload("res://scripts/ember_camera_occlusion.gd")
const GrassProfile = preload("res://scripts/ember_grass_profile.gd")
const WHEEL_ZOOM_STEP := 1.14
const WHEEL_ZOOM_MIN := 0.68
const WHEEL_ZOOM_MAX := 1.60
const CLOSE_ZOOM_DISTANCE_M := 0.58
const CLOSE_ZOOM_START_M := 3.4
const PRESET_ZOOM_STEP := 1.22
const SHOULDER_OFFSET_LIMIT := 1.2
const SHOULDER_OFFSET_STEP := 0.1
static var comparison_enabled := false
enum View { AUTO = -1, ISO, REAR, SIDE, SHOT }
const CAMERA_KEYS := {KEY_5: View.AUTO, KEY_6: View.ISO, KEY_7: View.REAR, KEY_8: View.SIDE}
const VIEW_NAMES := {View.AUTO: "Авто", View.ISO: "Изометрия", View.REAR: "Сзади", View.SIDE: "Сбоку", View.SHOT: "Кадр сцены"}

var camera_test_keys := false
var _manual_view := View.AUTO
var _close_test_yaw := 0.0
var _rear_pitch := 0.0
const MIN_REAR_PITCH := -0.62
const MAX_REAR_PITCH := 0.58
var _camera_zones: Array[Area3D] = []
var _camera_zone: Area3D
var _camera_heading := Vector3.FORWARD
var _camera_view := View.AUTO
var _camera_blend_clock := 0.0
var _camera_blend_duration := 0.0
var _camera_from_local := Transform3D.IDENTITY
var _camera_from_fixed := false
var _camera_from_fov := 40.0
var _replay_camera_transition := false
var _camera_test_label: Label
var _tuning_panel: Control
var _preview_zone: Area3D
const LIVE_TUNING_PATH := "user://ember_camera_tuning.cfg"
const LIVE_FIELDS := {
	"fov": ["FOV · 0 по умолчанию", 0.0, 100.0, 1.0, 0.0],
	"distance": ["Дистанция · 0 штатная", 0.0, 36.0, 0.1, 0.0],
	"height": ["Сдвиг по высоте, м", -2.0, 4.0, 0.05, 0.0],
	"pitch": ["Наклон кадра, °", -35.0, 35.0, 0.5, 0.0],
	"sensitivity": ["Скорость поворота", 0.2, 2.5, 0.05, 1.0],
}
var _live_profiles := {}

@export var fov := 40.0
@export var follow_distance := 120.0
@export var polar_angle := 0.95
@export var close_polar_angle := 0.0
@export var yaw := 0.785398
@export var look_height := 6.0
@export var pitch_lock := true
@export var polar_min := 0.35
@export var polar_max := 1.35
@export var mouse_sensitivity := 1.0
@export var cam_near := 1.0
@export var cam_far := 5000.0
## Only upward height changes lag; horizontal follow and descent stay direct.
@export var ascent_response := 8.0

var authored_camera: Camera3D
var occlusion_map: Node3D
var _occlusion := CameraOcclusion.new()
var authored_anchor: Vector3
var _authored_offset: Vector3
var _authored_basis: Basis
var _authored_yaw: float
var _authored_fov: float
var _authored_size: float
var _authored_projection: Camera3D.ProjectionType
var _authored_near: float
var _authored_depth := 0.0
var _zoom_step := 0
var _zoom_scale := 1.0
var _interior_distance := 0.0
var _interior_polar := 0.38
var _interior_weight := 0.0
var _interior_active := false
var target: Node3D
var _cam: Camera3D
var _applied_fov := -1.0
var _applied_near := -1.0
var _applied_far := -1.0
var _height_initialized := false
var _exploration_zoom_enabled := false
var _exploration_zoom := 1.0
var _min_exploration_zoom := WHEEL_ZOOM_MIN
var _exploration_units_per_metre := 1.0
var _preset_zoom_targets := {View.AUTO: 1.0, View.ISO: 1.0, View.REAR: 1.0, View.SIDE: 1.0}
var _preset_zoom := 1.0
var _leader_change_pending := false
var _leader_blend_offset := Vector3.ZERO
var _leader_blend_duration := 0.0
var _leader_blend_elapsed := 0.0

func apply_exploration_framing(base_fov: float, distance: float, polar: float, units_per_metre: float, min_zoom := WHEEL_ZOOM_MIN) -> void:
	_exploration_zoom_enabled = true
	_exploration_units_per_metre = units_per_metre
	_min_exploration_zoom = clampf(min_zoom, 0.05, 1.0)
	_exploration_zoom = maxf(_exploration_zoom, _min_exploration_zoom)
	fov = base_fov
	follow_distance = distance
	polar_angle = polar
	if comparison_enabled:
		var profile := GrassProfile.settings()
		fov = profile.camera_fov
		follow_distance = float(profile.camera_distance) * units_per_metre
		polar_angle = deg_to_rad(profile.camera_polar)
var _follow_height := 0.0
var _last_target_position := Vector3.ZERO
var _height_target: Node3D
var wing_flight_view := false
var pipe_forward := Vector3.ZERO
var _pipe_anchor: Node3D
var _pipe_route: Node3D
var _pipe_approach: Node3D
var _pipe_elapsed := 0.0
var _pipe_weight := 0.0
var _pipe_pose := Transform3D.IDENTITY
## Session framing: screen-right and world-up offsets in world units.
var look_offset := Vector2.ZERO
var flight_framing_scale := 1.0
var _flight_lens_active := false
var _flight_fov := 72.0
var _flight_initialized := false
var _flight_orientation := Quaternion.IDENTITY
var _flight_offset := Vector3(0, 2.4, 10)
var _flight_last_position := Vector3.ZERO
var _flight_orbit := Vector2.ZERO
var _flight_mouse_orbit := Vector2.ZERO
const FLIGHT_TUNING := {
	"lag_seconds": Vector4(0.04, 0.65, 0.01, 0.14),
	"lag_angle_deg": Vector4(0, 35, 1, 14),
	"push_shift": Vector4(0, 4, 0.1, 1.5),
	"pull_shift": Vector4(0, 4, 0.1, 1.8),
	"return_seconds": Vector4(0.1, 1.2, 0.05, 0.285),
	"speed_fov": Vector4(0, 25, 1, 14),
	"look_angle_deg": Vector4(30, 130, 5, 100),
}
var flight_tuning := flight_defaults()

static func flight_defaults() -> Dictionary:
	var values := {}
	for key in FLIGHT_TUNING:
		values[key] = FLIGHT_TUNING[key].w
	return values

static func sanitize_flight(values: Dictionary) -> Dictionary:
	var result := flight_defaults()
	for key in FLIGHT_TUNING:
		var value: Variant = values.get(key)
		if typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)):
			result[key] = clampf(float(value), FLIGHT_TUNING[key].x, FLIGHT_TUNING[key].y)
	return result

func configure_flight(values: Dictionary) -> void:
	flight_tuning = sanitize_flight(values)



func view_camera() -> Camera3D:
	return _cam


func has_exploration_test_presets() -> bool:
	return camera_test_keys and _exploration_zoom_enabled


func movement_yaw() -> float:
	if _close_test_view():
		return _close_test_yaw + PI * 0.5 if _manual_view == View.SIDE else _close_test_yaw
	return yaw


func _close_test_view() -> bool:
	return has_exploration_test_presets() and _manual_view in [View.REAR, View.SIDE]


func shoulder_offset_metres() -> float:
	return look_offset.x / _exploration_units_per_metre


func set_shoulder_offset_metres(metres: float) -> void:
	look_offset.x = clampf(metres, -SHOULDER_OFFSET_LIMIT, SHOULDER_OFFSET_LIMIT) * _exploration_units_per_metre
	_update_camera_test_label()


func set_interior_view(distance: float, polar: float) -> void:
	_interior_active = distance > 0.0
	if _interior_active:
		_interior_distance = distance
		_interior_polar = polar


func _ready() -> void:
	_load_live_camera()
	if is_instance_valid(authored_camera):
		_cam = authored_camera
		_authored_fov = _cam.fov
		_authored_size = _cam.size
		_authored_projection = _cam.projection
		_authored_near = _cam.near
		_authored_basis = _cam.global_basis
		var back := _authored_basis.z.normalized()
		_authored_offset = _cam.global_position - authored_anchor
		_authored_depth = maxf(back.dot(_authored_offset), _cam.near + 0.01)
		if _authored_projection != Camera3D.PROJECTION_FRUSTUM:
			# Preserve the authored depth and aim through the live actor.
			_authored_offset = back * _authored_depth + Vector3.UP * look_height
		_cam.global_position = target.global_position + _authored_offset
		_authored_yaw = atan2(back.x, back.z)
		yaw = _authored_yaw
		_cam.make_current()
		add_to_group("ember_follow_camera")
		_install_camera_test_label()
		return
	_cam = Camera3D.new()
	_cam.name = "Camera3D"
	_cam.current = true
	add_to_group("ember_follow_camera")
	add_child(_cam)
	_apply_lens()
	_camera_heading = Vector3(-sin(yaw), 0.0, -cos(yaw))
	_install_camera_test_label()


func camera_test_overlay() -> CanvasLayer:
	return _camera_test_label.get_parent() as CanvasLayer if is_instance_valid(_camera_test_label) else null


func _install_camera_test_label() -> void:
	if camera_test_keys:
		var overlay := CanvasLayer.new()
		add_child(overlay)
		_camera_test_label = Label.new()
		_camera_test_label.position = Vector2(16, 124)
		_camera_test_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_camera_test_label.add_theme_constant_override("outline_size", 5)
		overlay.add_child(_camera_test_label)
		_update_camera_test_label()


var _fishing_point := Vector3.INF
var _fishing_weight := 0.0
var _fishing_pose := Transform3D.IDENTITY
var _fishing_needs_frame := false
var _fishing_lift_framing := 0.0
var _fishing_lift_tip := Vector3.INF


func set_fishing_view(point: Vector3) -> void:
	if point.is_finite() and (not _fishing_point.is_finite() or point.distance_squared_to(_fishing_point) > 0.09):
		_fishing_needs_frame = true
	_fishing_point = point
	if not point.is_finite(): _fishing_lift_framing = 0.0


func set_fishing_lift_framing(weight: float, rod_tip: Vector3) -> void:
	_fishing_lift_framing = clampf(weight, 0.0, 1.0)
	_fishing_lift_tip = rod_tip


func _unhandled_input(event: InputEvent) -> void:
	if _fishing_point.is_finite(): return
	if camera_test_keys and event is InputEventKey and event.pressed and not event.echo:
		var focus_control := get_viewport().gui_get_focus_owner()
		if focus_control is LineEdit:
			return
		if event.physical_keycode == KEY_9 and _can_use_camera_keys():
			toggle_tuning()
			get_viewport().set_input_as_handled()
			return
		if CAMERA_KEYS.has(event.physical_keycode) and _can_use_camera_keys():
			select_tuning_view(CAMERA_KEYS[event.physical_keycode])
			get_viewport().set_input_as_handled()
			return
		if has_exploration_test_presets() and _manual_view == View.REAR and _can_use_camera_keys() \
				and event.physical_keycode in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT]:
			var step := -SHOULDER_OFFSET_STEP if event.physical_keycode == KEY_BRACKETLEFT else SHOULDER_OFFSET_STEP
			set_shoulder_offset_metres(shoulder_offset_metres() + step)
			get_viewport().set_input_as_handled()
			return
	if current_camera_view() == View.AUTO and (not pipe_forward.is_zero_approx() or is_instance_valid(_pipe_approach)):
		return
	if wing_flight_view:
		if target is EmberPlayer and target.is_physics_processing() and event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_flight_mouse_orbit += event.relative * 0.004
			var limit := Vector2(deg_to_rad(flight_tuning.look_angle_deg), deg_to_rad(55.0))
			_flight_mouse_orbit = _flight_mouse_orbit.clamp(-limit, limit)
		return
	var view := current_camera_view()
	var preset_zoom := _uses_preset_zoom(view)
	if _exploration_zoom_enabled and (preset_zoom or (view == View.AUTO and not is_instance_valid(authored_camera))) \
			and _cam == get_viewport().get_camera_3d() and _can_use_camera_keys() and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var direction := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			var steps: float = event.factor if event.factor > 0.0 else 1.0
			if preset_zoom:
				var min_zoom := CLOSE_ZOOM_DISTANCE_M * _exploration_units_per_metre / _preset_base_distance(view)
				var current_zoom := maxf(_preset_zoom_targets[view], min_zoom)
				_preset_zoom_targets[view] = clampf(current_zoom * pow(PRESET_ZOOM_STEP, direction * steps), min_zoom, WHEEL_ZOOM_MAX)
			else:
				_exploration_zoom = clampf(_exploration_zoom * pow(WHEEL_ZOOM_STEP, direction * steps), _min_exploration_zoom, WHEEL_ZOOM_MAX)
			get_viewport().set_input_as_handled()
			return
	var zoom_in := event.is_action_pressed(&"camera_zoom_in")
	if (zoom_in or event.is_action_pressed(&"camera_zoom_out")) and current_camera_view() == View.AUTO \
			and _can_use_camera_keys() and _cam.projection != Camera3D.PROJECTION_FRUSTUM:
		_zoom_step = clampi(_zoom_step + (1 if zoom_in else -1), -3, 3)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0 and _can_use_camera_keys():
		var sensitivity := mouse_sensitivity * live_camera_value("sensitivity", _manual_view)
		var turn: float = event.relative.x * 0.005 * sensitivity
		var tuning_pitch := is_instance_valid(_tuning_panel) and _tuning_panel.visible and has_exploration_test_presets()
		if tuning_pitch:
			var pitch: float = live_camera_value("pitch", _manual_view) + event.relative.y * sensitivity * 0.22
			set_live_camera_value("pitch", _manual_view, pitch)
		if _close_test_view():
			_close_test_yaw -= turn
			if _manual_view == View.REAR and not tuning_pitch:
				_rear_pitch = clampf(_rear_pitch + event.relative.y * 0.005 * sensitivity,
					MIN_REAR_PITCH, MAX_REAR_PITCH)
			get_viewport().set_input_as_handled()
			return
		yaw -= turn
		if not tuning_pitch and not pitch_lock and not is_instance_valid(authored_camera):
			polar_angle = clampf(
				polar_angle + event.relative.y * 0.005 * mouse_sensitivity,
				polar_min,
				polar_max,
			)


func _process(dt: float) -> void:
	if not is_instance_valid(target) or _cam == null:
		_occlusion.restore()
		return
	var framing_weight := 1.0 - exp(-10.0 * maxf(dt, 0.0))
	_zoom_scale = lerpf(_zoom_scale, pow(0.86, _zoom_step), framing_weight)
	_interior_weight = lerpf(_interior_weight, 1.0 if _interior_active else 0.0, framing_weight)
	if has_exploration_test_presets():
		_preset_zoom = lerpf(_preset_zoom, _preset_zoom_targets[_manual_view], framing_weight)
	if _flight_lens_active and not wing_flight_view:
		_applied_fov = -1.0
		_flight_lens_active = false
	if wing_flight_view:
		_occlusion.restore()
		_apply_lens()
		_update_wing_flight(dt, _read_flight_look())
		return
	_flight_initialized = false
	var look := target.global_position + Vector3(0.0, look_height + look_offset.y, 0.0)
	if not has_exploration_test_presets():
		look += Vector3(cos(yaw), 0.0, -sin(yaw)) * look_offset.x
	var moved_down := _height_initialized and target.global_position.y < _last_target_position.y - 0.0001
	var teleported := _height_initialized and target.global_position.distance_to(_last_target_position) > follow_distance * 0.25
	if not _height_initialized or target != _height_target or teleported:
		_follow_height = look.y
		_height_initialized = true
	elif moved_down:
		# Follow descent directly without suddenly erasing an unfinished ascent
		# lag (including tiny capsule recovery corrections on the upper tread).
		_follow_height = minf(look.y, _follow_height + target.global_position.y - _last_target_position.y)
	elif look.y > _follow_height:
		_follow_height = lerpf(_follow_height, look.y, 1.0 - exp(-ascent_response * maxf(dt, 0.0)))
		if look.y - _follow_height < 0.0001:
			_follow_height = look.y
	else:
		_follow_height = look.y
	_height_target = target
	_last_target_position = target.global_position
	look.y = _follow_height
	var view := current_camera_view()
	var preset_auto := view == View.AUTO and _uses_preset_zoom(view)
	if is_instance_valid(authored_camera) and _manual_view == View.AUTO and _interior_weight < 0.001:
		var orbit := Basis(Vector3.UP, yaw - _authored_yaw)
		var pose := Transform3D(orbit * _authored_basis, target.global_position + orbit * _authored_offset)
		if preset_auto:
			pose.origin += pose.basis.z * (_preset_distance(View.AUTO) - _authored_depth)
		var lens := _authored_fov
		if preset_auto and _authored_projection == Camera3D.PROJECTION_ORTHOGONAL:
			lens = rad_to_deg(2.0 * atan(_authored_size / (2.0 * _authored_depth)))
		_render_camera_view(pose, lens, dt, pose)
		return
	var outdoor_polar := polar_angle
	if close_polar_angle > 0.0 and view == View.AUTO and not comparison_enabled:
		var ratio := _preset_zoom if preset_auto else _exploration_zoom
		var close_weight := 1.0 - smoothstep(0.77, 1.0, ratio)
		outdoor_polar = lerpf(outdoor_polar, close_polar_angle, close_weight)
	var polar := lerpf(clampf(outdoor_polar, polar_min, polar_max), _interior_polar, _interior_weight)
	var distance := lerpf(follow_distance, _interior_distance, _interior_weight)
	var dir := Vector3(
		sin(polar) * sin(yaw),
		cos(polar),
		sin(polar) * cos(yaw),
	)
	distance = _preset_distance(View.AUTO) if preset_auto else distance * lerpf(_exploration_zoom, 1.0, _interior_weight)
	var walk_pose := Transform3D(Basis.IDENTITY, look + dir * distance).looking_at(look)
	_update_pipe_blend(walk_pose, dt)


func reset_follow_height() -> void:
	_height_initialized = false
	_flight_initialized = false
	_leader_change_pending = false
	_leader_blend_duration = 0.0


func exploration_view_snapshot() -> Dictionary:
	return {
		"view": _manual_view, "yaw": yaw, "polar": polar_angle,
		"rearYaw": _close_test_yaw, "rearPitch": _rear_pitch, "lookOffset": look_offset,
		"zoom": _exploration_zoom, "zoomStep": _zoom_step, "presetZoom": _preset_zoom_targets.duplicate(),
	}


func restore_exploration_view(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	_manual_view = snapshot.view
	yaw = snapshot.yaw
	polar_angle = snapshot.polar
	_close_test_yaw = snapshot.rearYaw
	_rear_pitch = snapshot.rearPitch
	look_offset = snapshot.lookOffset
	_exploration_zoom = snapshot.zoom
	_zoom_step = snapshot.zoomStep
	_zoom_scale = pow(0.86, _zoom_step)
	_preset_zoom_targets = snapshot.presetZoom
	_preset_zoom = _preset_zoom_targets.get(_manual_view, 1.0)
	_update_camera_test_label()
	reset_follow_height()
	_process(0.0)
	_camera_blend_clock = _camera_blend_duration
	_process(0.0)


func prepare_battle_return_view() -> void:
	reset_follow_height()
	_process(0.0)


func follow_new_leader(distance_in_blocks: float) -> void:
	reset_follow_height()
	# Long cuts avoid an unreadable flyover and give terrain streaming the new focus.
	if distance_in_blocks > 8.0:
		return
	_leader_change_pending = true
	_leader_blend_duration = lerpf(0.28, 0.5, clampf(distance_in_blocks / 5.0, 0.0, 1.0))


func _blend_leader_change(pose: Transform3D, dt: float) -> Transform3D:
	if _leader_change_pending:
		_leader_blend_offset = _cam.global_position - pose.origin
		_leader_blend_elapsed = 0.0
		_leader_change_pending = false
	if _leader_blend_duration > 0.0:
		var progress := smoothstep(0.0, _leader_blend_duration, _leader_blend_elapsed)
		pose.origin += _leader_blend_offset * (1.0 - progress)
		_leader_blend_elapsed += dt
		if progress >= 1.0:
			_leader_blend_duration = 0.0
	return pose


func set_pipe_view(route: Node3D, anchor: Node3D = null) -> void:
	_pipe_route = route
	pipe_forward = route.pipe_forward() if is_instance_valid(route) else Vector3.ZERO
	_pipe_anchor = anchor
	_pipe_elapsed = 0.0


func set_pipe_approach(route: Node3D) -> void:
	_pipe_approach = route


func clear_pipe_approach(route: Node3D) -> void:
	if _pipe_approach == route:
		_pipe_approach = null


func _update_pipe_blend(walk_pose: Transform3D, dt: float) -> void:
	var riding := is_instance_valid(_pipe_route)
	var route := _pipe_route if riding else _pipe_approach
	var active := is_instance_valid(route)
	var previous_weight := _pipe_weight
	_pipe_weight = move_toward(_pipe_weight, 1.0 if active else 0.0, dt / 0.6)
	if active:
		var forward: Vector3 = route.pipe_forward(_pipe_elapsed if riding else 0.0)
		if not forward.is_zero_approx():
			var torso: Vector3 = _pipe_anchor.global_position if riding and is_instance_valid(_pipe_anchor) else route.route_point(0.0) + Vector3.UP * 10.0
			var origin: Vector3 = route.ride_camera_origin(_pipe_elapsed if riding else 0.0, torso)
			var desired := Transform3D(Basis.IDENTITY, origin).looking_at(route.ride_camera_target(_pipe_elapsed if riding else 0.0, torso))
			_pipe_pose = desired if previous_weight == 0.0 else _pipe_pose.interpolate_with(desired, 1.0 - exp(-12.0 * dt))
	var pose := walk_pose.interpolate_with(_pipe_pose, smoothstep(0.0, 1.0, _pipe_weight))
	var default_fov := lerpf(fov, maxf(fov, 58.0), smoothstep(0.0, 1.0, _pipe_weight))
	_render_camera_view(walk_pose, default_fov, dt, pose)


func set_camera_zone(zone: Area3D, inside: bool) -> void:
	_camera_zones.erase(zone)
	if inside:
		_camera_zones.append(zone)
	_update_camera_test_label()


func current_camera_zone() -> Area3D:
	var best: Area3D = null
	for zone in _camera_zones:
		if is_instance_valid(zone) and (best == null or zone.view_priority >= best.view_priority):
			best = zone
	return best


func set_camera_preview(zone: Area3D) -> void:
	_preview_zone = zone
	_manual_view = View.AUTO
	_update_camera_test_label()



func is_close_follow_view() -> bool:
	return current_camera_view() in [View.REAR, View.SIDE]


func current_camera_view() -> int:
	if _manual_view != View.AUTO:
		return _manual_view
	if is_instance_valid(_preview_zone):
		return _preview_zone.view_mode
	var zone := current_camera_zone()
	return int(zone.view_mode) if zone != null else View.AUTO


func toggle_tuning() -> void:
	if not camera_test_keys or not _can_use_camera_keys(): return
	if not is_instance_valid(_tuning_panel):
		_tuning_panel = CameraTuning.new()
		_tuning_panel.setup(self)
	_tuning_panel.toggle()


func tuning_view() -> int:
	return _manual_view


func select_tuning_view(view: int) -> void:
	if view not in [View.AUTO, View.ISO, View.REAR, View.SIDE] or not _can_use_camera_keys(): return
	if view == _manual_view:
		if view == View.AUTO: _preview_zone = null
		return
	_preview_zone = null
	_manual_view = view
	if _close_test_view():
		var behind := -(target as EmberPlayer).view_facing()
		_close_test_yaw = atan2(behind.x, behind.z)
	_update_camera_test_label()


func live_camera_value(field: String, view: int) -> float:
	return float(_live_profiles.get(view, {}).get(field, LIVE_FIELDS[field][4]))


func set_live_camera_value(field: String, view: int, value: float) -> void:
	if not LIVE_FIELDS.has(field) or not is_finite(value): return
	var spec: Array = LIVE_FIELDS[field]
	value = clampf(value, spec[1], spec[2])
	if field == "fov" and value > 0.0: value = maxf(20.0, value)
	if field == "distance" and value > 0.0: value = maxf(0.65, value)
	var profile: Dictionary = _live_profiles.get(view, {})
	if is_equal_approx(value, float(spec[4])):
		profile.erase(field)
	else:
		profile[field] = value
	if profile.is_empty(): _live_profiles.erase(view)
	else: _live_profiles[view] = profile


func reset_live_camera(view: int) -> void:
	_live_profiles.erase(view)


func _load_live_camera() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(LIVE_TUNING_PATH) != OK: return
	for view in [View.AUTO, View.ISO, View.REAR, View.SIDE]:
		for field: String in LIVE_FIELDS:
			var value: Variant = cfg.get_value(str(view), field, LIVE_FIELDS[field][4])
			if value is float or value is int: set_live_camera_value(field, view, float(value))


func save_live_camera() -> Error:
	var cfg := ConfigFile.new()
	for view in _live_profiles:
		for field in _live_profiles[view]:
			cfg.set_value(str(view), field, _live_profiles[view][field])
	return cfg.save(LIVE_TUNING_PATH)


func _apply_live_framing(desired: Transform3D, view: int, preset: bool) -> Transform3D:
	var height := live_camera_value("height", _manual_view) * _exploration_units_per_metre
	var pitch := live_camera_value("pitch", _manual_view)
	var distance := 0.0 if preset else live_camera_value("distance", _manual_view)
	if is_zero_approx(height) and is_zero_approx(pitch) and is_zero_approx(distance): return desired
	var back := desired.basis.z
	var focus := target.global_position + Vector3.UP * look_height
	var radius := maxf(0.26 * _exploration_units_per_metre, (desired.origin - focus).dot(back))
	if preset: radius = minf(radius, _preset_distance(view))
	var aim := desired.origin - back * radius + Vector3.UP * height
	if distance > 0.0: radius = distance * _exploration_units_per_metre
	var angle := clampf(asin(clampf(-back.y, -1.0, 1.0)) + deg_to_rad(pitch), -1.42, 1.42)
	var delta := angle - asin(clampf(-back.y, -1.0, 1.0))
	var new_back := back.rotated(desired.basis.x, delta)
	var origin := _clear_camera_origin(aim, aim + new_back * radius)
	return Transform3D(Basis.looking_at(-new_back), origin)


func _can_use_camera_keys() -> bool:
	if not target is EmberPlayer or target.is_defeated():
		return false
	var progress := target.progress_state as EmberExploreState
	if progress != null and progress.combat_party_locked:
		return false
	var pause := target.pause_ui as EmberExplorePauseMenu
	if is_instance_valid(pause) and pause.is_open():
		return false
	for ui in [target.interaction_ui, target.inventory_ui, target.quest_journal_ui]:
		if is_instance_valid(ui) and ui.blocks_movement():
			return false
	return true


func _update_camera_test_label() -> void:
	if not is_instance_valid(_camera_test_label):
		return
	var view := current_camera_view()
	var name_ru: String = VIEW_NAMES[view]
	if _manual_view == View.AUTO and view != View.AUTO:
		name_ru = "Авто · " + name_ru
	_camera_test_label.text = "Камера %s   |   5 Авто   6 Изометрия   7 Сзади   8 Сбоку   9 Настройка" % name_ru
	if has_exploration_test_presets() and _manual_view == View.REAR:
		_camera_test_label.text += "\n[ / ]  Смещение кадра  %+.1f м" % shoulder_offset_metres()


func _render_camera_view(walk_pose: Transform3D, default_fov: float, dt: float,
		pipe_pose := Transform3D.IDENTITY) -> void:
	var zone: Area3D
	if _manual_view == View.AUTO:
		zone = _preview_zone if is_instance_valid(_preview_zone) else current_camera_zone()
	var view := _manual_view
	if zone != null:
		view = zone.view_mode
	var focus := target.global_position
	if view != _camera_view or zone != _camera_zone or _replay_camera_transition:
		_camera_from_fixed = _camera_view == View.SHOT and not _replay_camera_transition
		_camera_from_local = _cam.global_transform
		if not _camera_from_fixed:
			_camera_from_local.origin -= focus
		_camera_from_fov = _cam.fov
		if _replay_camera_transition:
			_camera_from_local = walk_pose
			_camera_from_local.origin -= focus
			_camera_from_fov = fov if not is_instance_valid(authored_camera) else _authored_fov
			_replay_camera_transition = false
		_camera_blend_clock = 0.0
		_camera_blend_duration = zone.transition_seconds if zone != null else 0.45
		if zone == null and is_instance_valid(_camera_zone) and _manual_view == View.AUTO:
			_camera_blend_duration = (_camera_zone.return_seconds if _camera_zone.return_seconds >= 0.0
				else _camera_zone.transition_seconds)
		_camera_view = view
		_camera_zone = zone
	var desired := walk_pose
	var lens := default_fov
	if view != View.AUTO: lens = _authored_fov if is_instance_valid(authored_camera) else fov
	if view == View.AUTO and (not is_instance_valid(authored_camera) or _interior_weight >= 0.001):
		desired = pipe_pose
		lens = default_fov
	elif has_exploration_test_presets() and _manual_view != View.AUTO:
		desired = _exploration_test_pose(view)
		lens = 56.0 if view == View.REAR else 48.0 if view == View.SIDE else fov
	elif view == View.ISO and zone != null:
		var look := focus + Vector3.UP * look_height
		var offset := (walk_pose.origin - look).rotated(Vector3.UP, deg_to_rad(float(zone.view_angle)))
		if zone.view_distance > 0.0:
			offset = offset.normalized() * zone.view_distance
		offset.y += zone.view_height
		if offset.length_squared() > 0.1:
			desired = Transform3D(Basis.IDENTITY, look + offset).looking_at(look, Vector3.FORWARD if absf(offset.normalized().y) > 0.999 else Vector3.UP)
	elif view == View.SHOT and zone != null:
		var shot := zone.shot_camera() as Camera3D
		if shot != null:
			desired = shot.global_transform
			lens = shot.fov
			if zone.view_angle != 0.0 or zone.view_height != 0.0 or zone.view_distance > 0.0:
				var aim := zone.global_position
				var offset := (desired.origin - aim).rotated(Vector3.UP, deg_to_rad(float(zone.view_angle)))
				if zone.view_distance > 0.0:
					offset = offset.normalized() * zone.view_distance
				offset.y += zone.view_height
				if offset.length_squared() > 0.01:
					desired = Transform3D(Basis.IDENTITY, aim + offset).looking_at(aim,
						Vector3.FORWARD if absf(offset.normalized().y) > 0.999 else Vector3.UP)
	elif view in [View.REAR, View.SIDE]:
		desired = _ride_camera_pose(view, zone, dt)
		lens = 58.0 if view == View.REAR else 48.0
	if zone != null and zone.view_fov >= 1.0:
		lens = zone.view_fov
	var custom_lens := live_camera_value("fov", _manual_view) if has_exploration_test_presets() and view != View.SHOT else 0.0
	if custom_lens > 0.0: lens = custom_lens
	var preset := zone == null and _pipe_weight < 0.001 and _uses_preset_zoom(view)
	var level := 0.0
	if preset:
		var distance := _preset_distance(view)
		level = 1.0 - smoothstep(CLOSE_ZOOM_DISTANCE_M, CLOSE_ZOOM_START_M, distance / _exploration_units_per_metre)
		if level > 0.0:
			desired = _level_zoom_pose(desired, distance, level, view != View.REAR)
	if view == View.REAR and zone == null and _pipe_weight < 0.001:
		# Apply the manual tilt to the final orbit, then shorten it at walls.
		var back := desired.basis.z
		var distance := _preset_distance(view)
		if level <= 0.0:
			distance = Vector2(distance, 0.72 * _exploration_units_per_metre * _preset_zoom).length()
		var aim := desired.origin - back * distance
		back = back.rotated(desired.basis.x, -_rear_pitch)
		desired = Transform3D(Basis.looking_at(-back), _clear_camera_origin(aim, aim + back * distance))
	if has_exploration_test_presets() and view != View.SHOT:
		desired = _apply_live_framing(desired, view, preset)
	if _camera_blend_clock < _camera_blend_duration:
		_camera_blend_clock += dt
		var blend := smoothstep(0.0, _camera_blend_duration, _camera_blend_clock)
		var from := _camera_from_local
		if not _camera_from_fixed:
			from.origin += focus
		desired = from.interpolate_with(desired, blend)
		lens = lerpf(_camera_from_fov, lens, blend)
	var zoom := _zoom_scale if view == View.AUTO and _pipe_weight < 0.001 else 1.0
	var near_limit := 0.10 * _exploration_units_per_metre
	if is_instance_valid(authored_camera) and has_exploration_test_presets():
		var keep_projection := _manual_view == View.AUTO and _interior_weight < 0.001 and level <= 0.0 and custom_lens <= 0.0
		var projection := _authored_projection if keep_projection else Camera3D.PROJECTION_PERSPECTIVE
		var near := minf(_authored_near, near_limit) if level > 0.0 else _authored_near
		if _cam.projection != projection: _cam.projection = projection
		if not is_equal_approx(_cam.near, near): _cam.near = near
	if _cam.projection == Camera3D.PROJECTION_PERSPECTIVE:
		lens = rad_to_deg(2.0 * atan(tan(deg_to_rad(lens) * 0.5) * zoom))
	elif is_instance_valid(authored_camera) and _cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		_cam.size = _authored_size * zoom * (_preset_zoom if preset else 1.0)
	_fishing_weight = move_toward(_fishing_weight, 1.0 if _fishing_point.is_finite() else 0.0, dt * 2.4)
	if _fishing_weight > 0.0:
		if _fishing_point.is_finite() and _fishing_needs_frame:
			_fishing_pose = _frame_fishing(focus, desired)
			_fishing_needs_frame = false
		var blend := smoothstep(0.0, 1.0, _fishing_weight)
		var fishing_lens := 53.0 + 10.0 * _fishing_lift_framing
		desired = desired.interpolate_with(_frame_fishing_lift(fishing_lens), blend)
		lens = lerpf(lens, fishing_lens, blend)
	# Presets and zones can replace the walk pose, so blend the pose we actually render.
	_cam.global_transform = _blend_leader_change(desired, dt)
	if is_instance_valid(authored_camera):
		if not is_equal_approx(_cam.fov, lens):
			_cam.fov = lens
	else:
		_apply_lens(lens, minf(cam_near, near_limit) if level > 0.0 else cam_near)
	if target is EmberPlayer:
		var walking := view in [View.AUTO, View.ISO] and _pipe_weight < 0.001 and _interior_weight < 0.001
		var may_fade: bool = (walking or _fishing_weight > 0.0) and _cam.is_current() and not target.is_defeated()
		_occlusion.update(_cam, target, occlusion_map, dt, may_fade, _fishing_point)


func _frame_fishing_lift(lens: float) -> Transform3D:
	var frame := _fishing_pose
	var weight := _fishing_lift_framing
	if weight <= 0.0 or not _fishing_lift_tip.is_finite(): return frame
	var rear := frame.basis.z.slide(Vector3.UP).normalized()
	var shifted := frame.origin + (rear * 0.27 + Vector3.UP * 0.16) * _exploration_units_per_metre * weight
	frame.origin = _clear_camera_origin(frame.origin, shifted)
	var tip := frame.affine_inverse() * _fishing_lift_tip
	var tilt := atan2(tip.y, maxf(-tip.z, 0.05)) - deg_to_rad(lens * 0.5 - 11.0)
	frame.basis = frame.basis.rotated(frame.basis.x, clampf(tilt, 0.0, deg_to_rad(26.0)) * weight)
	return frame


func _fishing_shoulder_pose(feet: Vector3, point: Vector3) -> Transform3D:
	var direction := (point - feet).slide(Vector3.UP).normalized()
	if direction.is_zero_approx(): return Transform3D.IDENTITY
	var side := direction.cross(Vector3.UP)
	var scale := _exploration_units_per_metre
	var chest := feet + Vector3.UP * scale * 1.16
	var float_focus := point + Vector3.UP * scale * 0.18
	for height: float in [1.71, 1.90, 2.12, 2.38, 2.77]:
		for offset: Vector2 in [
				Vector2(1.43, 0.79), Vector2(1.18, 0.61), Vector2(1.43, 0.44),
				Vector2(1.13, 0.31), Vector2(1.30, 0.23), Vector2(1.20, 0.16),
				Vector2(0.96, 0.48), Vector2(1.66, 0.57)]:
			var eye := feet + (side * offset.y - direction * offset.x + Vector3.UP * height) * scale
			if _clear_camera_origin(chest, eye).distance_squared_to(eye) > 0.029 * scale * scale: continue
			if not _fishing_sight_clear(eye, float_focus): continue
			var look := eye.direction_to(chest) * 0.33 + eye.direction_to(float_focus) * 0.67
			return Transform3D(Basis.looking_at(look), eye)
	return Transform3D.IDENTITY


func _fishing_sight_clear(eye: Vector3, focus: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(eye, focus, 1)
	var excluded: Array[RID] = []
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(ray)
	while not hit.is_empty():
		var prop := hit.collider as Node3D
		if not is_instance_valid(occlusion_map) or not is_instance_valid(prop) \
				or not occlusion_map.is_ancestor_of(prop) or not prop.is_in_group(CameraOcclusion.GROUP):
			return false
		excluded.append(hit.rid)
		ray.exclude = excluded
		hit = space.intersect_ray(ray)
	return true


func _frame_fishing(feet: Vector3, walk: Transform3D) -> Transform3D:
	var shoulder := _fishing_shoulder_pose(feet, _fishing_point)
	if shoulder != Transform3D.IDENTITY: return shoulder
	var cast := (_fishing_point - feet).slide(Vector3.UP)
	if cast.is_zero_approx(): return walk
	var direction := cast.normalized()
	var side := direction.cross(Vector3.UP)
	var scale := _exploration_units_per_metre
	var span := cast.length()
	var focus := feet.lerp(_fishing_point, 0.55) + (Vector3.UP * 0.69 + side * 0.16) * scale
	var altitude := Vector3.UP * maxf(scale * 2.5, span * 0.46)
	# Search from a low shoulder view upward so a bluff cannot push the
	# camera onto the rod. Prefer a wider, slightly nearer shoulder on slopes.
	for rise: float in [0.0, 0.78, 1.56, 2.4, 3.5, 4.8, 6.15]:
		for offset: Vector2 in [Vector2(2.75, 1.78), Vector2(2.12, 2.65), Vector2(1.66, 3.58)]:
			var rear := -direction * maxf(scale * offset.x, span * offset.x * 0.16)
			var lateral := side * maxf(scale * offset.y, span * 0.29)
			var candidate := feet + rear + lateral + altitude + Vector3.UP * scale * rise
			var origin := _clear_camera_origin(focus, candidate)
			if origin.distance_squared_to(candidate) < 0.30 * scale * scale:
				return Transform3D(Basis.IDENTITY, origin).looking_at(focus)
	var side_focus := feet.lerp(_fishing_point, 0.50) + Vector3.UP * scale * 0.95
	var high_side := feet - direction * scale * 1.4 + side * maxf(scale * 4.2, span * 0.65) + Vector3.UP * scale * 4.2
	var fallback := _clear_camera_origin(side_focus, high_side)
	return Transform3D(Basis.IDENTITY, fallback).looking_at(side_focus)


func _exit_tree() -> void:
	_occlusion.restore()


func _uses_preset_zoom(view: int) -> bool:
	return has_exploration_test_presets() and _preset_zoom_targets.has(view) and view == _manual_view \
		and not (view == View.AUTO and comparison_enabled)


func _preset_base_distance(view: int) -> float:
	var chosen := live_camera_value("distance", view)
	if chosen > 0.0: return chosen * _exploration_units_per_metre
	match view:
		View.REAR: return 4.2 * _exploration_units_per_metre
		View.SIDE: return 5.2 * _exploration_units_per_metre
		View.ISO: return lerpf(minf(follow_distance, 24.0 * _exploration_units_per_metre), _interior_distance, _interior_weight)
	var outdoor := _authored_depth if is_instance_valid(authored_camera) else follow_distance
	return lerpf(outdoor, _interior_distance, _interior_weight)


func _preset_distance(view: int) -> float:
	return maxf(CLOSE_ZOOM_DISTANCE_M * _exploration_units_per_metre, _preset_base_distance(view) * _preset_zoom)


func _level_zoom_pose(pose: Transform3D, distance: float, weight: float, check_collision := true) -> Transform3D:
	# Level the camera in its current vertical plane so movement and RMB use the same yaw at every zoom.
	var back := pose.basis.z
	var horizontal_back := Vector3(back.x, 0.0, back.z).normalized()
	var level_back := back.slerp(horizontal_back, weight)
	var aim := pose.origin - back * distance
	var center := target.global_position
	center.y = _follow_height
	if target is EmberPlayer:
		center.y += target.view_height() * 0.89 - look_height
	var focus := aim.lerp(center, weight)
	var origin := focus + level_back * distance
	if check_collision:
		origin = _clear_camera_origin(focus, origin)
	return Transform3D(Basis.looking_at(-level_back), origin)


func _clear_camera_origin(focus: Vector3, origin: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(focus, origin, 1)
	var collision := get_world_3d().direct_space_state.intersect_ray(ray)
	if not collision.is_empty():
		var clearance := minf(0.15 * _exploration_units_per_metre, focus.distance_to(collision.position) * 0.4)
		return collision.position.move_toward(focus, clearance)
	return origin


func _exploration_test_pose(view: int) -> Transform3D:
	var unit := _exploration_units_per_metre
	var focus := target.global_position
	focus.y = _follow_height
	var orbit := movement_yaw()
	var back := Vector3(sin(orbit), 0.0, cos(orbit))
	if view == View.ISO:
		var angle := lerpf(0.73, _interior_polar, _interior_weight)
		var offset := (back * sin(angle) + Vector3.UP * cos(angle)) * _preset_distance(view)
		return Transform3D(Basis.IDENTITY, focus + offset).looking_at(focus)
	var rear := view == View.REAR
	focus.y += (0.45 if rear else 0.35) * unit
	var shoulder := Vector3.UP.cross(back) * look_offset.x if rear else Vector3.ZERO
	var distance := _preset_distance(view)
	var origin := focus + shoulder + back * distance + Vector3.UP * (0.72 if rear else 0.45) * unit * _preset_zoom
	if not rear and distance >= CLOSE_ZOOM_START_M * unit:
		origin = _clear_camera_origin(focus, origin)
	return Transform3D(Basis.IDENTITY, origin).looking_at(focus + shoulder)


func _ride_camera_pose(view: int, zone: Area3D, dt: float) -> Transform3D:
	var heading := Vector3.ZERO
	if target is EmberPlayer:
		if is_instance_valid(target.zipline) and not target._route_airborne:
			heading = target.zipline.pipe_forward(target._zipline_elapsed)
		else:
			heading = target.velocity
	heading.y = 0.0
	if heading.length_squared() > 1.0:
		var yaw_from := atan2(_camera_heading.x, _camera_heading.z)
		var yaw_to := atan2(heading.x, heading.z)
		var angle := lerp_angle(yaw_from, yaw_to, 1.0 - exp(-12.0 * dt))
		_camera_heading = Vector3(sin(angle), 0.0, cos(angle))
	var angle_offset := deg_to_rad(float(zone.view_angle)) if zone != null else 0.0
	var height_offset := float(zone.view_height) if zone != null else 0.0
	var focus := target.global_position + Vector3.UP * look_height
	var rear := view == View.REAR
	var distance := follow_distance * (0.40 if rear else 0.62)
	if zone != null and zone.view_distance > 0.0:
		distance = zone.view_distance
	var axis := (-_camera_heading if rear else _camera_heading.cross(Vector3.UP)).rotated(Vector3.UP, angle_offset)
	if not rear and zone != null and zone.opposite_side:
		axis = -axis
	if rear and is_instance_valid(_pipe_route) and (zone == null or (zone.view_distance <= 0.0 and angle_offset == 0.0 and height_offset == 0.0)):
		var torso := _pipe_anchor.global_position if is_instance_valid(_pipe_anchor) else focus
		var origin: Vector3 = _pipe_route.ride_camera_origin(_pipe_elapsed, torso)
		return Transform3D(Basis.IDENTITY, origin).looking_at(_pipe_route.ride_camera_target(_pipe_elapsed, torso))
	var desired := focus + axis * distance + Vector3.UP * distance * (0.36 if rear else 0.20) + Vector3.UP * height_offset
	var ray := PhysicsRayQueryParameters3D.create(focus, desired, 1)
	var collision := get_world_3d().direct_space_state.intersect_ray(ray)
	if not collision.is_empty() and focus.distance_to(collision.position) > 3.0:
		desired = collision.position.move_toward(focus, 2.0)
	var lead := _camera_heading * distance * (0.27 if rear else 0.14)
	return Transform3D(Basis.IDENTITY, desired).looking_at(focus + lead)


func replay_zone_transition() -> void:
	_manual_view = View.AUTO
	_replay_camera_transition = true
	_update_camera_test_label()



func _read_flight_look() -> Vector2:
	if not target is EmberPlayer or not target.is_physics_processing():
		return Vector2.ZERO
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return Vector2.ZERO
	var stick := Vector2(Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_X), Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_Y))
	return Vector2.ZERO if stick.length() <= 0.18 else stick.normalized() * clampf((stick.length() - 0.18) / 0.82, 0.0, 1.0)

func _update_wing_flight(dt: float, look: Vector2 = Vector2.ZERO) -> void:
	var wanted := target.global_basis.orthonormalized().get_rotation_quaternion()
	var angular := Vector3.ZERO
	var tight := 0.0
	if target is EmberPlayer and target.flight_motion != null:
		angular = target.flight_motion.angular_velocity
		tight = target.flight_motion.tight_turn
	var effort := clampf(absf(angular.x) * 1.7 + absf(angular.z) * 0.53, 0.0, 1.0)
	# A visible lift is intentional: orientation lag alone keeps a body-anchored
	# camera's subject at almost the same screen height throughout the maneuver.
	var offset := Vector3(clampf(angular.z * 0.32, -0.5, 0.5), 2.4 + flight_tuning.pull_shift * clampf(angular.x * 1.7, 0.0, 1.0) - flight_tuning.push_shift * clampf(-angular.x * 1.7, 0.0, 1.0) + 0.5 * clampf(absf(angular.z), 0.0, 1.0) + 0.7 * tight, 10.0 + 0.7 * effort + 0.2 * tight)
	offset.y = clampf(offset.y, 0.8, 5.2)
	if not _flight_initialized or target.global_position.distance_to(_flight_last_position) > 40.0:
		_flight_orientation = wanted
		_flight_offset = Vector3(0, 2.4, 10)
		_flight_orbit = Vector2.ZERO
		_flight_mouse_orbit = Vector2.ZERO
		_flight_fov = fov
		_flight_initialized = true
	else:
		_flight_orientation = _flight_orientation.slerp(wanted, 1.0 - exp(-maxf(dt, 0.0) / flight_tuning.lag_seconds)).normalized()
		# Bound lag rather than locking to world-up, including through inversions.
		var error := _flight_orientation.angle_to(wanted)
		if error > deg_to_rad(flight_tuning.lag_angle_deg):
			_flight_orientation = wanted.slerp(_flight_orientation, deg_to_rad(flight_tuning.lag_angle_deg) / error).normalized()
		var response: float = 7.0 if absf(offset.y - 2.4) > absf(_flight_offset.y - 2.4) else 1.0 / flight_tuning.return_seconds
		_flight_offset = _flight_offset.lerp(offset, 1.0 - exp(-response * maxf(dt, 0.0)))
	var speed: float = target.velocity.length() if target is EmberPlayer else 0.0
	var speed_blend := smoothstep(60.0, 420.0, speed)
	_flight_fov = lerpf(_flight_fov, fov + flight_tuning.speed_fov * speed_blend, 1.0 - exp(-2.8 * maxf(dt, 0.0)))
	_cam.fov = _flight_fov
	_flight_lens_active = true
	_flight_last_position = target.global_position
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_flight_mouse_orbit = Vector2.ZERO
	var orbit_target := Vector2(-look.x * deg_to_rad(flight_tuning.look_angle_deg), -look.y * deg_to_rad(55.0)) - _flight_mouse_orbit
	_flight_orbit = _flight_orbit.lerp(orbit_target, 1.0 - exp(-7.0 * maxf(dt, 0.0)))
	var local_basis := Basis(_flight_orientation * Quaternion(Vector3.UP, _flight_orbit.x) * Quaternion(Vector3.RIGHT, _flight_orbit.y))
	_cam.global_transform = Transform3D(local_basis, target.global_position + local_basis * _flight_offset * flight_framing_scale)


func _apply_lens(override_fov := -1.0, override_near := -1.0) -> void:
	var active_fov := override_fov if override_fov > 0.0 else lerpf(fov, maxf(fov, 58.0), smoothstep(0.0, 1.0, _pipe_weight))
	var active_near := override_near if override_near > 0.0 else cam_near
	if is_equal_approx(_applied_fov, active_fov) and is_equal_approx(_applied_near, active_near) and is_equal_approx(_applied_far, cam_far):
		return
	_applied_fov = active_fov
	_applied_near = active_near
	_applied_far = cam_far
	_cam.fov = active_fov
	_cam.near = active_near
	_cam.far = cam_far
