@tool
extends CharacterBody3D
## Authored places live in the map. Quest flags select the current activity.

const CivilianCard := preload("res://scripts/ember_civilian_card.gd")
const HoshiVisual := preload("res://scripts/ember_hoshi_visual.gd")
const ActorAnimations = preload("res://scripts/ember_actor_animations.gd")
const HOSHI_LOCOMOTION := ActorAnimations.CIVILIAN_LIBRARY
const RUNTIME_GROUP := &"ember_civilian_activity"

@export var map_path: NodePath
@export var talk_path := NodePath("Talk")
@export var visual_path := NodePath("Visual")
@export var activity_label_path := NodePath("Activity")
@export var civilian_card: CivilianCard:
	set(value):
		var had_card := civilian_card != null
		if civilian_card != null and civilian_card.changed.is_connected(_refresh_card):
			civilian_card.changed.disconnect(_refresh_card)
		civilian_card = value
		if civilian_card != null:
			civilian_card.changed.connect(_refresh_card)
		_refresh_card()
		if had_card and civilian_card == null and not Engine.is_editor_hint() and is_instance_valid(_talk):
			_talk.script_id = ""
			_talk.refresh_runtime_binding()
@export var route: Array[NodePath] = []:
	set(value):
		route = value
		update_configuration_warnings()
@export var activity_text := ""
@export_range(-30.0, 30.0, 0.5, "degrees") var activity_lean := 0.0
@export var next_activity_flag := ""
@export var next_activity_condition: Dictionary = {}
@export var next_route: Array[NodePath] = []:
	set(value):
		next_route = value
		update_configuration_warnings()
@export var next_activity_text := ""
@export_range(-30.0, 30.0, 0.5, "degrees") var next_activity_lean := 0.0
@export_range(0.2, 12.0, 0.1, "suffix:m/s") var walk_speed := 1.5
@export_range(0.0, 15.0, 0.1, "suffix:s") var stop_seconds := 1.2
## Maximum camera distance for the model, its shadows, and the activity label.
## Zero leaves the model's authored visibility ranges in effect.
@export_range(0.0, 300.0, 1.0, "or_greater", "suffix:m") var draw_distance_m := 75.0
@export_group("Hoshi Visual")
@export var use_hoshi_visual := false
@export var hoshi_alternate_idle := false
@export var hoshi_original_walk := false

const ARRIVAL_DISTANCE := 0.07
const RETRY_SECONDS := 0.28
const STEP_HEIGHT := 0.22

const BODY_SHAPE := ^"BodyShape"

var _map: EmberMapLoader
var _progress: EmberExploreState
var _talk: EmberInteract
var _visual: Node3D
var _hoshi_visual: HoshiVisual
var _activity_label: Label3D
var _card_model: Node3D
var _shown_model: PackedScene
var _points: Array[Node3D] = []
var _phase := -1
var _alternate_activity := false
var _target_index := 0
var _waiting := 0.0
var _resting := false
var _initialized := false
var _uses_native_floor := false
var _motion_hit := KinematicCollision3D.new()


func _enter_tree() -> void:
	if not Engine.is_editor_hint():
		add_to_group(EmberMapLoader.WORLD_NPC_GROUP)


func _ready() -> void:
	_talk = get_node_or_null(talk_path) as EmberInteract
	_visual = get_node_or_null(visual_path) as Node3D
	_activity_label = get_node_or_null(activity_label_path) as Label3D
	_refresh_card()
	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	add_to_group(RUNTIME_GROUP)
	# Route markers under the NPC still describe fixed places in the world.
	for path: NodePath in route + next_route:
		var marker := get_node_or_null(path) as Marker3D
		if marker != null and is_ancestor_of(marker) and not marker.top_level:
			var authored_pose := marker.global_transform
			marker.top_level = true
			marker.global_transform = authored_pose
	_map = get_node_or_null(map_path) as EmberMapLoader
	_uses_native_floor = is_instance_valid(_map) and _map.native_terrain_node() != null
	_limit_draw_distance(_visual)
	_limit_draw_distance(_activity_label)
	_progress = get_node_or_null("/root/EmberExploreProgress") as EmberExploreState
	if _progress != null:
		_progress.progress_changed.connect(_refresh_activity_condition)
		_refresh_activity_condition()
	if use_hoshi_visual or (civilian_card != null and civilian_card.act_character):
		_prepare_hoshi_visual.call_deferred()


