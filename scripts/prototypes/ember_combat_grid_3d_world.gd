@tool
class_name EmberCombatGrid3DWorld
extends Node3D
## Standard Godot 3D projection of the pure combat snapshot.
## The scene owns GridMap/camera/light nodes; combat legality stays in the resolver.

signal cell_chosen(cell: Vector2i, unit_id: String)
signal cell_hovered(cell: Vector2i, unit_id: String)
signal lift_presentation_finished
signal action_phase(phase: StringName, resolved: Dictionary)
signal action_presentation_finished
signal projected_actor_moved(unit_id: String)
signal _presentation_frame(delta: float)

const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
const EffectRules = preload("res://scripts/prototypes/ember_combat_effect_rules.gd")
const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")
const Terrain = preload("res://scripts/prototypes/ember_combat_terrain.gd")
const TileLibrary := preload("res://scripts/prototypes/ember_battlefield_tile_library.gd")
const SurfaceProjection := preload("res://scripts/ember_voxel_surface_projection.gd")
const WaterContact := preload("res://scripts/ember_water_contact_3d.gd")
const ArcMotion := preload("res://scripts/ember_arc_motion.gd")
const CrystalGrowth := preload("res://scripts/ember_crystal_growth.gd")
const SurfaceGrid := preload("res://scripts/prototypes/ember_combat_surface_grid.gd")
const SurfaceCover := preload("res://scripts/ember_surface_cover.gd")
const ActionEffects := preload("res://scripts/prototypes/ember_combat_action_effects_3d.gd")

@export_range(0.75, 2.0, 0.05) var presentation_speed := 1.25
var actor_visuals: Dictionary = {}
var _presentation_busy := false
var _presentation_final: Dictionary = {}
var _effects: ActionEffects
var _cue_visual: Node
var _cue_marker: Callable
var _cue_release: Callable
var _release_origin := Vector3.INF
var _active_presentation_tween: Tween

const ITEM_NEUTRAL := TileLibrary.ITEM_NEUTRAL
const ITEM_WET := TileLibrary.ITEM_WET
const ITEM_EMBER := TileLibrary.ITEM_EMBER
const ITEM_FROZEN := TileLibrary.ITEM_FROZEN
const ITEM_BLOCKED := TileLibrary.ITEM_BLOCKED
const ITEM_BLOCKED_FADED := TileLibrary.ITEM_BLOCKED_FADED

const CELL_SIZE := 1.2
const ELEVATION_HEIGHT := 0.52
const TILE_HEIGHT := 0.18
const BLOCKED_HEIGHT := 0.78
const UNIT_Y_OFFSET := 0.42
const MOVE_DURATION_PER_CELL := 0.13
const STAGED_MOVE_DURATION := 0.28
const LIFT_DURATION := 0.22
const THROW_DURATION := 0.38

@export_group("Предпросмотр арены в редакторе")
@export var editor_preview_enabled := true
@export_enum("E2 · Цветная переправа", "E3 · Хранитель оттепели") var editor_preview_mode := 0
@export_group("Данные поля боя")
@export var battlefield: EmberBattlefieldResource

var _state: Dictionary = {}
var _previous_staged_path: Array = []
var authoring_replay := false
## Presentation only: the existing world's physics remains the sole floor.
var existing_world_surface := false
var _storybook_art := 0
const POLISHED_STORYBOOK_ART := 3
const REFINED_STORYBOOK_ART := 4
var _field_closeup := false
var _polished_route_material: ShaderMaterial
var _storybook_route_material: StandardMaterial3D
var world_surface_floor: Callable
var _painted_ice_map: Node3D
var world_water_surface: Callable
var field_entry_impact: Variant
var field_hud_margin := Vector2.ZERO
var world_surface_paint: Callable
var _surface_preview_changes: Dictionary = {}
var unit_visual_scenes: Dictionary = {}
var external_actor_ids: Array[String] = []
var external_label_offsets: Dictionary = {}
var _lift_presentation: Dictionary = {}
var _overlay_cells: Dictionary = {}
var _overlay_materials: Dictionary = {}
var _lift_preview_tween: Tween
var _selected_action := ""
var _selected_target := ""
var _pending_cell := Vector2i(-1, -1)
var _pending_focus_valid := false
var _move_mode := false
var _preview: Dictionary = {}
var _secondary_cell := Combat.INVALID_CELL
var _target_cell := Combat.INVALID_CELL
var _lifted_target_id := ""
var _pair_context_action := ""
var _editor_preview_signature := ""
var _visual_surface_projection: Node3D
var _last_active_id := ""
var _last_active_focus_cell := Vector2i(-1, -1)
var _last_field_size := Vector2i.ZERO
var _last_occlusion_signature := ""
var _camera_overview_requested := true
var _queued_action_animations: Array[Dictionary] = []
var _unit_roots: Dictionary = {}
var _unit_target_positions: Dictionary = {}
var _projection_field_id := ""
var _animation_generation := 0
var _deployment_active := false
var _prebattle_active := false
var _deployment_allowed_cells: Array[Vector2i] = []
var _deployment_selected_hero_id := ""
var _deployment_placement: Dictionary = {}
var _deployment_hover_cell := Combat.INVALID_CELL

@onready var _grid_map := get_node("CombatGridMap") as GridMap
@onready var _camera := get_node("CameraRig/CombatCamera3D") as Camera3D
@onready var _camera_rig := _camera.get_parent() as OrbitCamera
@onready var _dynamic_root := get_node("CombatActors3D") as Node3D
@onready var _overlay_root := get_node("CombatOverlays3D") as Node3D
@onready var _pair_context_root := get_node("CombatPairContext3D") as Node3D


func _ready() -> void:
	if not Engine.is_editor_hint() and not authoring_replay and _camera_rig != null:
		_camera_rig.tactical = true
		_camera_rig.projection_mode = 0
		var preferences := get_node_or_null("/root/EmberExploreProgress") as EmberExploreState
		if preferences != null:
			_camera_rig.smart_camera_enabled = preferences.ui_preference("battle_smart_camera", true)
			_camera_rig.follow_new_turn = preferences.ui_preference("battle_follow_turn", true)
			_camera_rig.action_camera_enabled = preferences.ui_preference("battle_action_camera", false)
	if _grid_map.mesh_library == null:
		_grid_map.mesh_library = TileLibrary.default_library()
	set_process(true)
	if Engine.is_editor_hint() and not authoring_replay:
		render_editor_preview()
	else:
		_rebuild_projection()


func _process(delta: float) -> void:
	if not Engine.is_editor_hint() or authoring_replay:
		if _camera_rig != null and _camera_rig.tactical and _camera_rig.following:
			var actor := _presentation_root(Combat.current_unit_id(_state))
			if is_instance_valid(actor):
				_camera_rig.update_follow_point(actor.global_position, delta)
		else:
			_update_occlusion()
		if not get_tree().paused:
			_presentation_frame.emit(delta)
		return
	var signature := "%s|%d|%s|%s" % [
		editor_preview_enabled,
		editor_preview_mode,
		battlefield.content_signature() if battlefield != null else "missing",
		_visual_surface_identity(),
	]
	if signature != _editor_preview_signature:
		update_configuration_warnings()
		render_editor_preview()


func render_editor_preview() -> void:
	if _grid_map == null:
		return
	_editor_preview_signature = "%s|%d|%s|%s" % [
		editor_preview_enabled,
		editor_preview_mode,
		battlefield.content_signature() if battlefield != null else "missing",
		_visual_surface_identity(),
	]
	if not editor_preview_enabled:
		_state = {}
		_rebuild_projection()
		return
	_state = (
		Grid.field_mutation_state(battlefield)
		if editor_preview_mode == 1
		else Grid.initial_state(battlefield)
	)
	_selected_action = ""
	_selected_target = ""
	_preview = {}
	_secondary_cell = Combat.INVALID_CELL
	_move_mode = false
	var actor_id := Combat.current_unit_id(_state)
	var actor := Combat.unit_definition(_state, actor_id)
	_pending_cell = actor.get("cell", Vector2i.ZERO)
	_pending_focus_valid = false
	for raw_action in actor.get("actions", []):
		var action_id := str(raw_action)
		var targets := Combat.valid_target_ids(_state, action_id)
		if targets.is_empty():
			continue
		_selected_action = action_id
		_selected_target = targets[0]
		_preview = Grid.command_preview(
			_state, _selected_action, _selected_target, _pending_cell
		)
		break
	_rebuild_projection()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if battlefield == null:
		warnings.append("Назначьте Battlefield Resource для preview и runtime данных поля.")
	else:
		warnings.append_array(PackedStringArray(battlefield.validation_errors()))
	warnings.append_array(tile_library_validation_errors())
	return warnings


func tile_library_validation_errors() -> PackedStringArray:
	var grid_map: GridMap = (
		_grid_map
		if is_instance_valid(_grid_map)
		else get_node_or_null("CombatGridMap") as GridMap
	)
	return TileLibrary.validation_errors(grid_map.mesh_library if grid_map != null else null)


func _exit_tree() -> void:
	cancel_action_presentation()
	_presentation_frame.emit(0.0)
	SurfaceCover.set_thawed_ice(_painted_ice_map, {})


func configure(
	state: Dictionary,
	selected_action: String,
	selected_target: String,
	pending_cell: Vector2i,
	move_mode: bool,
	preview: Dictionary = {},
	secondary_cell: Vector2i = Combat.INVALID_CELL,
	lifted_target_id: String = "",
	target_cell: Vector2i = Combat.INVALID_CELL,
	deployment: Dictionary = {},
) -> void:
	if _presentation_busy and _queued_action_animations.is_empty() and hash(state) == hash(_presentation_final):
		return
	_previous_staged_path = _preview.get("stagedMovementPath", []) if hash(_state) == hash(state) else []
	_state = state
	_selected_action = selected_action
	_selected_target = selected_target
	_pending_cell = pending_cell
	_pending_focus_valid = _is_pending_focus_valid()
	_move_mode = move_mode
	_preview = preview
	_secondary_cell = secondary_cell
	_lifted_target_id = lifted_target_id
	_target_cell = target_cell
	_deployment_active = bool(deployment.get("active", false))
	_prebattle_active = bool(deployment.get("prebattleActive", _deployment_active))
	_deployment_allowed_cells.assign(deployment.get("allowedCells", []))
	_deployment_selected_hero_id = str(deployment.get("selectedHeroId", ""))
	_deployment_placement = (deployment.get("placement", {}) as Dictionary).duplicate(true)
	_deployment_hover_cell = deployment.get("hoverCell", Combat.INVALID_CELL)
	if is_inside_tree() and _grid_map != null:
		_update_camera_context()
		_rebuild_projection()


func projected_item_at(cell: Vector2i) -> int:
	if _grid_map == null:
		return GridMap.INVALID_CELL_ITEM
	return _grid_map.get_cell_item(_map_cell(cell))


func set_storybook_art(art: int) -> void:
	if art == _storybook_art:
		return
	_storybook_art = art
	if not is_node_ready():
		return
	var surface_grid := _overlay_root.get_node_or_null("WorldCellEdges")
	if surface_grid != null:
		surface_grid.set_storybook_art(art)
	if not _state.is_empty() and _state.has("grid"):
		_refresh_target_nameplates()
		_refresh_field_overlays()


func update_action_preview(preview: Dictionary, target: String, cell: Vector2i, secondary: Vector2i) -> void:
	if _presentation_busy:
		return
	_preview = preview
	_selected_target = target
	_target_cell = cell
	_secondary_cell = secondary
	_refresh_field_overlays()
	var surface_changes: Dictionary = _preview.get("cellChanges", {})
	if surface_changes != _surface_preview_changes:
		var refresh_fire := _quench_preview(_surface_preview_changes) or _quench_preview(surface_changes)
		_surface_preview_changes = surface_changes.duplicate(true)
		var prior := _overlay_root.get_node_or_null("WorldSurfacePreview")
		if prior != null:
			_overlay_root.remove_child(prior)
			prior.queue_free()
		if refresh_fire:
			var committed := _overlay_root.get_node_or_null("WorldSurfaceStates")
			if committed != null:
				_overlay_root.remove_child(committed)
				committed.queue_free()
			_add_world_surface_states()
		_add_world_surface_states(true)


func screen_position_for_cell(cell: Vector2i) -> Vector2:
	if _camera == null:
		return Vector2(-1.0, -1.0)
	return _camera.unproject_position(to_global(_world_position(cell, TILE_HEIGHT * 0.7)))


func pick_cell_at(screen_position: Vector2) -> Vector2i:
	return _pick_cell(screen_position)


func target_at(screen_position: Vector2, pick_units: bool) -> Dictionary:
	if pick_units and _camera != null:
		var ray_origin := _camera.project_ray_origin(screen_position)
		var ray_direction := _camera.project_ray_normal(screen_position)
		var space := _camera.get_world_3d().direct_space_state
		var best_distance := INF
		var best_id := ""
		for unit_id: String in _unit_roots:
			var root := _unit_roots[unit_id] as Node3D
			if not is_instance_valid(root) or not root.is_visible_in_tree():
				continue
			var label := root.get_node_or_null("TargetName") as Label3D
			var base := root.to_global(Vector3.DOWN * 0.25)
			var top := label.global_position if label != null else root.global_position
			if _camera.is_position_behind(base) or _camera.is_position_behind(top):
				continue
			var foot_screen := _camera.unproject_position(base)
			var top_screen := _camera.unproject_position(top)
			var anchor := Geometry2D.get_closest_point_to_segment(screen_position, foot_screen, top_screen)
			var body_center := base.lerp(top, 0.45)
			var body_side := body_center + _camera.global_basis.x * CELL_SIZE * root.global_basis.get_scale().x * 0.32
			var projected_width := _camera.unproject_position(body_center).distance_to(_camera.unproject_position(body_side))
			var radius := maxf(16.0, maxf(projected_width, foot_screen.distance_to(top_screen) * 0.24))
			var label_half_width := clampf(float(label.text.get_slice("\n", 0).length()) * radius * 0.22, radius, radius * 2.7) if label != null else radius
			var name_hit := absf(screen_position.x - top_screen.x) <= label_half_width and absf(screen_position.y - top_screen.y) <= radius * 0.55
			if not name_hit and screen_position.distance_to(anchor) > radius:
				continue
			var depth := (base.lerp(top, 0.60) - ray_origin).dot(ray_direction)
			if depth > best_distance or (is_equal_approx(depth, best_distance) and unit_id >= best_id):
				continue
			var clearance := 0.22 * root.global_basis.get_scale().length()
			var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + ray_direction * maxf(0.0, depth - clearance), 1)
			if not space.intersect_ray(query).is_empty():
				continue
			best_id = unit_id
			best_distance = depth
		if not best_id.is_empty():
			var cell: Vector2i = Combat.unit_definition(_state, best_id).get("cell", Combat.INVALID_CELL)
			if _shows_staged_position() and best_id == Combat.current_unit_id(_state):
				cell = _pending_cell
			return {"cell": cell, "unitId": best_id, "onUnit": true}
	var cell := _pick_cell(screen_position)
	return {"cell": cell, "unitId": _display_occupant(cell), "onUnit": false}


func editor_pick_cell(viewport_camera: Camera3D, screen_position: Vector2) -> Vector2i:
	return _pick_cell_from_camera(viewport_camera, screen_position)


func editor_cell_corners(cell: Vector2i) -> PackedVector3Array:
	if _grid_map == null or not Grid.is_inside(_state, cell):
		return PackedVector3Array()
	var center := _world_position(cell)
	center.y += _cell_surface_offset(cell)
	var half := CELL_SIZE * 0.47
	return PackedVector3Array([
		_grid_map.to_global(center + Vector3(-half, 0.0, -half)),
		_grid_map.to_global(center + Vector3(half, 0.0, -half)),
		_grid_map.to_global(center + Vector3(half, 0.0, half)),
		_grid_map.to_global(center + Vector3(-half, 0.0, half)),
	])


func projected_occupant_at(cell: Vector2i) -> String:
	return _display_occupant(cell)


func update_deployment_cursor(cell: Vector2i) -> void:
	_deployment_hover_cell = cell
	if is_inside_tree() and is_instance_valid(_overlay_root):
		_refresh_deployment_cursor()


func deployment_cursor_snapshot() -> Dictionary:
	var marker := _overlay_root.get_node_or_null("CombatDeploymentCursor") as Node3D
	return {
		"active": _deployment_active,
		"cell": _deployment_hover_cell,
		"visible": marker != null and marker.visible,
	}


