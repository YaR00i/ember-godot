extends Area3D
## Optional authored limits for reaching and landing within a patch of water.

@export var landings := Rect2(-6.0, -6.0, 12.0, 12.0)
@export var landing_depth := Vector2(0.34, 24.0)
@export var habitat_filter: Array[String] = []
@export var caught_flag_id := ""
@export var requires_flag := ""


func _ready() -> void:
	add_to_group(&"ember_fishing_zone")


func allows(actor: Node3D, point: Vector3, depth: float, habitat: String) -> bool:
	if not has_overlapping_bodies() or not overlaps_body(actor): return false
	if not requires_flag.is_empty() and not actor.progress_state.flags.get(requires_flag, false): return false
	var local := to_local(point)
	return landings.has_point(Vector2(local.x, local.z)) and depth >= landing_depth.x and depth <= landing_depth.y 		and (habitat_filter.is_empty() or habitat in habitat_filter)
