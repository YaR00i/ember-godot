@tool
extends Area3D
## An authored camera setting. A mechanism can control it by signal.

const TUNING := {
	"view_angle": ["Угол", -180.0, 180.0, 1.0, "°"],
	"view_height": ["Высота", -32.0, 96.0, 1.0, ""],
	"view_distance": ["Отдаление", 0.0, 512.0, 1.0, ""],
	"view_fov": ["Угол обзора", 0.0, 110.0, 1.0, "°"],
	"transition_seconds": ["Вход в кадр", 0.0, 3.0, 0.05, " с"],
	"return_seconds": ["Возврат к герою", -1.0, 3.0, 0.05, " с"],
}

@export_enum("Изометрия:0", "Сзади:1", "Сбоку:2", "Кадр сцены:3") var view_mode := 0
@export_node_path("Camera3D") var shot_camera_path: NodePath
@export_range(-100, 100) var view_priority := 0
@export_range(0.0, 3.0, 0.05, "suffix:s") var transition_seconds := 0.55
## A negative value uses the entry duration.
@export_range(-1.0, 3.0, 0.05, "suffix:s") var return_seconds := -1.0
@export_range(0.0, 512.0, 1.0) var view_distance := 0.0
@export_range(0.0, 110.0, 1.0, "suffix:°") var view_fov := 0.0
@export_range(-180.0, 180.0, 1.0, "suffix:°") var view_angle := 0.0
@export_range(-32.0, 96.0, 1.0) var view_height := 0.0
@export var opposite_side := false
@export var signal_only := false
@export var camera_label := ""

var _sources := {}
var _signal_camera: Node


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group("ember_camera_zones")
	if signal_only:
		return
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _exit_tree() -> void:
	if is_instance_valid(_signal_camera):
		_signal_camera.set_camera_zone(self, false)


func apply_signal(source: Node, active: bool) -> void:
	if not is_inside_tree():
		return
	_sources.erase(source)
	if active:
		_sources[source] = true
	if not is_instance_valid(_signal_camera):
		_signal_camera = get_tree().get_first_node_in_group("ember_follow_camera")
	if is_instance_valid(_signal_camera):
		_signal_camera.set_camera_zone(self, not _sources.is_empty() or (not signal_only and _contains_player()))


func _contains_player() -> bool:
	return monitoring and get_overlapping_bodies().any(func(body: Node3D): return body is EmberPlayer)


func _on_body_entered(body: Node3D) -> void:
	if body is EmberPlayer and is_instance_valid(body.camera_rig):
		body.camera_rig.set_camera_zone(self, true)


func _on_body_exited(body: Node3D) -> void:
	if body is EmberPlayer and is_instance_valid(body.camera_rig):
		body.camera_rig.set_camera_zone(self, not _sources.is_empty())


func shot_camera() -> Camera3D:
	return get_node_or_null(shot_camera_path) as Camera3D if not shot_camera_path.is_empty() else null


func tuning() -> Dictionary:
	var values := {}
	for field in TUNING:
		values[field] = get(field)
	values["view_mode"] = view_mode
	return values


static func valid_tuning(values: Dictionary) -> bool:
	if values.size() != TUNING.size() + 1 or values.get("view_mode") not in [0, 1, 2, 3]:
		return false
	for field in TUNING:
		var value: Variant = values.get(field)
		var limits: Array = TUNING[field]
		if not (value is int or value is float) or not is_finite(float(value)) or value < limits[1] or value > limits[2]:
			return false
	return true