func set_pair_context_action(action_id: String) -> void:
	var action := Combat.command_definition(_pair_selection_state(), action_id)
	_pair_context_action = (
		action_id if not str(action.get("partnerId", "")).is_empty() else ""
	)
	_refresh_pair_context()


func pair_context_snapshot() -> Dictionary:
	return Combat.duo_partner_context(_pair_selection_state(), _pair_context_action)


func request_camera_overview() -> void:
	_camera_overview_requested = true
	_queued_action_animations.clear()


func queue_action_animation(before_state: Dictionary, resolved: Dictionary, after_state: Dictionary = {}) -> void:
	if (Engine.is_editor_hint() and not authoring_replay) or not bool(resolved.get("ok", false)):
		return
	_queued_action_animations.append({
		"before": before_state.duplicate(true),
		"resolved": resolved.duplicate(true),
		"after": after_state.duplicate(true),
	})


func is_presenting() -> bool:
	return _presentation_busy


func has_queued_action_animations() -> bool:
	return not _queued_action_animations.is_empty()


func projected_state() -> Dictionary:
	return _state


func cancel_action_presentation() -> void:
	_animation_generation += 1
	_queued_action_animations.clear()
	if _presentation_busy:
		_state = _presentation_final
	_stop_action_cues()


func _stop_action_cues() -> void:
	if is_instance_valid(_camera_rig) and _camera_rig.tactical:
		_camera_rig.end_action_view()
	_disconnect_cue_signals()
	if _active_presentation_tween != null:
		_active_presentation_tween.kill()
		_active_presentation_tween = null
	if _presentation_busy:
		for visual in actor_visuals.values():
			if is_instance_valid(visual) and visual.has_method("finish_combat_cue"):
				visual.finish_combat_cue()
	if is_instance_valid(_effects):
		_effects.clear_cues()
	_presentation_busy = false
	_presentation_final = {}


func _disconnect_cue_signals() -> void:
	if is_instance_valid(_cue_visual):
		_cue_visual.disconnect("animation_marker", _cue_marker)
		_cue_visual.disconnect("spell_released", _cue_release)
	_cue_visual = null


func show_battlefield_overview(smooth: bool = true) -> void:
	var camera_rig := get_node_or_null("CameraRig")
	if camera_rig != null and camera_rig.has_method("return_home_view"):
		camera_rig.call("return_home_view", smooth)


func camera_control_snapshot() -> Dictionary:
	var camera_rig := get_node_or_null("CameraRig")
	var settings := (
		camera_rig.call("control_snapshot") as Dictionary
		if camera_rig != null and camera_rig.has_method("control_snapshot")
		else {}
	)
	settings["fieldCloseup"] = _field_closeup
	return settings


func set_tactical_input_enabled(enabled: bool) -> void:
	if is_instance_valid(_camera_rig):
		_camera_rig.set_tactical_input_enabled(enabled)


func set_camera_preference(key: String, enabled: bool) -> void:
	if key == "battle_smart_camera":
		_camera_rig.set_smart_camera_enabled(enabled)
	elif key == "battle_follow_turn":
		_camera_rig.follow_new_turn = enabled
	elif key == "battle_action_camera":
		_camera_rig.action_camera_enabled = enabled
	var preferences := get_node_or_null("/root/EmberExploreProgress") as EmberExploreState
	if preferences != null:
		preferences.set_ui_preference(key, enabled)


func follow_active_unit(smooth := true) -> bool:
	return focus_battle_unit(Combat.current_unit_id(_state), true, smooth)


func focus_battle_unit(id: String, follow := false, smooth := true) -> bool:
	var unit := Combat.unit_definition(_state, id)
	if not unit.has("cell") or int(unit.get("hp", 0)) <= 0:
		return false
	_camera_rig.focus_tactical(to_global(_world_position(unit.cell, 0.0)), follow, smooth)
	return true


func set_field_closeup(enabled: bool) -> void:
	if _field_closeup == enabled:
		return
	_field_closeup = enabled
	_camera_overview_requested = true
	if not _state.is_empty():
		_update_camera_context()
		show_battlefield_overview()


func set_camera_invert_vertical(enabled: bool) -> void:
	_set_camera_control("set_invert_vertical", enabled)


func set_camera_axis_lock(enabled: bool) -> void:
	_set_camera_control("set_axis_lock", enabled)


func set_camera_horizontal_lock(enabled: bool) -> void:
	_set_camera_control("set_horizontal_rotation_lock", enabled)


func set_camera_vertical_lock(enabled: bool) -> void:
	_set_camera_control("set_vertical_rotation_lock", enabled)


func set_camera_angle_lock(enabled: bool) -> void:
	_set_camera_control("set_angle_lock", enabled)


func handle_camera_input(event: InputEvent) -> bool:
	var camera_rig := get_node_or_null("CameraRig")
	if event.is_action_pressed(&"battle_camera_focus"):
		focus_active_unit(true)
		return true
	return (
		bool(camera_rig.call("handle_input", event))
		if camera_rig != null and camera_rig.has_method("handle_input")
		else false
	)


func hover_cell_at(screen_position: Vector2) -> void:
	var target := target_at(screen_position, bool(_preview.get("pickUnits", false)))
	cell_hovered.emit(target.cell, _pointer_unit(target))


func choose_cell_at(screen_position: Vector2) -> bool:
	var target := target_at(screen_position, bool(_preview.get("pickUnits", false)))
	var cell: Vector2i = target.cell
	if not Grid.is_inside(_state, cell):
		return false
	if _deployment_active:
		cell_chosen.emit(cell, Grid.occupant_id(_state, cell))
		return true
	var actual_occupant := Grid.occupant_id(_state, cell)
	if _move_mode:
		var actor_id := Combat.current_unit_id(_state)
		if _preview.has("movementCells"):
			if cell not in _preview.movementCells and cell not in _preview.get("iceMoveCells", []):
				return false
		elif not Grid.action_plan(_state, "__move", cell).ok:
			return false
		if (
			(not actual_occupant.is_empty() and actual_occupant != actor_id)
			or Grid.is_focus_cell(_state, cell)
		):
			return false
	cell_chosen.emit(cell, _pointer_unit(target))
	return true


func _pointer_unit(target: Dictionary) -> String:
	if _preview.get("hybridAim", false) and not target.onUnit and target.cell in _preview.get("validTargetCells", []):
		return ""
	return str(target.unitId)


func focus_active_unit(smooth: bool = true) -> bool:
	return _focus_active_unit(smooth)

func _rebuild_projection() -> void:
	if _lift_preview_tween != null:
		_lift_preview_tween.kill()
	if _grid_map == null:
		return
	var previous_positions := _capture_unit_positions()
	var field_id := _current_field_identity()
	var can_animate := (
		(not Engine.is_editor_hint() or authoring_replay)
		and not previous_positions.is_empty()
		and field_id == _projection_field_id
	)
	var animations := _queued_action_animations.duplicate()
	_queued_action_animations.clear()
	if _presentation_busy:
		_stop_action_cues()
	if can_animate and not animations.is_empty():
		_presentation_final = _state.duplicate(true)
		_state = animations[0].before
		_presentation_busy = true
		if not is_instance_valid(_effects):
			_effects = ActionEffects.new()
			_effects.name = "BattleActionEffects"
			add_child(_effects)
	_animation_generation += 1
	var generation := _animation_generation
	_grid_map.clear()
	_clear_children(_dynamic_root)
	var retained_grid: Node = null
	if existing_world_surface and field_id == _projection_field_id:
		var surface_grid := _overlay_root.get_node_or_null("WorldCellEdges")
		if surface_grid != null and surface_grid.has_terrain3d:
			retained_grid = surface_grid
	_clear_children(_overlay_root, retained_grid)
	_surface_preview_changes.clear()
	_overlay_cells.clear()
	_clear_children(_pair_context_root)
	_unit_roots.clear()
	_unit_target_positions.clear()
	if _state.is_empty() or not _state.has("grid"):
		SurfaceCover.set_thawed_ice(_painted_ice_map, {})
		_painted_ice_map = null
		_projection_field_id = field_id
		_queued_action_animations.clear()
		return
	var grid: Dictionary = _state.get("grid", {})
	for y in int(grid.get("height", Grid.HEIGHT)):
		for x in int(grid.get("width", Grid.WIDTH)):
			var cell := Vector2i(x, y)
			_grid_map.set_cell_item(_map_cell(cell), _item_for(cell))
			if not existing_world_surface or authoring_replay:
				_add_cell_label(cell)
	_refresh_visual_surface()
	if existing_world_surface:
		_grid_map.visible = false
		_grid_map.collision_layer = 0
		_grid_map.collision_mask = 0
		_visual_surface_projection.visible = false
		_add_breakable_barriers()
		if retained_grid == null:
			_add_world_cell_edges()
	_sync_painted_ice()
	_add_world_surface_states()
	_surface_preview_changes = (_preview.get("cellChanges", {}) as Dictionary).duplicate(true)
	if not _surface_preview_changes.is_empty():
		_add_world_surface_states(true)
	_add_focus()
	_add_passage_barriers()
	_add_units(previous_positions if can_animate else {})
	if Engine.is_editor_hint() and not authoring_replay:
		_add_deployment_markers()
	elif _deployment_active:
		_add_prebattle_deployment_markers()
	_refresh_deployment_cursor()
	_add_overlays()
	_refresh_pair_context()
	_update_occlusion(true)
	_projection_field_id = field_id
	if can_animate and not animations.is_empty():
		_play_action_animations.call_deferred(animations, generation)
	elif can_animate:
		_animate_changed_units(generation)


func _add_passage_barriers() -> void:
	var rule: Dictionary = _state.get("passageRule", {})
	if rule.is_empty():
		return
	var cells: Array = rule.get("candidates", [])
	if cells.is_empty():
		cells = [rule.closeCell, rule.openCell]
	for cell: Vector2i in cells:
		if not Grid.is_blocked(_state, cell):
			continue
		var barrier := Node3D.new()
		barrier.name = "PassageBarrier_%d_%d" % [cell.x, cell.y]
		barrier.position = _world_position(cell)
		_dynamic_root.add_child(barrier)
		var bark := _material(Color("674224"), false)
		var cut_wood := _material(Color("c49963"), false)
		for index in 4:
			var log_mesh := CylinderMesh.new()
			log_mesh.top_radius = 0.115
			log_mesh.bottom_radius = 0.14
			log_mesh.height = CELL_SIZE * (0.89 + 0.035 * (index % 2))
			log_mesh.radial_segments = 7
			log_mesh.material = bark if index % 2 == 0 else cut_wood
			var log_piece := MeshInstance3D.new()
			log_piece.mesh = log_mesh
			log_piece.position = Vector3((index % 2 - 0.5) * 0.12, 0.14 + index * 0.17, 0)
			log_piece.rotation_degrees = Vector3(90, [-8, 6, 3, -6][index], 0)
			barrier.add_child(log_piece)


func _add_breakable_barriers() -> void:
	var material: StandardMaterial3D
	for key: String in _state.grid.cells:
		var definition: Dictionary = _state.grid.cells[key]
		if not definition.get("blocked", false) or "breakable_barrier" not in definition.get("tags", []):
			continue
		if material == null:
			material = _material(Color("91683e"), false)
		var parts := key.split(":")
		var cell := Vector2i(int(parts[0]), int(parts[1]))
		var barrier := Node3D.new()
		barrier.name = "BreakableBarrier_%d_%d" % [cell.x, cell.y]
		barrier.position = _world_position(cell)
		_dynamic_root.add_child(barrier)
		for index in 5:
			var bundle := CylinderMesh.new()
			bundle.top_radius = CELL_SIZE * 0.055
			bundle.bottom_radius = CELL_SIZE * 0.08
			bundle.height = CELL_SIZE * 0.83
			bundle.radial_segments = 6
			bundle.material = material
			var branch := MeshInstance3D.new()
			branch.mesh = bundle
			branch.position = Vector3((index % 2 - 0.5) * 0.14, CELL_SIZE * (0.1 + index * 0.127), 0)
			branch.rotation_degrees = Vector3(90 + (index % 3 - 1) * 14, (index % 2) * 78 - 39, 0)
			barrier.add_child(branch)


func _show_surface_steam(before: Dictionary, resolved: Dictionary) -> void:
	var cells := {}
	for patch: Dictionary in (resolved.get("cellChanges", {}) as Dictionary).values():
		if not patch.has("cell") or "wet" not in patch.get("tags", []):
			continue
		var before_tags: Array = Grid.cell_definition(before, patch.cell).get("tags", [])
		if "frozen" in before_tags or EffectRules.burning_surface(before_tags):
			cells[patch.cell] = true
	if cells.is_empty(): return
	var steam := Node3D.new()
	steam.name = "QuenchSteam"
	add_child(steam, true)

	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/ember_quench_cloud.gdshader")
	material.set_shader_parameter("cloud_frames", preload("res://content/combat/effects/quench_cloud_frames.res"))
	material.render_priority = 1
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material
	var motion := steam.create_tween().set_parallel(true)
	const DURATION := 1.55
	for clump in _quench_cloud_clumps(cells):
		var bounds := Rect2i(clump[0], Vector2i.ONE)
		var floor_height := 0.0
		for cell: Vector2i in clump:
			bounds = bounds.merge(Rect2i(cell, Vector2i.ONE))
			floor_height += _world_position(cell).y
		var half_span := Vector2(bounds.size - Vector2i.ONE) * CELL_SIZE * 0.5
		var center := _world_position(bounds.position) + Vector3(half_span.x, 0.0, half_span.y)
		center.y = floor_height / float(clump.size())
		var cloud := MeshInstance3D.new()
		cloud.mesh = quad
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cloud.position = center + Vector3.UP * CELL_SIZE * 0.22
		cloud.scale = Vector3(bounds.size.x, 1.0, bounds.size.y) * CELL_SIZE
		# The camera-facing shader expands outside the mesh's original flat bounds.
		cloud.custom_aabb = AABB(Vector3(-1.5, -4.0, -1.5), Vector3(3.0, 8.0, 3.0))
		steam.add_child(cloud)
		var drift := Vector3(0.22, 0.47, -0.11) * CELL_SIZE
		motion.tween_property(cloud, "position", cloud.position + drift, DURATION)
		motion.tween_method(func(phase: float) -> void: cloud.set_instance_shader_parameter("phase", phase), 0.0, 1.0, DURATION)
	motion.chain().tween_callback(steam.queue_free)


static func _quench_cloud_clumps(cells: Dictionary) -> Array[Array]:
	# Adjacent cells share a cloud. Long or bent patches use overlapping clumps
	# so a single stretched sprite doesn't cover the empty parts of their bounds.
	const CELLS_PER_CLUMP := 3
	var pending := cells.duplicate()
	var starts := cells.keys()
	starts.sort()
	var clumps: Array[Array] = []
	for start: Vector2i in starts:
		if not pending.erase(start): continue
		var clump: Array[Vector2i] = [start]
		var index := 0
		while index < clump.size() and clump.size() < CELLS_PER_CLUMP:
			var cell := clump[index]
			for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var neighbor := cell + offset
				if pending.erase(neighbor):
					clump.append(neighbor)
					if clump.size() == CELLS_PER_CLUMP: break
			index += 1
		clumps.append(clump)
	return clumps


func _quench_preview(changes: Dictionary) -> bool:
	for patch: Dictionary in changes.values():
		if patch.has("cell") and "wet" in patch.get("tags", []) and EffectRules.burning_surface(Grid.cell_definition(_state, patch.cell).get("tags", [])):
			return true
	return false


func _sync_painted_ice() -> void:
	if not existing_world_surface or not world_surface_floor.is_valid() or not world_surface_paint.is_valid():
		return
	var cells := {}
	for key: String in _state.grid.cells:
		var cell: Dictionary = _state.grid.cells[key]
		var tags: Array = cell.get("tags", [])
		if str(cell.get("group", "")).begins_with("painted_frozen_") and "wet" in tags and "frozen" not in tags:
			var parts := key.split(":")
			cells[Vector2i(int(parts[0]), int(parts[1]))] = true
	if cells.is_empty() and not is_instance_valid(_painted_ice_map):
		return
	_painted_ice_map = world_surface_floor.get_object() as Node3D
	var grid_to_world := global_transform * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * CELL_SIZE), _world_position(Vector2i.ZERO))
	SurfaceCover.set_thawed_ice(_painted_ice_map, cells, grid_to_world.affine_inverse())