func _prepare_hoshi_visual() -> void:
	if not await HoshiVisual.prepare_resources(self) or not is_instance_valid(_visual):
		return
	var clips := load(HOSHI_LOCOMOTION) as AnimationLibrary if ResourceLoader.exists(HOSHI_LOCOMOTION) else null
	var model := HoshiVisual.new()
	model.name = "Hoshi"
	_visual.add_child(model)
	# The route drives the Visual node's facing and supplies its actual velocity.
	var scene := get_tree().current_scene
	var animation_actor := ActorAnimations.civilian_id(scene.scene_file_path, scene.get_path_to(self)) if scene != null and scene.is_ancestor_of(self) else "civilian"
	var appearance := ""
	if civilian_card != null and civilian_card.act_character and civilian_card.model != null:
		animation_actor = CivilianCard.Characters.actor_id(civilian_card.civilian_id)
		appearance = civilian_card.model.resource_path
	if not model.setup(_visual, 1.0, clips, false, null, animation_actor, appearance):
		model.queue_free()
		return
	model.configure_locomotion_variants(hoshi_alternate_idle, hoshi_original_walk)
	model.set_crowd_shadow_enabled(true)
	model.crowd_pose_lod = true
	model.crowd_draw_distance = draw_distance_m * _draw_distance_unit()
	model.set_process_unhandled_key_input(false)
	_limit_draw_distance(model)
	for child in _visual.get_children():
		if child is Node3D and child != model:
			child.hide()
	_hoshi_visual = model


func _draw_distance_unit() -> float:
	return _map._physics_activity_unit() if is_instance_valid(_map) else 1.0


func _limit_draw_distance(visual: Node3D) -> void:
	if visual == null or draw_distance_m <= 0.0:
		return
	var unit := _draw_distance_unit()
	var limit := draw_distance_m * unit
	var margin := minf(2.0 * unit, limit * 0.25)
	var parts := visual.find_children("*", "GeometryInstance3D", true, false)
	if visual is GeometryInstance3D:
		parts.append(visual)
	for part: GeometryInstance3D in parts:
		var authored_end := part.visibility_range_end
		if authored_end > 0.0 and authored_end + part.visibility_range_end_margin <= limit:
			continue
		# Godot hides at end + margin and restores at end - margin.
		part.visibility_range_end = limit - margin
		part.visibility_range_end_margin = margin


func _refresh_card() -> void:
	if not is_node_ready():
		return
	var model := civilian_card.model if civilian_card != null else null
	if is_instance_valid(_visual) and model != _shown_model:
		if is_instance_valid(_card_model):
			_visual.remove_child(_card_model)
			_card_model.queue_free()
			_card_model = null
		_shown_model = model
		if model != null:
			var instance := model.instantiate()
			if instance is Node3D:
				_card_model = instance
				_visual.add_child(instance, false, Node.INTERNAL_MODE_BACK)
				if not Engine.is_editor_hint() and is_instance_valid(_map):
					_limit_draw_distance(_card_model)
			elif instance != null:
				instance.free()
	if is_instance_valid(_talk) and civilian_card != null and not Engine.is_editor_hint():
		_talk.script_id = civilian_card.action_id
		if "display_name" in _talk:
			_talk.set("display_name", civilian_card.display_name)
		_talk.refresh_runtime_binding()
	_show_activity()


func activity_condition() -> Dictionary:
	if not next_activity_condition.is_empty():
		return next_activity_condition
	if not next_activity_flag.is_empty():
		return {"mode": "event", "flag": next_activity_flag, "value": true}
	return {}


func _refresh_activity_condition() -> void:
	if next_activity_condition.is_empty():
		_alternate_activity = not next_activity_flag.is_empty() and bool(_progress.flags.get(next_activity_flag, false))
	else:
		_alternate_activity = EmberQuestCatalog.matches_progress_condition(next_activity_condition, _progress.flags)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if map_path.is_empty() or not get_node_or_null(map_path) is EmberMapLoader:
		warnings.append("Укажите карту с опорой для NPC.")
	if not get_node_or_null(BODY_SHAPE) is CollisionShape3D:
		warnings.append("Добавьте BodyShape для проверки коллизии NPC.")
	if not get_node_or_null(talk_path) is EmberInteract:
		warnings.append("Привяжите зону разговора.")
	if route.is_empty() or (not activity_condition().is_empty() and next_route.is_empty()):
		warnings.append("Укажите хотя бы одну точку для каждого занятия.")
	for path: NodePath in route + next_route:
		if not get_node_or_null(path) is Marker3D:
			warnings.append("Точка занятия недоступна: %s" % path)
	return warnings


func _physics_process(delta: float) -> void:
	if _hoshi_visual != null:
		_hoshi_visual.follower_velocity = Vector3.ZERO
	if not is_instance_valid(_map) or _progress == null or _progress.combat_party_locked:
		return
	var scene := get_tree().current_scene
	var ui := scene.get_node_or_null("CanvasLayer/InteractionUI") as EmberInteractionUi if scene != null else null
	if ui != null and ui.is_interacting_with(_talk):
		if _visual != null:
			_visual.rotation.x = 0.0
		return
	if int(_alternate_activity) != _phase:
		_select_activity(_alternate_activity)
	if _points.is_empty():
		return
	if _resting:
		if _visual != null:
			var lean := deg_to_rad(next_activity_lean if _phase == 1 else activity_lean)
			if not is_equal_approx(_visual.rotation.x, lean):
				_visual.rotation.x = lean
		return
	_waiting = maxf(0.0, _waiting - delta)
	if _waiting > 0.0:
		return
	var point := _points[_target_index]
	if not is_instance_valid(point):
		return
	if not _initialized:
		# Cold placement follows the active quest stage. A missing surface retries.
		var feet := _placement_floor(point.global_position)
		if not feet.get("solid", false) or not _can_stand_at(feet.position):
			_waiting = RETRY_SECONDS
			return
		global_position = feet.position
		reset_physics_interpolation()
		_initialized = true
		_arrive(point)
		return
	var offset := point.global_position - global_position
	offset.y = 0.0
	if offset.length() <= ARRIVAL_DISTANCE:
		_arrive(point)
		return
	var step := offset.limit_length(walk_speed * delta)
	var before := global_position
	if not _walk_step(step):
		_waiting = RETRY_SECONDS
		return
	if _hoshi_visual != null:
		_hoshi_visual.follower_velocity = (global_position - before) / delta
	if _visual != null:
		_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(step.x, step.z), minf(1.0, delta * 12.0))