func _add_world_surface_states(preview_only := false) -> void:
	const Cover := preload("res://scripts/ember_surface_cover.gd")
	var patches := ImmediateMesh.new()
	var growth: ArrayMesh
	var kinds := {"oil": Cover.WET, "burning_oil": Cover.FIRE}
	if existing_world_surface:
		kinds.merge({"wet": Cover.WET, "frozen": Cover.ICE, "burning_leaves": Cover.FIRE})
		kinds.merge(Cover.VISUAL_COVERS)
	for tag: String in kinds:
		var visual_cover := Cover.VISUAL_COVERS.has(tag)
		if preview_only and visual_cover: continue
		var cells := {}
		var over_water := {}
		for y in int(_state.grid.height):
			for x in int(_state.grid.width):
				var cell := Vector2i(x, y)
				var actual := Grid.cell_definition(_state, cell)
				var definition := _projected_cell_definition(cell) if preview_only else actual
				if preview_only and tag in actual.get("tags", []): continue
				var has_cover: bool = definition.get("visualCover", "") == tag if visual_cover else tag in definition.get("tags", [])
				if definition.get("blocked", false) or not has_cover: continue
				if not preview_only and kinds[tag] == Cover.FIRE and tag not in _projected_cell_definition(cell).get("tags", []):
					continue
				var group := str(definition.get("group", ""))
				if tag == "wet" and (group == "field_puddle" or group.begins_with("painted_wet_") or group.begins_with("shallow_")): continue
				if tag == "frozen" and group.begins_with("painted_frozen_") and world_surface_paint.is_valid(): continue
				if tag == "frozen" and group.begins_with("shallow_") and world_water_surface.is_valid():
					over_water[cell] = false
				else:
					cells[cell] = Cover.FIRE if group.begins_with("painted_burning_leaves_") else group.begins_with("painted_wet_")
		if not cells.is_empty():
			var liquid_tint := Vector3(1.65, 0.85, 0.26) if tag == "oil" else Vector3.ONE
			var protrusions := _add_elemental_surface(patches, cells, kinds[tag], preview_only, false, liquid_tint)
			if protrusions != null: growth = protrusions
		if not over_water.is_empty():
			_add_elemental_surface(patches, over_water, Cover.ICE, preview_only, true)
	if patches.get_surface_count() == 0: return
	var overlay := MeshInstance3D.new()
	overlay.name = "WorldSurfacePreview" if preview_only else "WorldSurfaceStates"
	overlay.mesh = patches
	overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_overlay_root.add_child(overlay)
	if growth != null:
		var crystals := MeshInstance3D.new()
		crystals.name = "CrystalGrowth"
		crystals.mesh = growth
		crystals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		overlay.add_child(crystals)


func _add_elemental_surface(
	mesh: ImmediateMesh, cells: Dictionary, kind: int, preview_only: bool,
	over_water := false, liquid_tint := Vector3.ONE
) -> ArrayMesh:
	const Cover := preload("res://scripts/ember_surface_cover.gd")
	var first: Vector2i = cells.keys()[0]
	var bounds := Rect2i(first, Vector2i.ONE)
	for cell: Vector2i in cells:
		bounds = bounds.merge(Rect2i(cell, Vector2i.ONE))
	var visual_cover := Cover.is_visual(kind)
	var border := 1.02 if kind == Cover.FIRE or visual_cover or Cover.FIRE in cells.values() else 0.92
	var area := Rect2(Vector2(bounds.position) - Vector2.ONE * border, Vector2(bounds.size) + Vector2.ONE * (2.0 * border - 1.0))
	var anchor := _world_position(Vector2i.ZERO)
	var water_mask := world_water_surface if over_water else Callable()
	var texture := Cover.battle_texture(cells, area, global_transform, anchor, CELL_SIZE, world_surface_paint, kind, water_mask)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/ember_battle_surface_cover.gdshader")
	if over_water: material.render_priority = 1
	if kind == Cover.SNOW: material.shader=Cover.snow_shader()
	material.set_shader_parameter("coverage_map", texture)
	material.set_shader_parameter("frozen", kind == Cover.ICE)
	material.set_shader_parameter("preview", preview_only)
	material.set_shader_parameter("fire", kind == Cover.FIRE)
	material.set_shader_parameter("liquid_tint", liquid_tint)
	material.set_shader_parameter("oil", kind == Cover.WET and liquid_tint != Vector3.ONE)
	material.set_shader_parameter("crystal", kind == Cover.CRYSTAL)
	material.set_shader_parameter("smolder", Cover.is_smolder(kind))
	material.set_shader_parameter("pattern_unit", CELL_SIZE * global_basis.x.length())
	material.set_shader_parameter("snow", kind == Cover.SNOW)
	if kind == Cover.SNOW:
		Cover.bind_snow(material, CELL_SIZE * global_basis.x.length())
		material.set_shader_parameter("snow_patch_extent", area.size * CELL_SIZE * global_basis.x.length())
	if Cover.is_smolder(kind): Cover.bind_smolder(material, kind)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	var steps := Vector2i((area.size * 5.0).ceil())
	var points := PackedVector3Array()
	var lift := 0.055 / global_basis.y.length() if visual_cover else 0.045
	var field_geometry: Dictionary = _state.get("fieldGeometry", {})
	var floor_offsets: Dictionary = field_geometry.get("offsets", {})
	for y in steps.y + 1:
		for x in steps.x + 1:
			var grid_point := area.position + Vector2(x, y) / Vector2(steps) * area.size
			var nearest := Vector2i(grid_point.round()).clamp(Vector2i.ZERO, Vector2i(_state.grid.width - 1, _state.grid.height - 1))
			var point := anchor + Vector3(grid_point.x, 0.0, grid_point.y) * CELL_SIZE
			point.y = _world_position(nearest, lift).y
			if existing_world_surface and field_geometry.has("ground") and floor_offsets.has(nearest):
				# Generated rooms can have a sampled collision floor without painted terrain.
				var support := to_global(point)
				support.y = float(field_geometry.ground) + float(floor_offsets[nearest])
				point.y = to_local(support).y + lift
			if world_surface_floor.is_valid():
				var sample: Dictionary = world_surface_floor.call(to_global(point))
				if sample.get("solid", false):
					point.y = to_local(sample.position).y + lift
			if over_water:
				var world := to_global(point)
				var level: float = world_water_surface.call(world)
				if is_finite(level):
					world.y = level
					point.y = to_local(world).y + 0.035 / global_basis.y.length()
			points.append(point)
	for y in steps.y:
		for x in steps.x:
			for corner: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.ZERO, Vector2i.ONE, Vector2i.DOWN]:
				var index := Vector2i(x, y) + corner
				mesh.surface_set_normal(Vector3.UP)
				mesh.surface_set_uv(Vector2(index) / Vector2(steps))
				mesh.surface_add_vertex(points[index.x + index.y * (steps.x + 1)])
	mesh.surface_end()
	if kind == Cover.CRYSTAL:
		var footprint := Rect2(Vector2(anchor.x, anchor.z) + area.position * CELL_SIZE, area.size * CELL_SIZE)
		return CrystalGrowth.project(global_transform, footprint, footprint, texture, world_surface_floor, CELL_SIZE, 96)
	return null


func _add_world_cell_edges() -> void:
	if not world_surface_floor.is_valid(): return
	var overlay := SurfaceGrid.new()
	overlay.name = "WorldCellEdges"
	overlay.surface_root = world_surface_floor.get_object() as Node3D
	overlay.arena_transform = global_transform
	var center := _world_position(Vector2i.ZERO)
	overlay.grid_origin = Vector2(center.x, center.z) - Vector2.ONE * CELL_SIZE * 0.5
	overlay.grid_size = Vector2(_state.grid.width, _state.grid.height) * CELL_SIZE
	overlay.cell_size = CELL_SIZE
	overlay.entry_impact = field_entry_impact
	overlay.field_geometry = _state.get("fieldGeometry", {})
	overlay.has_water_surface = world_water_surface.is_valid()
	overlay.set_storybook_art(_storybook_art)
	_overlay_root.add_child(overlay)


func play_field_entry_wave() -> void:
	var overlay := _overlay_root.get_node_or_null("WorldCellEdges")
	if overlay != null:
		overlay.play_entry_wave()
	field_entry_impact = null


func present_field_exit(duration: float) -> void:
	for node: Node3D in _overlay_root.get_children():
		if node.name == "WorldCellEdges":
			node.fade_field(duration)
		elif node.name not in ["WorldSurfaceStates", "WorldSurfacePreview"]:
			node.hide()
	var surface_preview := _overlay_root.get_node_or_null("WorldSurfacePreview") as Node3D
	if surface_preview != null:
		surface_preview.hide()
	_pair_context_root.hide()
	for root: Node3D in _unit_roots.values():
		var nameplate := root.get_node_or_null("TargetName") as Label3D
		if nameplate != null:
			nameplate.hide()


func _visual_surface_identity() -> String:
	if battlefield == null or battlefield.visual_surface == null:
		return "none"
	var surface := battlefield.visual_surface
	return "%s|%s|%d" % [surface.resource_path, surface.model_id, surface.get_instance_id()]


func _refresh_visual_surface() -> void:
	_ensure_visual_surface_projection()
	var next := battlefield.visual_surface if battlefield != null else null
	var expected := (
		Vector2i(battlefield.width, battlefield.height)
		if battlefield != null
		else Vector2i.ZERO
	)
	_visual_surface_projection.call("configure", next, CELL_SIZE, expected, _grid_map)


func _ensure_visual_surface_projection() -> void:
	if is_instance_valid(_visual_surface_projection):
		return
	_visual_surface_projection = SurfaceProjection.new()
	_visual_surface_projection.name = "DerivedVoxelBattleSurface"
	add_child(_visual_surface_projection)


func _item_for(cell: Vector2i) -> int:
	var definition := _projected_cell_definition(cell)
	if bool(definition.get("blocked", false)):
		return ITEM_BLOCKED
	var tags: Array = definition.get("tags", [])
	if "frozen" in tags:
		return ITEM_FROZEN
	if "wet" in tags:
		return ITEM_WET
	if str(definition.get("group", "")) == "ember":
		return ITEM_EMBER
	return ITEM_NEUTRAL


func _add_units(previous_positions: Dictionary = {}, only_new := false) -> void:
	var active_id := Combat.current_unit_id(_state)
	var active := Combat.unit_definition(_state, active_id)
	var active_cell: Vector2i = active.get("cell", Vector2i(-1, -1))
	var reachable: Array = _preview.get("movementCells", [])
	if not _preview.has("movementCells"):
		reachable = Grid.reachable_cells(_state, active_id)
	var staged := (
		not _prebattle_active and not _presentation_busy
		and not _shows_staged_position()
		and _pending_cell != Vector2i(-1, -1)
		and _pending_cell != active_cell
		and _pending_cell in reachable
	)
	for raw_id in _state.get("units", {}):
		var unit_id := str(raw_id)
		if only_new and _presentation_root(unit_id) != null:
			continue
		var unit := Combat.unit_definition(_state, unit_id)
		if int(unit.get("hp", 0)) <= 0:
			continue
		var cell: Vector2i = unit.get("cell", Vector2i.ZERO)
		var planned := staged and unit_id == active_id
		if planned:
			cell = _pending_cell
		if unit_id == active_id and _is_lift_selection_active():
			cell = _lift_presentation.get("destination", cell)
		var root := Node3D.new()
		root.name = "CombatUnit_%s" % unit_id
		root.set_meta("combatUnitId", unit_id)
		var final_position := _world_position(cell, UNIT_Y_OFFSET)
		var carrier_id := Combat.carrier_id_for(_state, unit_id)
		if not carrier_id.is_empty():
			var carrier := Combat.unit_definition(_state, carrier_id)
			final_position = _world_position(
				carrier.get("cell", Vector2i.ZERO), UNIT_Y_OFFSET
			) + Vector3.UP * 1.45
		if unit_id == _lifted_target_id and _is_lift_selection_active():
			var carrier_cell: Vector2i = _lift_presentation.get("destination", active_cell)
			final_position = _world_position(carrier_cell, UNIT_Y_OFFSET) + Vector3.UP * 1.45
		root.position = previous_positions.get(unit_id, final_position)
		_dynamic_root.add_child(root)
		_unit_roots[unit_id] = root
		_unit_target_positions[unit_id] = final_position
		var body := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.19
		capsule.height = 0.72
		var team_color: Color = unit.get(
			"battleColor",
			Color("65cfe1") if str(unit.get("team", "")) == "hero" else Color("f07883"),
		)
		body.mesh = capsule
		body.material_override = _material(team_color.lightened(0.18) if planned else team_color, planned)
		root.add_child(body)
		var outline := MeshInstance3D.new()
		outline.name = "CombatUnitOutline_%s" % unit_id
		var outline_capsule := CapsuleMesh.new()
		outline_capsule.radius = 0.215
		outline_capsule.height = 0.75
		outline.mesh = outline_capsule
		outline.material_override = _outline_material(team_color)
		root.add_child(outline)
		var visual_scene := unit_visual_scenes.get(str(unit.get("templateId", unit_id))) as PackedScene
		if unit.has("worldItemId") and ResourceLoader.exists(str(unit.get("worldItemScene",""))):visual_scene=load(str(unit.worldItemScene)) as PackedScene
		if visual_scene != null:
			body.visible = false
			outline.visible = false
			var visual := visual_scene.instantiate() as Node3D
			preload("res://addons/ember_animation/act_preview_bridge.gd").apply_native(visual, visual_scene.resource_path)
			visual.position.y = -0.36
			visual.scale = Vector3.ONE * CELL_SIZE * (float(unit.get("worldItemSize",16.0))/16.0 if unit.has("worldItemId") else 1.0)
			visual.name = "CombatVisual"
			if authoring_replay:
				visual.set_meta("combat_authoring_replay", true)
			root.add_child(visual)
			if visual.has_method("face_combat_direction"):
				visual.face_combat_direction(_formation_heading(_state, unit_id))
		var water_contact: Node3D = WaterContact.new()
		water_contact.name = "WaterContact"
		water_contact.set("radius_blocks", 0.27)
		water_contact.set("feet_offset_blocks", -0.30)
		root.add_child(water_contact)
		var label := Label3D.new()
		label.name = "TargetName"
		label.text = "%s%s\n%d/%d" % [
			str(unit.get("name", unit_id)),
			(" · удерживается" if not carrier_id.is_empty() else (" · план" if planned else "")),
			int(unit.get("hp", 0)), int(unit.get("maxHp", 0)),
		]
		label.position.y = 0.7
		if unit.has("worldItemId"):label.text=str(unit.name)
		label.font_size = 34
		label.outline_size = 7
		label.pixel_size = 0.0043
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = Color("ffe6a6") if planned else Color.WHITE
		label.visible = _show_target_nameplate(unit, planned or not carrier_id.is_empty())
		root.add_child(label)
		if unit_id in external_actor_ids:
			for child in root.get_children():
				if child is MeshInstance3D: child.visible = false
				elif child is Node3D and not child is Label3D and child.name != "WaterContact": child.visible = false
			label.position.y = float(external_label_offsets.get(unit_id,0.7))
		_add_status_badges(root, unit_id, unit)


func face_battle_formation(snapshot: Dictionary = {}) -> void:
	var formation := _state if snapshot.is_empty() else snapshot
	for id in actor_visuals:
		var visual := _combat_actor_visual(id)
		if is_instance_valid(visual) and visual.has_method("face_combat_direction"):
			visual.face_combat_direction(_formation_heading(formation, id))


func _formation_heading(formation: Dictionary, id: String) -> Vector3:
	var unit := Combat.unit_definition(formation, id)
	if int(unit.get("hp", 0)) <= 0 or unit.has("worldItemId") or not unit.has("cell"):
		return Vector3.ZERO
	var origin: Vector2i = unit.cell
	var nearest := INF
	var target := origin
	for other: Dictionary in formation.units.values():
		if other.team == unit.team or int(other.hp) <= 0 or other.has("worldItemId") or not other.has("cell"):
			continue
		var distance := origin.distance_squared_to(other.cell)
		if distance < nearest:
			nearest = distance
			target = other.cell
	var warning: Dictionary = formation.get("charges", {}).get(id, {})
	if not warning.get("cells", []).is_empty():
		target = warning.cells[-1]
	return to_global(_world_position(target, UNIT_Y_OFFSET)) - to_global(_world_position(origin, UNIT_Y_OFFSET))


func _is_lift_selection_active() -> bool:
	return not _lift_presentation.is_empty() and not _lifted_target_id.is_empty()


func begin_lift_presentation(plan: Dictionary) -> void:
	if not bool(plan.get("willExecute", false)):
		return
	_lift_presentation = plan.duplicate(true)
	var actor := _unit_roots.get(str(plan.get("actorId", ""))) as Node3D
	var target := _unit_roots.get(str(plan.get("occupantId", ""))) as Node3D
	if not is_instance_valid(actor) or not is_instance_valid(target):
		_lift_presentation = {}
		lift_presentation_finished.emit()
		return
	_lift_preview_tween = create_tween()
	var previous := actor.position
	var path: Array = plan.get("movementPath", []).duplicate()
	var start_index := 0
	for index in path.size():
		if actor.position.distance_to(_world_position(path[index], UNIT_Y_OFFSET)) < 0.02:
			start_index = index
	path = path.slice(start_index)
	_lift_presentation["presentationPath"] = path
	for raw_cell in path:
		var position := _world_position(raw_cell, UNIT_Y_OFFSET)
		if previous.distance_to(position) > 0.01:
			_lift_preview_tween.tween_method(_set_arc_position.bind(actor, previous, position, 0.16), 0.0, 1.0, MOVE_DURATION_PER_CELL)
		previous = position
	var lifted := previous + Vector3.UP * 1.45
	_lift_preview_tween.tween_method(_set_arc_position.bind(target, target.position, lifted, 0.18), 0.0, 1.0, LIFT_DURATION)
	_unit_target_positions[str(plan.get("actorId", ""))] = previous
	_unit_target_positions[str(plan.get("occupantId", ""))] = lifted
	_lift_preview_tween.finished.connect(_emit_lift_presentation_finished)


func _emit_lift_presentation_finished() -> void:
	if not _lift_presentation.is_empty():
		lift_presentation_finished.emit()


func lift_presentation_busy() -> bool:
	return _lift_preview_tween != null and _lift_preview_tween.is_running()


func cancel_lift_presentation() -> void:
	if _lift_presentation.is_empty():
		return
	if _lift_preview_tween != null:
		_lift_preview_tween.kill()
	var actor := _unit_roots.get(str(_lift_presentation.get("actorId", ""))) as Node3D
	var target := _unit_roots.get(str(_lift_presentation.get("occupantId", ""))) as Node3D
	_lift_preview_tween = create_tween()
	if is_instance_valid(target):
		var origin := _world_position(_lift_presentation.get("applicationCell"), UNIT_Y_OFFSET)
		_lift_preview_tween.tween_method(_set_arc_position.bind(target, target.position, origin, 0.18), 0.0, 1.0, LIFT_DURATION)
	if is_instance_valid(actor):
		var path: Array = _lift_presentation.get("presentationPath", []).duplicate()
		# Find the reached segment so cancellation halfway through approach never
		# walks the still-unvisited tail. Start at the actual interpolated position.
		var nearest := 0
		var distance := INF
		for index in path.size():
			var candidate := actor.position.distance_to(_world_position(path[index], UNIT_Y_OFFSET))
			if candidate < distance:
				distance = candidate
				nearest = index
		path = path.slice(0, nearest + 1)
		path.reverse()
		var previous := actor.position
		for raw_cell in path:
			var position := _world_position(raw_cell, UNIT_Y_OFFSET)
			if previous.distance_to(position) > 0.01:
				_lift_preview_tween.tween_method(_set_arc_position.bind(actor, previous, position, 0.16), 0.0, 1.0, MOVE_DURATION_PER_CELL)
			previous = position
	await _lift_preview_tween.finished
	_lift_presentation = {}


func finish_lift_presentation() -> void:
	if _lift_preview_tween != null:
		_lift_preview_tween.kill()
	_lift_presentation = {}


func _add_status_badges(root: Node3D, unit_id: String, unit: Dictionary) -> void:
	var visible_index := 0
	var statuses := unit.get("statuses", {}) as Dictionary
	for raw_id in statuses:
		var duration := Combat.StatusRules.remaining(statuses[raw_id])
		if duration <= 0:
			continue
		var status_id := str(raw_id)
		var definition := Combat.status_definition(status_id)
		var kind := str(definition.get("kind", "debuff"))
		var badge := Label3D.new()
		badge.name = "CombatStatus_%s_%s" % [unit_id, status_id]
		badge.text = "%s %s %s · %s" % [
			"▲" if kind == "buff" else "▼",
			str(definition.get("icon", "●")),
			str(definition.get("name", status_id)),
			Combat.StatusRules.timer_text(statuses[raw_id]),
		]
		badge.position.y = 1.03 + float(visible_index) * 0.21
		badge.font_size = 29
		badge.outline_size = 8
		badge.pixel_size = 0.0038
		badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		badge.modulate = definition.get("color", Color.WHITE)
		root.add_child(badge)
		visible_index += 1


func _capture_unit_positions() -> Dictionary:
	var result := {}
	for raw_id in _unit_roots:
		var unit_id := str(raw_id)
		var root := _unit_roots[raw_id] as Node3D
		if is_instance_valid(root):
			result[unit_id] = root.position
	return result


func _current_field_identity() -> String:
	var grid: Dictionary = _state.get("grid", {})
	return "%s|%dx%d" % [
		str(battlefield.field_id) if battlefield != null else "runtime",
		int(grid.get("width", 0)),
		int(grid.get("height", 0)),
	]


func _animate_changed_units(generation: int) -> void:
	if generation != _animation_generation:
		return
	var active_id := Combat.current_unit_id(_state)
	var staged_path: Array = _preview.get("stagedMovementPath", [])
	var travel := staged_path
	if not _previous_staged_path.is_empty() and _previous_staged_path != staged_path:
		travel = _previous_staged_path.duplicate()
		travel.reverse()
		travel.append_array(staged_path.slice(1))
	for raw_id in _unit_roots:
		var unit_id := str(raw_id)
		var root := _unit_roots[raw_id] as Node3D
		var destination: Vector3 = _unit_target_positions.get(unit_id, root.position)
		if is_instance_valid(root) and root.position.distance_to(destination) > 0.01:
			if unit_id == active_id and not travel.is_empty():
				_path_tween(root, travel)
			else:
				_arc_tween_to(root, destination, STAGED_MOVE_DURATION, 0.18)


func _play_action_animations(animations: Array, generation: int) -> void:
	for index in animations.size():
		if generation != _animation_generation:
			return
		var packet: Dictionary = animations[index]
		var before: Dictionary = packet.before
		var resolved: Dictionary = packet.resolved
		var after: Dictionary = packet.get("after", {})
		if after.is_empty():
			after = animations[index + 1].before if index + 1 < animations.size() else _presentation_final
		var actor_id := str(resolved.get("actorId", ""))
		var actor_root := _presentation_root(actor_id)
		var visual := _combat_actor_visual(actor_id)
		var action := Combat.command_definition(before, str(resolved.get("actionId", "")))
		var style := ActionEffects.style_for(action, resolved)
		var control_wait := bool(resolved.get("blockedRelease", false)) \
			or (resolved.has("automaticControl") and str(resolved.get("actionId", "")).is_empty())
		if _camera_rig != null and _camera_rig.smart_view_active() and not control_wait and is_instance_valid(actor_root):
			var destination := _action_aim(before, resolved, actor_root)
			var points := PackedVector3Array([actor_root.global_position + Vector3.UP * 0.52, to_global(destination)])
			var preparation_area: Array = (resolved.get("prepareCharge", {}) as Dictionary).get("cells", resolved.get("areaCells", []))
			_append_camera_cells(points, preparation_area)
			_append_camera_cells(points, resolved.get("movementPath", []))
			_camera_rig.frame_tactical(points, _camera_safe_area(), true)
		action_phase.emit(&"prepare", resolved)
		var movement := _path_tween(actor_root, resolved.get("movementPath", []),
			bool(resolved.get("releaseCharge", false)), before, resolved.get("actorRelocationKind", "") == "teleport")
		if not await _wait_presentation(movement, generation):
			return
		var aim := _action_aim(before, resolved, actor_root)
		var from := actor_root.position + Vector3.UP * 0.48 if is_instance_valid(actor_root) else aim
		var preparation: Dictionary = resolved.get("prepareCharge", {})
		var partner_id := str(resolved.get("partnerId", ""))
		if not partner_id.is_empty() and partner_id != actor_id:
			_pulse_tween(actor_root, 1.12)
			_pulse_tween(_presentation_root(partner_id), 1.12)
		if style == "guard":
			_pulse_tween(actor_root, 1.16)
		if resolved.get("actionId") == "remote_relay":
			_pulse_tween(_dynamic_root.get_node_or_null("CombatGeoFocus3D") as Node3D, 1.22)
		if not preparation.is_empty():
			for cell: Vector2i in preparation.get("cells", resolved.get("areaCells", [])):
				_effects.cue("utility", _world_position(cell, 0.16), presentation_speed)
			if not await _presentation_delay(0.13, generation):
				return
		elif not control_wait:
			if resolved.get("passageSwitched", false) and is_instance_valid(visual) and visual.has_method("play_combat_clip"):
				visual.play_combat_clip(&"attack")
			if not await _play_windup(visual, actor_root, style, from, aim, generation):
				return
			var release: Vector3 = _release_origin if _release_origin.is_finite() else from
			action_phase.emit(&"release", resolved)
			if style in ["shot", "water", "fire", "frost"] and not await _wait_presentation(_effects.launch(style, release, aim, presentation_speed), generation):
				return
			if style == "lightning":
				_effects.trace(style, release, aim, presentation_speed)
			elif style == "melee":
				_effects.trace(style, release, aim, presentation_speed)
			if not await _play_throw_cue(before, resolved, actor_root, generation):
				return
		_show_surface_steam(before, resolved)
		_apply_projected_contact(after, resolved)
		for event: Dictionary in resolved.get("reactionEvents", []):
			if event.kind in ["barrier", "cover"]:
				var defender := _presentation_root(str(event.ownerId))
				if is_instance_valid(defender):
					_effects.cue("guard", defender.position + Vector3.UP * 0.3, presentation_speed)
		action_phase.emit(&"impact", resolved)
		if preparation.is_empty() and not control_wait:
			_show_action_contacts(before, resolved, style, aim)
			_play_object_breaks(before, resolved)
		if not await _play_displacements(before, resolved, generation):
			return
		if not await _presentation_delay(0.15 if preparation.is_empty() else 0.08, generation):
			return
		if is_instance_valid(visual):
			if visual.has_method("finish_combat_cue"):
				visual.finish_combat_cue()
			elif visual.has_method("play_combat_clip"):
				visual.play_combat_clip(&"idle")
		for id in _unit_roots:
			var projected := _presentation_root(id)
			if is_instance_valid(projected):
				projected.visible = int(Combat.unit_definition(after, id).get("hp", 0)) > 0
		action_phase.emit(&"recovery", resolved)
	if generation != _animation_generation:
		return
	if _camera_rig != null and _camera_rig.tactical:
		_camera_rig.end_action_view()
	_state = _presentation_final
	_presentation_busy = false
	_presentation_final = {}
	_rebuild_projection()
	action_presentation_finished.emit()


func _play_windup(visual: Node, actor_root: Node3D, style: String, from: Vector3, aim: Vector3, generation: int) -> bool:
	_release_origin = Vector3.INF
	var direction := (to_global(aim) - to_global(from)).slide(Vector3.UP)
	if direction.is_zero_approx():
		direction = visual.combat_forward() if is_instance_valid(visual) and visual.has_method("combat_forward") else Vector3.ZERO
	if is_instance_valid(visual) and visual.has_method("face_combat_direction"):
		visual.face_combat_direction(direction)
	if is_instance_valid(visual) and visual.has_method("begin_combat_cue"):
		var marker := func(id: StringName, _clip: StringName):
			if id == &"impact" and not _release_origin.is_finite():
				_release_origin = from
		var release := func(origin: Vector3, _direction: Vector3): _release_origin = to_local(origin)
		visual.connect("animation_marker", marker)
		visual.connect("spell_released", release)
		_cue_visual = visual
		_cue_marker = marker
		_cue_release = release
		var started: bool = visual.begin_combat_cue(style, direction, to_global(aim), presentation_speed)
		if started:
			var authored_delay: float = visual.combat_release_delay()
			var remaining := (authored_delay + 0.35) / presentation_speed
			while generation == _animation_generation and is_instance_valid(visual) and not _release_origin.is_finite() and remaining > 0.0:
				var delta: float = await _presentation_frame
				remaining -= delta
		if generation == _animation_generation:
			_disconnect_cue_signals()
		if started:
			return generation == _animation_generation
	if generation != _animation_generation:
		return false
	if style == "melee" and is_instance_valid(visual) and visual.has_method("play_combat_clip"):
		visual.play_combat_clip(&"attack")
	elif style == "melee":
		return await _wait_presentation(_lunge_tween(actor_root, aim), generation)
	else:
		_effects.cue(style, from, presentation_speed, 0.65)
	return await _presentation_delay(0.16, generation)


func _action_aim(before: Dictionary, resolved: Dictionary, actor: Node3D) -> Vector3:
	var cell: Vector2i = resolved.get("targetCell", Combat.INVALID_CELL)
	if not Grid.is_inside(before, cell):
		cell = resolved.get("chargeTargetCell", Combat.INVALID_CELL)
	if Grid.is_inside(before, cell):
		return _world_position(cell, 0.31)
	var target := _presentation_root(str(resolved.get("targetId", "")))
	if is_instance_valid(target):
		return target.position + Vector3.UP * 0.32
	return actor.position + Vector3.UP * 0.38 if is_instance_valid(actor) else Vector3.ZERO


func _combat_actor_visual(id: String) -> Node:
	var external: Variant = actor_visuals.get(id)
	if is_instance_valid(external):
		return external as Node
	var actor := _presentation_root(id)
	return actor.get_node_or_null("CombatVisual") if is_instance_valid(actor) else null


func _presentation_root(id: String) -> Node3D:
	var candidate: Variant = _unit_roots.get(id)
	return candidate as Node3D if is_instance_valid(candidate) else null


func _wait_presentation(tween: Tween, generation: int) -> bool:
	if tween == null:
		return generation == _animation_generation
	_active_presentation_tween = tween
	var deadline := Time.get_ticks_msec() + 4000
	while tween.is_valid() and tween.is_running() and generation == _animation_generation and Time.get_ticks_msec() < deadline:
		await _presentation_frame
	if tween.is_valid() and tween.is_running():
		tween.kill()
	if _active_presentation_tween == tween:
		_active_presentation_tween = null
	return generation == _animation_generation


func _presentation_delay(seconds: float, generation: int) -> bool:
	var remaining := seconds / presentation_speed
	while remaining > 0.0 and generation == _animation_generation:
		var delta: float = await _presentation_frame
		remaining -= delta
	return generation == _animation_generation


func _play_throw_cue(before: Dictionary, resolved: Dictionary, actor: Node3D, generation: int) -> bool:
	var action := Combat.command_definition(before, str(resolved.get("actionId", "")))
	var effect := str(action.get("effect", ""))
	var id := str(resolved.get("targetId", ""))
	if effect in ["held_throw", "held_lower"]:
		id = str(resolved.get("releaseHold", {}).get("targetId", ""))
	elif effect != "lift_throw":
		return true
	var root := _presentation_root(id)
	var cell: Vector2i = resolved.get("moves", {}).get(id, Combat.INVALID_CELL)
	if not is_instance_valid(root) or not Grid.is_inside(before, cell):
		return true
	var at := _world_position(cell, UNIT_Y_OFFSET)
	if effect == "lift_throw":
		return await _wait_presentation(_lift_throw_tween(root, actor, at), generation)
	var impact_cell: Vector2i = resolved.get("objectImpactCell", cell)
	var arc := _arc_tween_to(root, _world_position(impact_cell, UNIT_Y_OFFSET), 0.40, 0.83 if effect == "held_throw" else 0.18)
	if not await _wait_presentation(arc, generation):
		return false
	if impact_cell != cell:
		return await _wait_presentation(_arc_tween_to(root, at, 0.20, 0.25), generation)
	return true