func _walk_step(step: Vector3) -> bool:
	if _uses_native_floor:
		# Test the full body above short rises, then settle onto the actual
		# collidable road, threshold, floor or terrain at the new position.
		var raised := global_transform.translated(Vector3.UP * STEP_HEIGHT)
		if _blocked(raised, step):
			return false
		var feet := _native_floor(raised.translated(step))
		if feet.get("solid", false):
			global_position = feet.position
			return true

	var support := _ground(global_position + step)
	if not support.get("solid", false):
		return false
	var ground: Vector3 = support.position
	if absf(ground.y - global_position.y) > STEP_HEIGHT:
		return false
	# Sweep the body just above the surface to keep the probe clear of the floor.
	var probe := global_transform.translated(Vector3.UP * 0.035)
	if _blocked(probe, ground - global_position):
		return false
	global_position = ground
	return true


func _native_floor(raised: Transform3D) -> Dictionary:
	if not test_move(raised, Vector3.DOWN * (2.0 * STEP_HEIGHT), _motion_hit):
		return {"solid": false}
	if _motion_hit.get_collider() is CharacterBody3D:
		return {"solid": false}
	var min_up := cos(floor_max_angle)
	if _motion_hit.get_normal().y < min_up:
		# At a sill the capsule can contact the corner before its center gets
		# there. Confirm a walkable face below while keeping the capsule above it.
		var ray := PhysicsRayQueryParameters3D.create(
			raised.origin, raised.origin - Vector3.UP * (2.0 * STEP_HEIGHT), collision_mask, [get_rid()]
		)
		var face := get_world_3d().direct_space_state.intersect_ray(ray)
		if face.is_empty() or face.collider is CharacterBody3D or face.normal.y < min_up:
			return {"solid": false}
	return {"solid": true, "position": raised.origin + Vector3.UP * _motion_hit.get_travel().y}


func _placement_floor(at: Vector3) -> Dictionary:
	if _uses_native_floor:
		var feet := _native_floor(Transform3D(global_basis, at + Vector3.UP * STEP_HEIGHT))
		if feet.get("solid", false):
			return feet
	return _ground(at)


func _blocked(pose: Transform3D, motion: Vector3) -> bool:
	if not test_move(pose, motion, _motion_hit, safe_margin, _uses_native_floor):
		return false
	var leaf := _motion_hit.get_collider() as AnimatableBody3D
	if leaf == null:
		return true
	var door := leaf.get_parent() as EmberInteract
	if (
		door != null and door.kind == "door" and door.swing_leaf() == leaf
		and door.required_hero_id.is_empty()
		and door.target_map_id.is_empty() and door.runtime_available()
		and door.routed_script_id().is_empty() and door.swing_is_closed() and not door.reversible_swing()
	):
		door.open_swing_leaf()
	return true


func _select_activity(alternate: bool) -> void:
	_phase = int(alternate)
	_points.clear()
	for path: NodePath in (next_route if alternate else route):
		var marker := get_node_or_null(path) as Marker3D
		if marker != null:
			_points.append(marker)
	_target_index = 0
	_waiting = 0.0
	_resting = false
	if _visual != null:
		_visual.rotation.x = 0.0
	_show_activity()


func _arrive(point: Node3D) -> void:
	if _points.size() == 1:
		_resting = true
		if _visual != null:
			_visual.global_rotation.y = point.global_rotation.y
	else:
		_target_index = (_target_index + 1) % _points.size()
		_waiting = stop_seconds


func _show_activity() -> void:
	if _activity_label != null:
		var caption := next_activity_text if _phase == 1 else activity_text
		if civilian_card != null and caption.is_empty():
			caption = civilian_card.display_name
		if civilian_card == null and caption.is_empty() and Engine.is_editor_hint():
			return
		_activity_label.text = caption


func set_exploration_diagnostics(enabled: bool) -> void:
	if is_instance_valid(_activity_label):
		_activity_label.visible = enabled


func _ground(candidate: Vector3) -> Dictionary:
	return _map.surface_floor_sample(candidate + Vector3.UP)


func _can_stand_at(candidate: Vector3) -> bool:
	var shape_node := get_node_or_null(BODY_SHAPE) as CollisionShape3D
	if shape_node == null or shape_node.shape == null:
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape_node.shape
	query.transform = Transform3D(global_basis * shape_node.basis, candidate + global_basis * shape_node.position + Vector3.UP * 0.03)
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