func _play_displacements(before: Dictionary, resolved: Dictionary, generation: int) -> bool:
	for id in resolved.get("moves", {}):
		if id == resolved.get("actorId"):
			continue
		var mover := _presentation_root(id)
		var path: Array = resolved.get("iceSlides", {}).get(id, [])
		var drift: Tween
		if path.size() > 1 and is_instance_valid(mover):
			drift = mover.create_tween().set_speed_scale(presentation_speed)
			for index in range(1, path.size()):
				drift.tween_property(mover, "position", _world_position(path[index], UNIT_Y_OFFSET), MOVE_DURATION_PER_CELL)
		else:
			drift = _arc_tween_to(mover, _world_position(resolved.moves[id], UNIT_Y_OFFSET), 0.25, 0.32)
		if not await _wait_presentation(drift, generation):
			return false
	return true


func _apply_projected_contact(after: Dictionary, resolved: Dictionary) -> void:
	var threat_changed: bool = _state.get("charges", {}) != after.get("charges", {})
	var old_coordinates := {}
	for patch: Dictionary in resolved.get("cellChanges", {}).values():
		var cell: Vector2i = patch.get("cell", Combat.INVALID_CELL)
		if Grid.is_inside(_state, cell):
			old_coordinates[cell] = _map_cell(cell)
	_state = after
	if threat_changed:
		_refresh_field_overlays()
	for id in resolved.get("restoreHp", {}):
		if int(resolved.restoreHp[id]) > 0 and _presentation_root(id) == null:
			_add_units({}, true)
			break
	for cell: Vector2i in old_coordinates:
		_grid_map.set_cell_item(old_coordinates[cell], GridMap.INVALID_CELL_ITEM)
		_grid_map.set_cell_item(_map_cell(cell), _item_for(cell))
	if not old_coordinates.is_empty():
		var surface := _overlay_root.get_node_or_null("WorldSurfaceStates")
		if surface != null:
			_overlay_root.remove_child(surface)
			surface.queue_free()
		_sync_painted_ice()
		_add_world_surface_states()
		if not existing_world_surface:
			_refresh_visual_surface()
	for id in _unit_roots:
		var projected := _presentation_root(id)
		if not is_instance_valid(projected):
			continue
		var unit := Combat.unit_definition(after, id)
		if unit.is_empty():
			continue
		var nameplate := projected.get_node_or_null("TargetName") as Label3D
		if nameplate != null and not unit.has("worldItemId"):
			nameplate.text = "%s\n%d/%d" % [unit.get("name", id), int(unit.get("hp", 0)), int(unit.get("maxHp", 0))]
			nameplate.visible = _show_target_nameplate(unit, false)
		for child in projected.get_children():
			if child.name.begins_with("CombatStatus_"):
				projected.remove_child(child)
				child.queue_free()
		if int(unit.get("hp", 0)) > 0:
			_add_status_badges(projected, id, unit)


func _show_action_contacts(before: Dictionary, resolved: Dictionary, style: String, aim: Vector3) -> void:
	var events: Dictionary = resolved.get("contactEvents", {}).duplicate()
	for id in resolved.get("damage", {}):
		if id not in events: events[id] = "hit"
	for id in resolved.get("restoreHp", {}):
		if int(resolved.restoreHp[id]) > int(Combat.unit_definition(before, id).get("hp", 0)):
			events[id] = "heal"
	var area: Array = resolved.get("areaCells", [])
	if events.is_empty() and resolved.get("cellChanges", {}).is_empty() and area.is_empty():
		_effects.cue(style, aim, presentation_speed)
	for id in events:
		var root := _presentation_root(id)
		if not is_instance_valid(root):
			continue
		var point := root.position + Vector3.UP * 0.33
		var event := str(events[id])
		var text := ""
		var cue := style
		match event:
			"miss":
				cue = "miss"
				text = "Мимо"
			"immune":
				cue = "immune"
				text = "Иммунитет"
			"guard":
				cue = "guard"
				text = "Блок"
			"heal":
				cue = "heal"
				text = "+%d HP" % (int(resolved.restoreHp[id]) - int(Combat.unit_definition(before, id).get("hp", 0)))
		if event in ["hit", "guard", "immune"] and int(resolved.get("damage", {}).get(id, 0)) > 0:
			text = "%s−%d HP" % ["" if text.is_empty() else text + " · ", int(resolved.damage[id])]
		_effects.cue(cue, point, presentation_speed)
		if not text.is_empty():
			_effects.caption(text, cue, point + Vector3.UP * 0.52, presentation_speed)
		var source: Vector2i = resolved.get("conductionSources", {}).get(id, Combat.INVALID_CELL)
		if Grid.is_inside(before, source):
			_effects.trace("lightning", _world_position(source, 0.29), point, presentation_speed)
	var changed: Dictionary = resolved.get("cellChanges", {})
	for cell: Vector2i in area:
		if Grid.is_inside(_state, cell) and not changed.has(Grid.cell_key(cell)):
			_effects.cue(style, _world_position(cell, 0.14), presentation_speed, 0.68, false)
	for patch: Dictionary in changed.values():
		var cell: Vector2i = patch.get("cell", Combat.INVALID_CELL)
		if not Grid.is_inside(_state, cell):
			continue
		var old: Array = Terrain.cell_definition(before, cell).get("tags", [])
		var tags: Array = patch.get("tags", old)
		var skin := style
		if "frozen" in tags and "frozen" not in old: skin = "frost"
		elif EffectRules.burning_surface(tags) and not EffectRules.burning_surface(old): skin = "fire"
		elif "wet" in tags and ("wet" not in old or EffectRules.burning_surface(old)): skin = "water"
		_effects.cue(skin, _world_position(cell, 0.14), presentation_speed, 1.12)
	var reaction := str(resolved.get("reaction", ""))
	if not reaction.is_empty() and (not resolved.get("cellChanges", {}).is_empty() or not resolved.get("conductionSources", {}).is_empty()):
		_effects.caption(reaction, style, aim + Vector3.UP * 0.9, presentation_speed)


func _play_object_breaks(before: Dictionary,resolved: Dictionary) -> void:
	if authoring_replay:
		return
	for id in before.get("units",{}):
		var item: Dictionary=before.units[id]
		if not item.has("worldItemId") or not item.get("worldItemBreakable",false) or int(item.get("hp",0))<=0:continue
		if int(resolved.get("damage",{}).get(id,0))<=0:continue
		var object_root:=_unit_roots.get(id) as Node3D
		var path:=str(item.get("worldItemBreakEffect",""))
		if object_root==null or path.is_empty() or not ResourceLoader.exists(path):continue
		var fragments:=load(path).instantiate() as Node3D
		get_tree().current_scene.add_child(fragments)
		var pose:=object_root.global_transform.orthonormalized()
		pose.origin=object_root.to_global(Vector3(0,-0.36,0))
		var world_size:=float(item.worldItemSize)/16.0*CELL_SIZE*object_root.global_basis.get_scale().x
		fragments.play(pose,world_size,Vector3.UP)
		object_root.visible=false


func _path_tween(root: Node3D, raw_path: Variant, charge := false, before: Dictionary = {}, teleport_end := false) -> Tween:
	if not is_instance_valid(root) or not (raw_path is Array):
		return null
	if not raw_path.is_empty() and raw_path[-1] is Vector2i:
		var final_position := _world_position(raw_path[-1], UNIT_Y_OFFSET)
		# The player already saw staged movement. Do not rewind that actor to the
		# canonical origin when the action is finally committed.
		if root.position.distance_to(final_position) <= 0.01:
			return null
	var tween := root.create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	var visual := _combat_actor_visual(str(root.get_meta("combatUnitId", "")))
	if visual != null and not visual.has_method("play_combat_clip"):
		visual = null
	var forward: Vector3 = visual.combat_forward() if visual != null else Vector3.ZERO
	var planned_start := root.position
	var terrain := _state if before.is_empty() else before
	var segment_count := 0
	var path_start := 0
	if not charge:
		for index in range(1, raw_path.size()):
			if not raw_path[index - 1] is Vector2i or not raw_path[index] is Vector2i:
				continue
			var start := _world_position(raw_path[index - 1], UNIT_Y_OFFSET)
			var end := _world_position(raw_path[index], UNIT_Y_OFFSET)
			if Geometry3D.get_closest_point_to_segment(planned_start, start, end).distance_to(planned_start) <= 0.02:
				path_start = index
				break
	for index in range(path_start, raw_path.size()):
		var raw_cell: Variant = raw_path[index]
		if not (raw_cell is Vector2i):
			continue
		var destination := _world_position(raw_cell, UNIT_Y_OFFSET)
		if planned_start.distance_to(destination) <= 0.01:
			planned_start = destination
			continue
		if teleport_end and index == raw_path.size() - 1:
			tween.tween_callback(func() -> void: root.position = destination)
			segment_count += 1
			break
		var segment_start := planned_start
		var glide := not charge and Terrain.is_ice_slide_step(terrain, raw_path, index)
		var step_time := 0.09 if charge else (MOVE_DURATION_PER_CELL if glide else 0.22)
		var step_distance := (destination - segment_start).slide(Vector3.UP).length()
		var duration := maxf(0.06, step_time * step_distance / CELL_SIZE)
		if visual != null:
			var displacement := to_global(destination) - to_global(segment_start)
			var heading := displacement.slide(Vector3.UP).normalized()
			var rate := presentation_speed if _presentation_busy else 1.0
			var speed := displacement.slide(Vector3.UP).length() * rate / duration
			if not glide and not heading.is_zero_approx() and forward.dot(heading) < 0.985:
				tween.tween_callback(_start_route_step.bind(visual, Vector3.ZERO, 0.0, true))
				tween.tween_method(_face_route_heading.bind(visual, forward, heading), 0.0, 1.0, 0.07)
			tween.tween_callback(_start_route_step.bind(visual, heading, speed, glide))
			forward = heading
		if charge or visual != null or glide:
			tween.tween_method(_set_route_position.bind(root, segment_start, destination), 0.0, 1.0, duration).set_trans(Tween.TRANS_LINEAR)
		else:
			tween.tween_method(
				_set_arc_position.bind(root, segment_start, destination, 0.16),
				0.0,
				1.0,
				MOVE_DURATION_PER_CELL,
			)
		planned_start = destination
		segment_count += 1
	if segment_count == 0:
		tween.kill()
		return null
	if visual != null:
		tween.tween_callback(_start_route_step.bind(visual, Vector3.ZERO, 0.0, true))
	if _presentation_busy:
		tween.set_speed_scale(presentation_speed)
	return tween


func _face_route_heading(weight: float, visual: Node, from: Vector3, to: Vector3) -> void:
	if not is_instance_valid(visual):
		return
	var yaw := lerp_angle(atan2(from.x, from.z), atan2(to.x, to.z), weight)
	visual.face_combat_direction(Vector3(sin(yaw), 0.0, cos(yaw)))


func _start_route_step(visual: Node, heading: Vector3, speed: float, sliding: bool) -> void:
	if is_instance_valid(visual):
		if not heading.is_zero_approx():
			visual.face_combat_direction(heading)
		visual.play_combat_clip(&"idle" if sliding else &"walk", speed)


func _set_route_position(weight: float, root: Node3D, from: Vector3, to: Vector3) -> void:
	if is_instance_valid(root):
		root.position = from.lerp(to, weight)
		var id := str(root.get_meta("combatUnitId", ""))
		if actor_visuals.has(id):
			projected_actor_moved.emit(id)


func _arc_tween_to(root: Node3D, destination: Vector3, duration: float, height: float) -> Tween:
	if not is_instance_valid(root) or root.position.distance_to(destination) <= 0.01:
		return null
	var start := root.position
	var tween := root.create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(
		_set_arc_position.bind(root, start, destination, height), 0.0, 1.0, duration
	)
	return tween


func _lift_throw_tween(root: Node3D, actor_root: Node3D, destination: Vector3) -> Tween:
	if not is_instance_valid(root):
		return null
	var start := root.position
	var carrier := actor_root.position if is_instance_valid(actor_root) else start
	var lifted := carrier + Vector3.UP * 1.45
	var tween := root.create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	# A player-selected target is already held above the carrier while choosing
	# the landing cell. AI actions still include the complete lift phase.
	if start.distance_to(lifted) > 0.03:
		tween.tween_method(
			_set_arc_position.bind(root, start, lifted, 0.18), 0.0, 1.0, LIFT_DURATION
		)
	tween.tween_interval(0.08)
	tween.tween_method(
		_set_arc_position.bind(root, lifted, destination, 1.0), 0.0, 1.0, THROW_DURATION
	)
	return tween


func _lunge_tween(root: Node3D, target_position: Vector3) -> Tween:
	if not is_instance_valid(root) or target_position == Vector3.INF:
		return null
	var start := root.position
	var destination := start.lerp(target_position, 0.24)
	if start.distance_to(destination) <= 0.01:
		return null
	var tween := root.create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(root, "position", destination, 0.1)
	tween.tween_property(root, "position", start, 0.12)
	return tween


func _pulse_tween(root: Node3D, amount: float) -> Tween:
	if not is_instance_valid(root):
		return null
	var tween := root.create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(root, "scale", Vector3(amount, 2.0 - amount, amount), 0.1)
	tween.tween_property(root, "scale", Vector3.ONE, 0.14)
	return tween


func _set_arc_position(
	weight: float,
	root: Node3D,
	start: Vector3,
	destination: Vector3,
	height: float,
) -> void:
	if not is_instance_valid(root):
		return
	root.position = ArcMotion.position_at(start,destination,weight,height)


func _add_focus() -> void:
	var focus := Grid.focus_definition(_state)
	if focus.is_empty():
		return
	var cell: Vector2i = focus.get("cell", Vector2i(-1, -1))
	if not Grid.is_inside(_state, cell):
		return
	var root := Node3D.new()
	root.name = "CombatGeoFocus3D"
	root.position = _world_position(cell, 0.34)
	_dynamic_root.add_child(root)
	var activated: bool = "activated" in Grid.cell_definition(_state, cell).get("tags", [])
	var focus_color := Color("79d8a3") if activated else Color("ffbf47")
	var mesh_instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.1
	mesh.bottom_radius = 0.23
	mesh.height = 0.58
	mesh.radial_segments = 6
	mesh.material = _material(focus_color, true)
	mesh_instance.mesh = mesh
	root.add_child(mesh_instance)
	var label := Label3D.new()
	label.name = "CombatFocusState"
	label.text = "✓ УЗЕЛ АКТИВЕН" if activated else "УЗЕЛ"
	label.position.y = 0.72
	label.font_size = 30
	label.outline_size = 7
	label.pixel_size = 0.0038
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = focus_color
	root.add_child(label)


func _add_deployment_markers() -> void:
	if battlefield == null:
		return
	for index in battlefield.party_deployment_cells.size():
		_add_deployment_marker(
			battlefield.party_deployment_cells[index], "Г%d" % (index + 1), Color("62d7e6")
		)
	for index in battlefield.enemy_deployment_cells.size():
		_add_deployment_marker(
			battlefield.enemy_deployment_cells[index], "В%d" % (index + 1), Color("f07883")
		)


func _add_prebattle_deployment_markers() -> void:
	for cell in _deployment_allowed_cells:
		var color := Color("35dcea")
		var text := Grid.cell_label(cell)
		for raw_id in _deployment_placement:
			var hero_id := str(raw_id)
			if _deployment_placement[hero_id] == cell and hero_id == _deployment_selected_hero_id:
				color = Color("d9ffff")
				text = "ВЫБРАН"
				break
		_add_deployment_marker(cell, text, color)


func _refresh_deployment_cursor() -> void:
	var root := _overlay_root.get_node_or_null("CombatDeploymentCursor") as Node3D
	if not _deployment_active or not Grid.is_inside(_state, _deployment_hover_cell):
		if root != null:
			root.visible = false
		return
	var occupant_id := Grid.occupant_id(_state, _deployment_hover_cell)
	var occupant := Combat.unit_definition(_state, occupant_id)
	var valid := (
		_deployment_hover_cell in _deployment_allowed_cells
		and not Grid.is_blocked(_state, _deployment_hover_cell)
		and not Grid.is_focus_cell(_state, _deployment_hover_cell)
		and (occupant.is_empty() or str(occupant.get("team", "")) == "hero")
	)
	var color := Color("e8ffff") if valid else Color("ff6677")
	if root == null:
		root = Node3D.new()
		root.name = "CombatDeploymentCursor"
		var ring := MeshInstance3D.new()
		ring.name = "Ring"
		var torus := TorusMesh.new()
		torus.inner_radius = CELL_SIZE * 0.31
		torus.outer_radius = CELL_SIZE * 0.48
		torus.rings = 24
		torus.ring_segments = 10
		ring.mesh = torus
		root.add_child(ring)
		var label := Label3D.new()
		label.name = "Label"
		label.font_size = 34
		label.outline_size = 9
		label.pixel_size = 0.0038
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		root.add_child(label)
		root.set_meta("valid_material", _material(Color("e8ffff"), true, true))
		root.set_meta("invalid_material", _material(Color("ff6677"), true, true))
		_overlay_root.add_child(root)
	root.visible = true
	root.position = _world_position(_deployment_hover_cell, TILE_HEIGHT * 0.96)
	var ring := root.get_node("Ring") as MeshInstance3D
	ring.material_override = root.get_meta(
		"valid_material" if valid else "invalid_material"
	) as Material
	var label := root.get_node("Label") as Label3D
	label.text = "%s · %s" % [
		"ЦЕЛЬ" if valid else "НЕДОСТУПНО",
		Grid.cell_label(_deployment_hover_cell),
	]
	label.position = Vector3(0.0, 0.72, 0.0)
	label.modulate = color


func _add_deployment_marker(cell: Vector2i, text: String, color: Color) -> void:
	if not battlefield.contains(cell):
		return
	var root := Node3D.new()
	root.name = "CombatDeployment_%s" % text
	root.position = _world_position(cell, TILE_HEIGHT * 0.62)
	_overlay_root.add_child(root)
	var plate := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(CELL_SIZE * 0.58, CELL_SIZE * 0.58)
	var plate_color := color
	plate_color.a = 0.38
	plane.material = _material(plate_color, true, true)
	plate.mesh = plane
	root.add_child(plate)
	var label := Label3D.new()
	label.text = text
	label.position.y = 0.025
	label.rotation_degrees.x = -90.0
	label.font_size = 30
	label.outline_size = 6
	label.pixel_size = 0.004
	label.modulate = color.lightened(0.18)
	root.add_child(label)


func _refresh_field_overlays() -> void:
	for child in _overlay_root.get_children():
		if child.name not in ["WorldSurfaceStates", "WorldSurfacePreview", "WorldCellEdges", "CombatThreatLabels"]:
			(child as Node3D).hide()
	_add_overlays()


func _refresh_target_nameplates() -> void:
	for id in _unit_roots:
		var root: Node3D = _unit_roots[id]
		var label := root.get_node_or_null("TargetName") as Label3D
		if label == null:
			continue
		var unit := Combat.unit_definition(_state, str(id))
		label.visible = _show_target_nameplate(unit, label.text.contains(" · план") or label.text.contains(" · удерживается"))


func _show_target_nameplate(unit: Dictionary, carries_context: bool) -> bool:
	# Pointer picking still uses the nameplate position when the HUD owns the text.
	return _storybook_art < POLISHED_STORYBOOK_ART or _deployment_active or carries_context or unit.has("worldItemId")


func _refresh_threat_labels(charges: Dictionary) -> void:
	var labels := _overlay_root.get_node_or_null("CombatThreatLabels") as Node3D
	if labels != null and labels.get_meta("charges") == charges:
		return
	if labels != null:
		_overlay_root.remove_child(labels)
		labels.queue_free()
	if charges.is_empty():
		return
	labels = Node3D.new()
	labels.name = "CombatThreatLabels"
	labels.set_meta("charges", charges.duplicate(true))
	_overlay_root.add_child(labels)
	for intent: Dictionary in charges.values():
		var cells: Array = intent.get("cells", [])
		if cells.is_empty():
			continue
		if intent.has("openCell"):
			_add_threat_label(labels, cells[0], "Закроется", Color("ff855a"))
			_add_threat_label(labels, intent.openCell, "Откроется", Color("72f3d1"))
		else:
			_add_threat_label(labels, cells[0], "Угроза · " + str(intent.get("name", "Подготовка")), Color("ff9f91"))


func _add_overlays() -> void:
	var surface_grid := _overlay_root.get_node_or_null("WorldCellEdges")
	if surface_grid != null: surface_grid.begin_cells()
	if _deployment_active:
		if surface_grid != null: surface_grid.commit_cells()
		return
	var active_id := Combat.current_unit_id(_state)
	var active := Combat.unit_definition(_state, active_id)
	var preview := {} if _presentation_busy else _preview
	var reachable: Array = preview.get("movementCells", [])
	if not _presentation_busy and _move_mode and not preview.has("movementCells"):
		reachable = Grid.reachable_cells(_state, active_id)
	var ice_entries: Array = preview.get("iceMoveCells", [])
	var show_walkable: bool = (
		surface_grid != null and surface_grid.has_terrain3d and active.get("team") == "hero"
		and Combat.outcome(_state) == "active"
	)
	var walkable_color := Color(0.16, 0.86, 0.94, 0.42)
	if _storybook_art > 0:
		walkable_color = Color(0.21, 0.86, 0.77, 0.47)
	if preview.get("fieldWalk", false):
		walkable_color.a *= 0.62
	if _storybook_art == REFINED_STORYBOOK_ART:
		walkable_color = Color(0.25, 0.9, 0.81, 0.39 if preview.get("fieldWalk", false) else 0.52)
	var valid_targets: Array[String] = []
	var valid_target_cells: Array[Vector2i] = []
	if not _presentation_busy:
		valid_targets = _valid_targets_from_staged_state()
		if preview.has("directTargetCells"):
			valid_target_cells.assign(preview.directTargetCells)
		else:
			valid_target_cells = _valid_target_cells_from_staged_state()
	var mobility: bool = preview.get("intentMode") == "mobility"
	var polished := _storybook_art >= POLISHED_STORYBOOK_ART
	var refined := _storybook_art == REFINED_STORYBOOK_ART
	var action := Combat.command_definition(_state, _selected_action)
	var element := str(action.get("element", ""))
	var magic := element not in ["", "physical"]
	var special_stop: Vector2i = preview.get("specialDestination", Combat.INVALID_CELL)
	var approach_destination: Vector2i = preview.get(
		"approachDestination", Combat.INVALID_CELL
	)
	var approach_fallback := bool(preview.get("approachFallbackDefend", false))
	var approach_path: Array[Vector2i] = []
	for raw_cell in preview.get("approachPath", []):
		if raw_cell is Vector2i:
			approach_path.append(raw_cell)
	var ice_move_preview := _move_mode and Terrain.path_slides(_state, approach_path)
	var elemental_intent: Dictionary = preview.get("elementalIntent", {})
	var reactions: Dictionary = elemental_intent.get("cellKinds", {})
	var reaction_cells: Array = elemental_intent.get("cells", [])
	var conducts := EffectRules.has_impact(action, EffectRules.Impact.CONDUCT)
	var footprint: Array = preview.get("footprint", [])
	var cast_cells: Array = preview.get("castCells", [])
	var secondary_cells: Array = preview.get("secondaryCells", [])
	if not _presentation_busy and not preview.has("secondaryCells") and str(Combat.command_definition(_state, _selected_action).get("effect", "")) == "lift_throw" and not _selected_target.is_empty():
		secondary_cells = Grid.approach_secondary_cells(_state, _selected_action, _selected_target, _pending_cell)

	var danger := Combat.charge_cells(_state) if Combat.outcome(_state) == "active" else {}
	var opening := Combat.INVALID_CELL
	var charges: Dictionary = _state.get("charges", {}) if Combat.outcome(_state) == "active" else {}
	_refresh_threat_labels(charges)
	for intent: Dictionary in charges.values():
		if intent.has("openCell"):
			opening = intent.openCell
	for y in int((_state.get("grid", {}) as Dictionary).get("height", Grid.HEIGHT)):
		for x in int((_state.get("grid", {}) as Dictionary).get("width", Grid.WIDTH)):
			var cell := Vector2i(x, y)
			var color := Color.TRANSPARENT
			if cell == special_stop:
				color = Color("a889f6")
				color.a = 0.62
			elif cell == approach_destination:
				color = (
					Color(0.66, 0.58, 1.0, 0.66)
					if approach_fallback
					else Color(0.43, 0.99, 0.83, 0.68) if _storybook_art > 0 else Color(0.36, 0.92, 0.58, 0.62)
				)
			elif cell in approach_path:
				if ice_move_preview:
					color = Color(0.11, 0.47, 0.92, 0.66)
				else:
					color = Color(0.58, 0.52, 0.92, 0.24) if approach_fallback else Color(0.30, 0.78, 0.52, 0.22)
			elif _is_changed_cell(cell):
				color = Color(0.58, 0.86, 1.0, 0.52)
			elif not _presentation_busy and cell == _pending_cell and cell != active.get("cell", Vector2i(-1, -1)):
				color = Color(1.0, 0.78, 0.25, 0.56)
			elif _move_mode and cell in reachable and not Grid.is_focus_cell(_state, cell):
				color = walkable_color if show_walkable or _storybook_art > 0 or preview.get("fieldWalk", false) else Color(0.35, 0.95, 0.57, 0.36)
			elif _move_mode and cell in ice_entries:
				color = Color(0.32, 0.75, 1.0, 0.32)
			elif cell in secondary_cells:
				color = (
					Color(1.0, 0.72, 0.20, 0.70)
					if cell == _secondary_cell
					else Color(1.0, 0.72, 0.20, 0.34)
				)
			elif cell == _target_cell and cell in valid_target_cells and not mobility:
				color = Color(0.88, 0.70, 0.26, 0.70)
			if color.a <= 0.0 and cell in cast_cells:
				color = Color(0.58, 0.43, 0.91, 0.29) if mobility else Color(0.50, 0.70, 0.98, 0.30) if _storybook_art > 0 else Color(0.39, 0.63, 0.95, 0.22)
				if polished:
					color = Color(0.70, 0.51, 0.99, 0.34) if mobility else Color(0.41, 0.62, 0.99, 0.35) if magic else Color(0.97, 0.72, 0.32, 0.30)
				if refined:
					color = Color(0.73, 0.52, 1.0, 0.39) if mobility else Color(0.46, 0.65, 1.0, 0.37) if magic else Color(0.98, 0.67, 0.30, 0.35)
			if cell in footprint and not mobility:
				color = Color(1.0, 0.44, 0.28, 0.55) if _storybook_art > 0 else Color(0.95, 0.69, 0.28, 0.42)
				if polished:
					color = Color(0.45, 0.60, 1.0, 0.58) if magic else Color(1.0, 0.68, 0.32, 0.56)
				if refined:
					color = Color(0.51, 0.62, 1.0, 0.61) if magic else Color(1.0, 0.46, 0.30, 0.61)
			var reactive := cell in reaction_cells
			if not mobility and (cell in footprint or (polished and reactive)):
				match reactions.get(cell, ""):
					"thaw", "soak", "quench_oil", "quench_leaves":
						color = Color(0.18, 0.73, 1.0, 0.65)
					"freeze":
						color = Color(0.48, 0.77, 1.0, 0.72)
					"ignite_oil", "ignite_leaves":
						color = Color(1.0, 0.32, 0.1, 0.65)
					_:
						if polished and reactive:
							color = Color(0.31, 0.95, 0.98, 0.75) if conducts else Color(0.59, 0.86, 0.96, 0.64)
			if cell == preview.get("applicationCell", Combat.INVALID_CELL) and not bool(preview.get("ok", true)):
				color = Color(0.95, 0.22, 0.28, 0.50)
			var occupant := _display_occupant(cell)
			if not occupant.is_empty() and occupant == _selected_target and occupant in valid_targets and (not polished or (cell not in footprint and not reactive)):
				color = Color(1.0, 0.80, 0.36, 0.38) if cell not in approach_path and cell != approach_destination else color
			var shows_surface := false
			if existing_world_surface and _is_changed_cell(cell):
				var projected_tags: Array = _projected_cell_definition(cell).get("tags", [])
				shows_surface = "frozen" in projected_tags or "wet" in projected_tags or "oil" in projected_tags \
					or EffectRules.burning_surface(projected_tags)
			if danger.has(cell):
				_add_overlay(cell, Color(1.0, 0.31, 0.36, 0.74) if polished else Color(1.0, 0.26, 0.13, 0.72))
			elif cell == opening:
				_add_overlay(cell, Color(0.13, 0.94, 0.78, 0.80))
			elif color.a > 0.0 and (not shows_surface or (polished and reactive)):
				_add_overlay(cell, color)
	if Grid.is_inside(_state, approach_destination) and not (_shows_staged_position() and approach_destination == _pending_cell):
		_add_approach_stop_marker(approach_destination, approach_fallback)
	if Grid.is_inside(_state, special_stop):
		_add_approach_stop_marker(special_stop, false, true)
	_refresh_action_markers(approach_path, valid_targets)
	if surface_grid != null: surface_grid.commit_cells()


func _refresh_action_markers(path: Array[Vector2i], valid_targets: Array[String]) -> void:
	var prior := _overlay_root.get_node_or_null("CombatActionMarkers")
	if prior != null:
		_overlay_root.remove_child(prior)
		prior.queue_free()
	if _presentation_busy:
		return
	var markers := Node3D.new()
	markers.name = "CombatActionMarkers"
	_overlay_root.add_child(markers)
	var active := Combat.unit_definition(_state, Combat.current_unit_id(_state))
	if existing_world_surface and active.get("team") == "hero" and active.has("cell"):
		var footing := MeshInstance3D.new()
		var thread := TorusMesh.new()
		thread.inner_radius = CELL_SIZE * 0.28
		thread.outer_radius = CELL_SIZE * 0.31
		thread.rings = 20
		thread.ring_segments = 5
		thread.material = _material(Color("84cfc2"), true)
		footing.mesh = thread
		footing.position = _world_position(active.cell, 0.055)
		footing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		markers.add_child(footing)
	if _shows_staged_position():
		_add_staged_position_marker(markers)
	var route_color := Color("67eedb")
	if _storybook_art > 0 and path.size() > 1:
		var points := PackedVector3Array()
		for cell in path:
			points.append(_world_position(cell, 0.12))
		_storybook_route(markers, _rounded_route(points), route_color)
	elif _storybook_art == 0:
		for index in range(1, path.size()):
			_add_preview_segment(markers, _world_position(path[index - 1], 0.16),
				_world_position(path[index], 0.16), route_color, 0.028)
	var target_color := Color("ffd87a") if _preview.get("ok", true) else Color("ff6f80")
	var special_stop: Vector2i = _preview.get("specialDestination", Combat.INVALID_CELL)
	if Grid.is_inside(_state, special_stop):
		target_color = Color("b798ff")
	var reaction_targets: Array = _preview.get("elementalIntent", {}).get("targets", [])
	for raw_id in _unit_roots:
		var unit_id := str(raw_id)
		var selected := unit_id == _selected_target
		if not _selected_target.is_empty() and not selected and unit_id not in reaction_targets:
			continue
		if not selected and unit_id not in valid_targets and unit_id not in reaction_targets:
			continue
		var root := _unit_roots[unit_id] as Node3D
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = CELL_SIZE * (0.25 if selected else 0.29)
		torus.outer_radius = CELL_SIZE * 0.32
		torus.rings = 16
		torus.ring_segments = 5
		var marker_color := Color("7fe5e7") if unit_id in reaction_targets else Color("c29b55")
		torus.material = _material(target_color if selected else marker_color, true)
		ring.mesh = torus
		markers.add_child(ring)
		ring.global_position = root.to_global(Vector3.DOWN * 0.27)
	var application: Vector2i = special_stop if Grid.is_inside(_state, special_stop) else _preview.get("effectCell", Combat.INVALID_CELL)
	var attack_from: Vector2i = _preview.get("approachAttackPosition", Combat.INVALID_CELL)
	if _move_mode or not _preview.get("ok", false) or not Grid.is_inside(_state, attack_from) or not Grid.is_inside(_state, application) or attack_from == application:
		return
	var origin := _world_position(attack_from, 0.30)
	var end := _world_position(application, 0.30)
	if _storybook_art > 0:
		if Grid.is_inside(_state, special_stop):
			var travel := PackedVector3Array()
			for index in range(13):
				var t := float(index) / 12.0
				travel.append(origin.lerp(end, t) + Vector3.UP * sin(PI * t) * 0.70)
			_storybook_route(markers, travel, Color("c4a4ff"), true)
			_storybook_glyph(markers, _world_position(attack_from, 0.14), Color("c4a4ff"), 0.20)
		else:
			var aim := PackedVector3Array([origin, end.lerp(origin, 0.12)])
			_storybook_route(markers, aim, target_color)
		return
	var direction := (end - origin).normalized()
	var side := direction.cross(Vector3.UP).normalized() * 0.15
	var tip := end - direction * 0.20
	_add_preview_segment(markers, origin, tip, target_color, 0.035)
	_add_preview_segment(markers, tip - direction * 0.25 + side, tip, target_color, 0.035)
	_add_preview_segment(markers, tip - direction * 0.25 - side, tip, target_color, 0.035)


func _shows_staged_position() -> bool:
	return _pending_focus_valid and bool(_preview.get("markStagedMove", false))


func _add_staged_position_marker(parent: Node3D) -> void:
	var marker := Node3D.new()
	marker.name = "CombatStagedPosition"
	parent.add_child(marker)
	var gold := Color("f5cb88")
	_storybook_glyph(marker, _world_position(_pending_cell, 0.16), gold, CELL_SIZE * 0.23)
	_add_threat_label(marker, _pending_cell, "ПЛАН · " + Grid.cell_label(_pending_cell), gold)


func _rounded_route(points: PackedVector3Array) -> PackedVector3Array:
	var rounded := PackedVector3Array([points[0]])
	for index in range(1, points.size() - 1):
		var center := points[index]
		var incoming := center.lerp(points[index - 1], 0.19)
		var outgoing := center.lerp(points[index + 1], 0.19)
		# The curve stays inside the corner cell. The path still uses the
		# original cell centers and physical heights on either side.
		for step in range(5):
			var t := float(step) / 4.0
			rounded.append(incoming.lerp(center, t).lerp(center.lerp(outgoing, t), t))
	rounded.append(points[-1])
	return rounded


func _storybook_route(parent: Node3D, points: PackedVector3Array, color: Color, dashed := false) -> void:
	if points.size() < 2:
		return
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _route_material())
	for index in range(1, points.size()):
		var from := points[index - 1]
		var to := points[index]
		if from.distance_squared_to(to) < 0.0001:
			continue
		if not dashed or index % 2 == 1 or index == points.size() - 1:
			var finish := from.lerp(to, 0.78) if dashed and index != points.size() - 1 else to
			_route_quad(mesh, from, finish, color, 0.069)
	var end := points[-1]
	var direction := (end - points[-2]).normalized()
	var side := direction.cross(Vector3.UP).normalized() * 0.13
	var tail := end - direction * 0.24
	_route_quad(mesh, tail + side, end, color, 0.044)
	_route_quad(mesh, tail - side, end, color, 0.044)
	mesh.surface_end()
	var instance := MeshInstance3D.new()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.mesh = mesh
	parent.add_child(instance)


func _route_quad(mesh: ImmediateMesh, from: Vector3, to: Vector3, color: Color, width: float) -> void:
	var softly_lit := _storybook_art == REFINED_STORYBOOK_ART
	if _storybook_art >= POLISHED_STORYBOOK_ART:
		width *= 1.62 if softly_lit else 1.22
	var side := (to - from).cross(Vector3.UP).normalized()
	var center := 0.18 if softly_lit else 0.29
	var widths := [-width, -width * center, width * center, width]
	var color_strength := 0.88 if _storybook_art != 2 else 0.70
	var light := color.lerp(Color.WHITE, 0.67 if softly_lit else 0.56)
	var colors := [Color(color, 0.0), Color(light, color_strength), Color(light, color_strength), Color(color, 0.0)]
	for index in 3:
		for vertex in [0, 1, 2, 0, 2, 3]:
			var edge := index + (1 if vertex in [1, 2] else 0)
			mesh.surface_set_color(colors[edge])
			mesh.surface_add_vertex((to if vertex >= 2 else from) + side * float(widths[edge]))


func _route_material() -> Material:
	if _storybook_art >= POLISHED_STORYBOOK_ART:
		if _polished_route_material == null:
			_polished_route_material = ShaderMaterial.new()
			_polished_route_material.shader = preload("res://shaders/ember_combat_compass_route.gdshader")
		_polished_route_material.set_shader_parameter("soft_light", _storybook_art == REFINED_STORYBOOK_ART)
		return _polished_route_material
	if _storybook_route_material == null:
		_storybook_route_material = _material(Color.WHITE, false, true)
		_storybook_route_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_storybook_route_material.vertex_color_use_as_albedo = true
		_storybook_route_material.vertex_color_is_srgb = true
	return _storybook_route_material


func _storybook_glyph(parent: Node3D, center: Vector3, color: Color, radius: float) -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _route_material())
	for quarter in 4:
		var angle := PI * 0.5 * float(quarter)
		var first := center + Vector3(cos(angle), 0, sin(angle)) * radius
		var second := center + Vector3(cos(angle + PI * 0.5), 0, sin(angle + PI * 0.5)) * radius
		_route_quad(mesh, first, second, color, 0.027)
	mesh.surface_end()
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


func _add_preview_segment(parent: Node3D, from: Vector3, to: Vector3, color: Color, radius: float) -> void:
	var offset := to - from
	if offset.length_squared() < 0.001:
		return
	var segment := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = offset.length()
	mesh.radial_segments = 6
	mesh.rings = 0
	mesh.material = _material(color, true)
	segment.mesh = mesh
	segment.position = (from + to) * 0.5
	segment.quaternion = Quaternion(Vector3.UP, offset.normalized())
	parent.add_child(segment)


func _refresh_pair_context() -> void:
	if not is_instance_valid(_pair_context_root):
		return
	_clear_children(_pair_context_root)
	_reset_pair_outlines()
	if (
		_deployment_active
		or _pair_context_action.is_empty()
		or _state.is_empty()
		or not _state.has("grid")
	):
		return
	var pair_state := _pair_selection_state()
	var context := Combat.duo_partner_context(pair_state, _pair_context_action)
	if context.is_empty():
		return
	var partner_id := str(context.get("partnerId", ""))
	var partner := Combat.unit_definition(pair_state, partner_id)
	if not partner.has("cell"):
		return
	var partner_cell: Vector2i = partner.get("cell", Vector2i.ZERO)
	var alive := int(partner.get("hp", 0)) > 0
	var in_range := bool(context.get("inRange", false))
	var has_mp := int(partner.get("mp", 0)) >= int(
		Combat.command_definition(pair_state, _pair_context_action).get("partnerMpCost", 0)
	)
	var marker_color := (
		Color("79d8a3") if alive and in_range and has_mp
		else (Color("ffc85a") if alive and in_range else Color("f07883"))
	)
	var partner_root := _unit_roots.get(partner_id) as Node3D
	if is_instance_valid(partner_root):
		var partner_outline := partner_root.get_node_or_null(
			"CombatUnitOutline_%s" % partner_id
		) as MeshInstance3D
		if partner_outline != null:
			partner_outline.material_override = _outline_material(marker_color)
	var ring := MeshInstance3D.new()
	ring.name = "CombatPairPartnerRing_%s" % partner_id
	var torus := TorusMesh.new()
	torus.inner_radius = CELL_SIZE * 0.31
	torus.outer_radius = CELL_SIZE * 0.39
	torus.rings = 24
	torus.ring_segments = 10
	torus.material = _material(marker_color, true, true)
	ring.mesh = torus
	ring.position = _world_position(partner_cell, TILE_HEIGHT * 0.78)
	_pair_context_root.add_child(ring)
	var pointer := MeshInstance3D.new()
	pointer.name = "CombatPairPartnerPointer_%s" % partner_id
	var pointer_mesh := CylinderMesh.new()
	pointer_mesh.top_radius = 0.0
	pointer_mesh.bottom_radius = 0.16
	pointer_mesh.height = 0.34
	pointer_mesh.radial_segments = 6
	pointer_mesh.material = _material(marker_color, true, true)
	pointer.mesh = pointer_mesh
	pointer.position = _world_position(partner_cell, 1.62)
	pointer.rotation_degrees.z = 180.0
	_pair_context_root.add_child(pointer)
	var badge := Label3D.new()
	badge.name = "CombatPairPartnerBadge_%s" % partner_id
	badge.text = _pair_badge_text(context, partner, alive, has_mp)
	badge.position = _world_position(partner_cell, 1.96)
	badge.font_size = 34
	badge.outline_size = 9
	badge.pixel_size = 0.0039
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.no_depth_test = true
	badge.modulate = marker_color
	_pair_context_root.add_child(badge)


func _reset_pair_outlines() -> void:
	for raw_id in _unit_roots:
		var unit_id := str(raw_id)
		var root := _unit_roots[raw_id] as Node3D
		if not is_instance_valid(root):
			continue
		var outline := root.get_node_or_null(
			"CombatUnitOutline_%s" % unit_id
		) as MeshInstance3D
		if outline == null:
			continue
		var unit := Combat.unit_definition(_state, unit_id)
		var team_color: Color = unit.get(
			"battleColor",
			Color("65cfe1") if str(unit.get("team", "")) == "hero" else Color("f07883"),
		)
		outline.material_override = _outline_material(team_color)


func _pair_badge_text(
	context: Dictionary,
	partner: Dictionary,
	alive: bool,
	has_mp: bool,
) -> String:
	var partner_name := str(context.get("partnerName", context.get("partnerId", "Партнёр")))
	var distance_copy := "%d/%d" % [
		int(context.get("distance", -1)), int(context.get("range", 0)),
	]
	if not alive:
		return "✕ СВЯЗКА · %s\nВЫВЕДЕН ИЗ БОЯ · %s" % [partner_name, distance_copy]
	if not bool(context.get("inRange", false)):
		return "✕ СВЯЗКА · %s\nВНЕ РАДИУСА · %s" % [partner_name, distance_copy]
	if not has_mp:
		return "! СВЯЗКА · %s\nВ РАДИУСЕ · %s · НЕТ MP" % [partner_name, distance_copy]
	return "✓ СВЯЗКА · %s\nВ РАДИУСЕ · %s" % [partner_name, distance_copy]


func _pair_selection_state() -> Dictionary:
	if _state.is_empty() or not _state.has("grid"):
		return _state
	var staged := Grid.stage_move(_state, _pending_cell)
	return _state if staged.is_empty() else staged


func _add_overlay(cell: Vector2i, color: Color) -> void:
	if existing_world_surface:
		var surface_grid := _overlay_root.get_node_or_null("WorldCellEdges")
		if surface_grid != null:
			surface_grid.set_cell(cell, color)
			return
	var instance := _overlay_cells.get(cell) as MeshInstance3D
	if not is_instance_valid(instance):
		instance = MeshInstance3D.new()
		instance.name = "CombatOverlay_%s" % Grid.cell_key(cell).replace(":", "_")
		var plane := PlaneMesh.new()
		plane.size = Vector2(CELL_SIZE * 0.86, CELL_SIZE * 0.86)
		instance.mesh = plane
		instance.position = _world_position(cell, TILE_HEIGHT * 0.58)
		_overlay_root.add_child(instance)
		_overlay_cells[cell] = instance
	if not _overlay_materials.has(color):
		_overlay_materials[color] = _material(color, true, true)
	instance.material_override = _overlay_materials[color]
	instance.visible = true


func _add_threat_label(parent: Node3D, cell: Vector2i, text: String, color: Color) -> void:
	var hint := Label3D.new()
	hint.text = text
	hint.font_size = 32
	hint.outline_size = 8
	hint.pixel_size = 0.0043
	hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hint.modulate = color
	hint.position = _world_position(cell, 0.93)
	parent.add_child(hint)


func _add_approach_stop_marker(cell: Vector2i, fallback_defend: bool, special := false) -> void:
	var color := Color("b798ff") if special else Color("b5a5ff") if fallback_defend else Color("8af5df") if _storybook_art > 0 else Color("79d8a3")
	var ring := _overlay_root.get_node_or_null("CombatApproachStopRing") as MeshInstance3D
	if ring == null:
		ring = MeshInstance3D.new()
		ring.name = "CombatApproachStopRing"
		_overlay_root.add_child(ring)
	ring.visible = true
	var torus := TorusMesh.new()
	torus.inner_radius = CELL_SIZE * (0.23 if fallback_defend else 0.30)
	torus.outer_radius = CELL_SIZE * (0.34 if _storybook_art > 0 else 0.41)
	torus.rings = 24
	torus.ring_segments = 10 if fallback_defend else 5
	torus.material = _material(color, true, true)
	ring.mesh = torus
	ring.position = _world_position(cell, TILE_HEIGHT * 0.88)
	if _storybook_art > 0:
		var markers := _overlay_root.get_node_or_null("CombatStopGlyph") as Node3D
		if markers != null:
			_overlay_root.remove_child(markers)
			markers.queue_free()
		markers = Node3D.new()
		markers.name = "CombatStopGlyph"
		_overlay_root.add_child(markers)
		markers.position = ring.position
		_storybook_glyph(markers, Vector3.UP * 0.025, color, CELL_SIZE * 0.22)
		markers.scale = Vector3.ONE * 0.87
		markers.create_tween().tween_property(markers, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_SINE)
	var label := _overlay_root.get_node_or_null("CombatApproachStopLabel") as Label3D
	if label == null:
		label = Label3D.new()
		label.name = "CombatApproachStopLabel"
		_overlay_root.add_child(label)
	label.visible = true
	var stop_text := "СТОП %s" % Grid.cell_label(cell)
	label.text = stop_text if _move_mode else ("%s · %s" % [
		"ЗАЩИТА" if fallback_defend else "ПОДХОД", stop_text,
	])
	if special:
		label.text = "ПРИЗЕМЛЕНИЕ %s" % Grid.cell_label(cell)
	label.position = _world_position(cell, 1.28)
	label.font_size = 30
	label.outline_size = 3 if _storybook_art > 0 else 8
	label.pixel_size = 0.0038
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = color


func _add_cell_label(cell: Vector2i) -> void:
	var label := Label3D.new()
	label.name = "CombatCellLabel_%s" % Grid.cell_key(cell).replace(":", "_")
	label.text = "%s  h%d" % [Grid.cell_label(cell), Grid.elevation(_state, cell)]
	label.position = _world_position(cell, TILE_HEIGHT * 0.65)
	label.position.x -= CELL_SIZE * 0.33
	label.position.z += CELL_SIZE * 0.33
	label.rotation_degrees.x = -90.0
	label.font_size = 26
	label.outline_size = 5
	label.pixel_size = 0.0034
	label.modulate = Color("dce8f7")
	_dynamic_root.add_child(label)


func _projected_cell_definition(cell: Vector2i) -> Dictionary:
	var definition := Grid.cell_definition(_state, cell)
	var patch: Dictionary = (_preview.get("cellChanges", {}) as Dictionary).get(Grid.cell_key(cell), {})
	for raw_field in patch:
		var field := str(raw_field)
		if field != "cell":
			definition[field] = patch[raw_field]
	return definition


func _valid_targets_from_staged_state() -> Array[String]:
	if _selected_action.is_empty():
		return []
	if _preview.has("validTargetIds"):
		var preview_targets: Array[String] = []
		for raw_id in _preview.get("validTargetIds", []):
			preview_targets.append(str(raw_id))
		return preview_targets
	return Grid.approach_target_ids(_state, _selected_action, _pending_cell)


func _valid_target_cells_from_staged_state() -> Array[Vector2i]:
	if _selected_action.is_empty():
		return []
	if _preview.has("validTargetCells"):
		var preview_cells: Array[Vector2i] = []
		for raw_cell in _preview.get("validTargetCells", []):
			if raw_cell is Vector2i:
				preview_cells.append(raw_cell)
		return preview_cells
	return Grid.approach_target_cells(_state, _selected_action, _pending_cell)


func _map_cell(cell: Vector2i) -> Vector3i:
	return Vector3i(cell.x, Terrain.elevation(_state, cell), cell.y)


func _world_position(cell: Vector2i, y_offset: float = 0.0) -> Vector3:
	if _grid_map != null:
		var geometry: Dictionary = _state.get("fieldGeometry", {})
		var floors: Dictionary = geometry.get("offsets", {})
		if existing_world_surface and floors.has(cell):
			var base := _grid_map.map_to_local(Vector3i(cell.x, 0, cell.y))
			return base + Vector3.UP * (float(floors[cell]) * CELL_SIZE / float(geometry.get("cellSize", 16.0)) + y_offset)
		return _grid_map.map_to_local(_map_cell(cell)) + Vector3.UP * y_offset
	return Vector3(
		float(cell.x) * CELL_SIZE,
		float(Terrain.elevation(_state, cell)) * ELEVATION_HEIGHT + y_offset,
		float(cell.y) * CELL_SIZE,
	)


func _is_changed_cell(cell: Vector2i) -> bool:
	return (_preview.get("cellChanges", {}) as Dictionary).has(Grid.cell_key(cell))


func _material(color: Color, emission: bool, transparent: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.82
	if emission:
		material.emission_enabled = true
		material.emission = Color(color.r, color.g, color.b, 1.0)
		material.emission_energy_multiplier = 0.55
	if transparent or color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


func _outline_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	material.cull_mode = BaseMaterial3D.CULL_FRONT
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color.lightened(0.42), 0.58)
	material.render_priority = 12
	return material


func _pick_cell(screen_position: Vector2) -> Vector2i:
	return _pick_cell_from_camera(_camera, screen_position)


func _pick_cell_from_camera(viewport_camera: Camera3D, screen_position: Vector2) -> Vector2i:
	if viewport_camera == null or _grid_map == null:
		return Vector2i(-1, -1)
	var ray_origin := viewport_camera.project_ray_origin(screen_position)
	var ray_direction := viewport_camera.project_ray_normal(screen_position)
	var ray_length := 100.0 * maxf(1.0, global_basis.get_scale().length())
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + ray_direction * ray_length, 1)
	var world := _grid_map.get_world_3d()
	if world != null:
		var hit := world.direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			var local := _grid_map.to_local(
				hit.get("position", Vector3.ZERO) - hit.get("normal", Vector3.UP) * 0.02
			)
			var map_cell := _grid_map.local_to_map(local)
			var picked := Vector2i(map_cell.x, map_cell.z)
			if Grid.is_inside(_state, picked):
				return picked
	return _pick_cell_from_surfaces(ray_origin, ray_direction)


func _pick_cell_from_surfaces(ray_origin: Vector3, ray_direction: Vector3) -> Vector2i:
	if _state.is_empty() or not _state.has("grid"):
		return Vector2i(-1, -1)
	var normal := _grid_map.global_transform.basis.y.normalized()
	var denominator := ray_direction.dot(normal)
	if absf(denominator) < 0.00001:
		return Vector2i(-1, -1)
	var grid: Dictionary = _state.get("grid", {})
	var best_cell := Vector2i(-1, -1)
	var best_distance := INF
	for y in int(grid.get("height", Grid.HEIGHT)):
		for x in int(grid.get("width", Grid.WIDTH)):
			var cell := Vector2i(x, y)
			var center_local := _world_position(cell)
			center_local.y += _cell_surface_offset(cell)
			var center_world := _grid_map.to_global(center_local)
			var distance := (center_world - ray_origin).dot(normal) / denominator
			if distance < 0.0 or distance >= best_distance:
				continue
			var intersection_local := _grid_map.to_local(ray_origin + ray_direction * distance)
			if (
				absf(intersection_local.x - center_local.x) <= _grid_map.cell_size.x * 0.49
				and absf(intersection_local.z - center_local.z) <= _grid_map.cell_size.z * 0.49
			):
				best_cell = cell
				best_distance = distance
	return best_cell


func _cell_surface_offset(cell: Vector2i) -> float:
	return (
		BLOCKED_HEIGHT - TILE_HEIGHT * 0.5
		if bool(_projected_cell_definition(cell).get("blocked", false))
		else TILE_HEIGHT * 0.5
	)


func _display_occupant(cell: Vector2i) -> String:
	var actual := Grid.occupant_id(_state, cell)
	var active_id := Combat.current_unit_id(_state)
	var active := Combat.unit_definition(_state, active_id)
	var origin: Vector2i = active.get("cell", Vector2i(-1, -1))
	if (
		not _prebattle_active
		and _pending_cell != Vector2i(-1, -1)
		and _pending_cell != origin
		and _pending_focus_valid
	):
		if cell == origin:
			return ""
		if cell == _pending_cell:
			return active_id
	return actual


func _clear_children(root: Node, preserved: Node = null) -> void:
	if root == null:
		return
	for child in root.get_children():
		if child == preserved:
			continue
		root.remove_child(child)
		child.queue_free()


func set_field_hud_margin(margin: Vector2) -> void:
	if field_hud_margin == margin:
		return
	field_hud_margin = margin
	_camera_overview_requested = true
	if not _state.is_empty():
		_update_camera_context()


func _fit_field_hud_view(rig: OrbitCamera, center: Vector3, field_size: Vector2i, include_actor_height := false) -> Vector2:
	var viewport := get_viewport().get_visible_rect().size
	var aspect := viewport.x / maxf(1.0, viewport.y)
	# The closer composition lets corners use more of the outer gutter while
	# retaining the center lane and reserving headroom above the footprint.
	var margin := field_hud_margin * (0.66 if include_actor_height else 1.0)
	var safe := (Vector2.ONE - 2.0 * margin / viewport.max(Vector2.ONE)).max(Vector2(0.25, 0.42))
	var tan_half_fov := tan(deg_to_rad(rig.fov) * 0.5)
	var camera := rig.get_node("CombatCamera3D") as Camera3D
	var inverse_basis := camera.global_basis.orthonormalized().inverse()
	var half := Vector2(field_size) * (CELL_SIZE * 0.5)
	var local_center := to_local(center)
	var fit := Vector2.ZERO
	for x: float in [-half.x, half.x]:
		for z: float in [-half.y, half.y]:
			var heights: Array[float] = [0.0]
			if include_actor_height:
				var corner := Vector2i(0 if x < 0 else field_size.x - 1, 0 if z < 0 else field_size.y - 1)
				var ground_y := _world_position(corner, 0.0).y - local_center.y
				heights = [ground_y, ground_y + CELL_SIZE * 0.72]
			for y in heights:
				var edge := to_global(local_center + Vector3(x, y, z))
				var view := inverse_basis * (edge - center)
				var half_height := maxf(absf(view.y) / safe.y, absf(view.x) / (safe.x * aspect))
				fit.x = maxf(fit.x, 2.0 * half_height)
				fit.y = maxf(fit.y, half_height / tan_half_fov + view.z)
	return fit * 1.07


func _update_camera_context() -> void:
	var grid: Dictionary = _state.get("grid", {})
	var field_size := Vector2i(int(grid.get("width", 0)), int(grid.get("height", 0)))
	var camera_rig := get_node_or_null("CameraRig")
	var field_changed := field_size != _last_field_size
	if (
		camera_rig != null
		and camera_rig.has_method("set_home_view")
		and (field_changed or _camera_overview_requested)
	):
		_last_field_size = field_size
		if camera_rig is OrbitCamera and camera_rig.tactical and field_size.x > 0 and field_size.y > 0:
			_fit_tactical_bounds(camera_rig, field_size)
			_fit_tactical_home(camera_rig, field_size, field_changed)
		elif existing_world_surface or field_size.x > Grid.WIDTH or field_size.y > Grid.HEIGHT:
			var first := _world_position(Vector2i.ZERO, 0.0)
			var last := _world_position(
				Vector2i(maxi(0, field_size.x - 1), maxi(0, field_size.y - 1)), 0.0
			)
			var center := to_global((first + last) * 0.5)
			var world_scale := global_basis.get_scale().x
			var fit_size := maxf(float(field_size.y) * CELL_SIZE * 1.18, float(field_size.x) * CELL_SIZE * 0.82) * world_scale
			var safe_distance := Vector2(
				float(field_size.x) * CELL_SIZE, float(field_size.y) * CELL_SIZE
			).length() + CELL_SIZE * 4.0
			safe_distance *= world_scale
			if field_hud_margin != Vector2.ZERO and camera_rig is OrbitCamera:
				var fit := _fit_field_hud_view(camera_rig, center, field_size)
				fit_size = maxf(fit_size, fit.x)
				safe_distance = maxf(safe_distance, fit.y)
				camera_rig.max_orthographic_size = maxf(camera_rig.max_orthographic_size, fit_size)
				camera_rig.max_distance = maxf(camera_rig.max_distance, safe_distance)
				if _field_closeup:
					var close_fit := _fit_field_hud_view(camera_rig, center, field_size, true)
					fit_size = clampf(close_fit.x, fit_size * 0.86, fit_size)
					safe_distance = clampf(close_fit.y, safe_distance * 0.86, safe_distance)
			camera_rig.call("set_home_view", center, fit_size, safe_distance)
		elif camera_rig.has_method("restore_authored_home"):
			camera_rig.call("restore_authored_home")
		_camera_overview_requested = false
	var active_id := Combat.current_unit_id(_state)
	var active_focus_cell := _active_focus_cell()
	if field_changed or _last_active_id.is_empty():
		_last_active_id = active_id
		_last_active_focus_cell = active_focus_cell
		return
	var active_changed := not active_id.is_empty() and active_id != _last_active_id
	var focus_cell_changed := (
		active_focus_cell != Vector2i(-1, -1)
		and active_focus_cell != _last_active_focus_cell
	)
	_last_active_id = active_id
	_last_active_focus_cell = active_focus_cell
	if authoring_replay:
		return
	if _camera_rig != null and _camera_rig.tactical:
		if active_changed and _camera_rig.follow_new_turn:
			frame_tactical_plan({}, active_focus_cell)
	elif field_hud_margin == Vector2.ZERO and (active_changed or focus_cell_changed):
		_focus_active_unit(true)


func _fit_tactical_bounds(rig: OrbitCamera, field_size: Vector2i) -> void:
	var bounds := AABB(to_global(_world_position(Vector2i.ZERO)), Vector3.ZERO)
	for y in field_size.y:
		for x in field_size.x:
			bounds = bounds.expand(to_global(_world_position(Vector2i(x, y))))
	var unit := CELL_SIZE * global_basis.x.length()
	bounds = bounds.grow(unit * 1.15)
	bounds.position.y += unit * 1.20
	bounds.size.y = maxf(unit * 2.65, bounds.size.y + unit * 1.25)
	rig.set_focus_bounds(bounds)


func _camera_safe_area() -> Vector2:
	var viewport := get_viewport().get_visible_rect().size.max(Vector2.ONE)
	return (Vector2.ONE - (field_hud_margin * 2.0 + Vector2(30.0, 42.0)) / viewport).clamp(Vector2(0.35, 0.44), Vector2(0.91, 0.86))


func _fit_tactical_home(rig: OrbitCamera, field_size: Vector2i, apply_now: bool) -> void:
	var first := _world_position(Vector2i.ZERO)
	var last := _world_position(field_size - Vector2i.ONE)
	var middle := (first + last) * 0.5
	var actors := Vector3.ZERO
	var living := 0
	for unit: Dictionary in _state.units.values():
		if int(unit.get("hp", 0)) > 0 and unit.has("cell"):
			actors += _world_position(unit.cell, CELL_SIZE * 0.55)
			living += 1
	var center := to_global(middle.lerp(actors / living, 0.16) if living > 0 else middle)
	var pitch := 54.0 + clampf((float(maxi(field_size.x, field_size.y)) - 8.0) * 0.53, 0.0, 8.0)
	var yaw := 31.4 if field_size.x >= field_size.y else 44.0
	var ray := Vector3(sin(deg_to_rad(yaw)), tan(deg_to_rad(pitch)), cos(deg_to_rad(yaw)))
	var world_to_view := Basis.looking_at(-ray).inverse()
	var safe := _camera_safe_area()
	var viewport := get_viewport().get_visible_rect().size
	var aspect := viewport.x / maxf(1.0, viewport.y)
	var world_unit := CELL_SIZE * global_basis.x.length()
	var half_size := 0.0
	for x in [0, field_size.x - 1]:
		for y in [0, field_size.y - 1]:
			for height in [0.0, CELL_SIZE * 0.85]:
				var edge := _world_position(Vector2i(x, y), height)
				edge += Vector3(-0.5 if x == 0 else 0.5, 0.0, -0.5 if y == 0 else 0.5) * CELL_SIZE
				var local := world_to_view * (to_global(edge) - center)
				half_size = maxf(half_size, maxf(absf(local.x) / (safe.x * aspect), absf(local.y) / safe.y))
	var size := 2.0 * half_size * (1.0 if _field_closeup else 1.055)
	var away := maxf(size, maxf(field_size.x, field_size.y) * world_unit + world_unit * 2.5)
	rig.set_tactical_home(center, size, away, yaw, pitch, apply_now)


func frame_tactical_plan(plan: Dictionary, pointed: Vector2i) -> void:
	if _camera_rig == null or not _camera_rig.smart_view_active() or _presentation_busy or _deployment_active:
		return
	var points := PackedVector3Array()
	var active := Combat.unit_definition(_state, Combat.current_unit_id(_state))
	_append_camera_cells(points, [active.get("cell", Combat.INVALID_CELL), pointed])
	_append_camera_cells(points, plan.get("movementPath", []))
	_append_camera_cells(points, plan.get("footprint", []))
	_camera_rig.frame_tactical(points, _camera_safe_area())


func _append_camera_cells(points: PackedVector3Array, cells: Array) -> void:
	for cell: Vector2i in cells:
		if Grid.is_inside(_state, cell):
			points.append(to_global(_world_position(cell, CELL_SIZE * 0.7)))


func _focus_active_unit(smooth: bool = true) -> bool:
	var camera_rig := get_node_or_null("CameraRig")
	if camera_rig == null or not camera_rig.has_method("focus_on"):
		return false
	var focus_cell := _active_focus_cell()
	if focus_cell == Vector2i(-1, -1):
		return false
	var point := to_global(_world_position(focus_cell, 0.0))
	if camera_rig is OrbitCamera and camera_rig.tactical:
		camera_rig.focus_tactical(point, false, smooth)
	else:
		camera_rig.call("focus_on", point, smooth)
	return true


func _active_focus_cell() -> Vector2i:
	var active_id := Combat.current_unit_id(_state)
	var active := Combat.unit_definition(_state, active_id)
	if not active.has("cell"):
		return Vector2i(-1, -1)
	var active_cell: Vector2i = active.get("cell", Vector2i.ZERO)
	if _pending_focus_valid:
		return _pending_cell
	return active_cell


func _is_pending_focus_valid() -> bool:
	var active_id := Combat.current_unit_id(_state)
	var active := Combat.unit_definition(_state, active_id)
	if active_id.is_empty() or not active.has("cell"):
		return false
	var active_cell: Vector2i = active.get("cell", Vector2i.ZERO)
	return (
		_pending_cell != Vector2i(-1, -1)
		and _pending_cell != active_cell
		and _pending_cell in Grid.reachable_cells(_state, active_id)
	)


func _set_camera_control(method: String, enabled: bool) -> void:
	var camera_rig := get_node_or_null("CameraRig")
	if camera_rig != null and camera_rig.has_method(method):
		camera_rig.call(method, enabled)


func _update_occlusion(force: bool = false) -> void:
	if _camera_rig != null and _camera_rig.tactical:
		return
	if _camera == null or _grid_map == null or _state.is_empty():
		return
	var active_cell := _active_focus_cell()
	if active_cell == Vector2i(-1, -1):
		return
	var signature := "%s|%s" % [_camera.global_transform, active_cell]
	if not force and signature == _last_occlusion_signature:
		return
	_last_occlusion_signature = signature
	var target := _world_position(active_cell, 0.48)
	var grid: Dictionary = _state.get("grid", {})
	for y in int(grid.get("height", Grid.HEIGHT)):
		for x in int(grid.get("width", Grid.WIDTH)):
			var cell := Vector2i(x, y)
			if not Grid.is_blocked(_state, cell):
				continue
			var center := _world_position(cell, BLOCKED_HEIGHT * 0.5)
			var fade := _distance_to_segment(center, to_local(_camera.global_position), target) < CELL_SIZE * 0.58
			_grid_map.set_cell_item(_map_cell(cell), ITEM_BLOCKED_FADED if fade else ITEM_BLOCKED)


func _distance_to_segment(point: Vector3, start: Vector3, finish: Vector3) -> float:
	var segment := finish - start
	var length_squared := segment.length_squared()
	if length_squared <= 0.000001:
		return point.distance_to(start)
	var ratio := clampf((point - start).dot(segment) / length_squared, 0.0, 1.0)
	return point.distance_to(start + segment * ratio)
