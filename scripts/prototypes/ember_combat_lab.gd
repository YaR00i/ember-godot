extends Control
## Playable D1 laboratory for E1 "Wet Conductor".
## This script is the CanvasLayer HUD/controller. In combat_lab.tscn it projects
## into a scene-owned Node3D world; without an external path it keeps the old
## embedded adapter for isolated UI diagnostics.

@export var external_3d_world_path: NodePath
@export var request_fullscreen := true

const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")
const Terrain = preload("res://scripts/prototypes/ember_combat_terrain.gd")
const GridView = preload("res://scripts/prototypes/ember_combat_grid_view.gd")
const Grid3DView = preload("res://scripts/prototypes/ember_combat_grid_3d_view.gd")
const EncounterCatalog = preload("res://scripts/prototypes/ember_encounter_catalog.gd")
const CombatResult = preload("res://scripts/prototypes/ember_combat_result.gd")
const ItemCatalog = preload("res://scripts/ember_item_catalog.gd")
const ItemVisuals = preload("res://scripts/ember_item_visuals.gd")
const Compass = preload("res://scripts/prototypes/ember_combat_compass.gd")
const Storybook := preload("res://scripts/ember_storybook_ui.gd")
const HudTrial = preload("res://scripts/prototypes/ember_combat_hud_trial.gd")

const COLOR_BG := Color("111522")
const COLOR_PANEL := Color("1d2433")
const COLOR_TEXT := Color("e8edf8")
const COLOR_MUTED := Color("91a0b8")
const COLOR_HERO := Color("65cfe1")
const COLOR_ENEMY := Color("f07883")
const COLOR_ACCENT := Color("ffc85a")
const CAMERA_MENU_OVERVIEW := 0
const CAMERA_MENU_INVERT_VERTICAL := 1
const CAMERA_MENU_STEP_ROTATION := 2
const CAMERA_MENU_LOCK_HORIZONTAL := 3
const CAMERA_MENU_LOCK_VERTICAL := 4
const CAMERA_MENU_CLOSE_FIELD := 5
const CAMERA_MENU_FOLLOW := 6
const CAMERA_MENU_TARGET := 7
const CAMERA_MENU_FOLLOW_TURN := 8
const CAMERA_MENU_ACTION := 9
const CAMERA_MENU_SMART := 10

var _header_panel: PanelContainer
var _header_title_box: VBoxContainer

var _state: Dictionary
var _encounter_mode := "grid"
var _authored_encounter: EmberEncounterResource
var _library_test := false
var _party_snapshot: Dictionary = {}
var _active_hero_ids_snapshot: Array[String] = []
var _inventory_snapshot: Dictionary = {}
var _strategy_snapshot: Array[String] = []
var _field_view_mode := "3d"
var _selected_action := ""
var _selected_target := ""
var _selected_target_cell := Combat.INVALID_CELL
var _selected_secondary_cell := Combat.INVALID_CELL
var _lifted_target_id := ""
var _lift_choice := ""
var _current_preview: Dictionary = {}
var _action_plan: Dictionary = {}
var _locked_lift_plan: Dictionary = {}
var _plan_contexts: Dictionary = {}
var _hover_cell := Combat.INVALID_CELL
var _lift_menu_ready := false
var _plan_cache_key := ""
var _selection_cache: Dictionary = {}
var _selection_cache_hash := 0
var _selection_cache_cell := Combat.INVALID_CELL
var _manual_move_selected := false
var _pending_cell := Vector2i(-1, -1)
var _pending_actor_id := ""
var _move_mode := false
var _radial_targeting := false
var _radial_page := "root"
var _radial_actor_id := ""
var _selection_actor_id := ""
var _browsed_command_id := ""
var _selection_origin_page := "root"
var _selection_origin_action := ""
var _hovered_unit_id := ""
var _console_messages: Array[String] = []
var _action_target_cache: Dictionary = {}
var _action_target_cell_cache: Dictionary = {}

var _title_label: Label
var _subtitle_label: Label
var _charge_warning: Label
var _mode_picker: OptionButton
var _view_picker: OptionButton
var _camera_menu: MenuButton
var _timeline_row: VBoxContainer
var _field_row: HBoxContainer
var _turn_label: Label
var _action_list: VBoxContainer
var _target_hint: Label
var _preview_caption: Label
var _preview_label: RichTextLabel
var _predicted_label: Label
var _confirm_button: Button
var _lift_choice_row: HBoxContainer
var _lift_throw_button: Button
var _lift_hold_button: Button
var _log_label: RichTextLabel
var _last_enemy_decision := ""
var _console_input: LineEdit
var _outcome_label: Label
var _return_button: Button
var _reset_button: Button
var _scope_label: Label
var _movement_row: HBoxContainer
var _move_button: Button
var _cancel_move_button: Button
var _field_heading: Label
var _source_note: Label
var _footer: Label
var _background: ColorRect
var _field_panel: PanelContainer
var _external_3d_world: Node3D
var _command_panel: PanelContainer
var _timeline_panel: PanelContainer
var _console_panel: PanelContainer
var _radial_menu: Control
var _radial_ring: Panel
var _radial_confirm: Button
var _command_drawer: PanelContainer
var _command_drawer_title: Label
var _command_drawer_list: VBoxContainer
var _command_drawer_close: Button
var _command_drawer_side := "right"
var _hud_trial: int = HudTrial.DEFAULT
var _compass: Compass
var _compass_device := "keyboard"
var _compass_last_joy := -1
var _compass_console_open := false
var _compass_inspected := ""
var _compass_details := false
var _compass_rose: Compass.CommandRose
var _compass_command_feedback: Compass.CommandFeedback
var _hud_trial_picker: OptionButton
var _hud_trial_context: HudTrial
var _battle_pad_bindings := {}
var _ability_info_panel: PanelContainer
var _ability_info_label: RichTextLabel
var _enemy_info_panel: PanelContainer
var _enemy_info_label: RichTextLabel
var _result_overlay: ColorRect
var _result_title: Label
var _result_body: Label
var _result_continue: Button
var _result_retry: Button
var _result_load: Button
var _result_load_panel: VBoxContainer
var _result_load_feedback: Label
var _result_load_buttons: Array[Button] = []
var _result_load_back: Button
var _fade_overlay: ColorRect
var _pause_overlay: ColorRect
var _pause_resume: Button
var _pause_focus: WeakRef
var _transition_in_progress := false
var _defeat_load_open := false
var _battle_seed_serial := 0
var _deployment_active := false
var _deployment_ready := false
var _deployment_editing := false
var _deployment_allowed_cells: Array[Vector2i] = []
var _deployment_placement: Dictionary = {}
var _strategy_deployment: Dictionary = {}
var _confirmed_deployment: Dictionary = {}
var _deployment_selected_hero_id := ""
var _deployment_selecting_cell := false
var _deployment_panel: PanelContainer
var _deployment_hero_list: VBoxContainer
var _deployment_feedback: Label
var _deployment_start: Button
var _deployment_reset: Button
var _deployment_ready_panel: PanelContainer
var _deployment_ready_start: Button
var _deployment_ready_edit: Button
var _library_setup := {}


var in_place_context: Dictionary = {}
var entry_transition_active := false

func _exit_tree() -> void:
	for action in _battle_pad_bindings:
		InputMap.action_erase_event(action, _battle_pad_bindings[action])
	release_world_presentation()


func release_world_presentation() -> void:
	if is_instance_valid(_external_3d_world):
		_external_3d_world.call("cancel_action_presentation")


func _action_presenting() -> bool:
	return is_instance_valid(_external_3d_world) and _external_3d_world.call("is_presenting")


func _action_presentation_finished() -> void:
	if not entry_transition_active and not _deployment_active and not _transition_in_progress:
		var turn := int(_state.get("turn", 0))
		_advance_enemy_turns()
		if int(_state.get("turn", 0)) != turn:
			_refresh()
			return
	_refresh(false)


signal presentation_ready

func _ready() -> void:
	_library_test = not Engine.is_editor_hint() and EmberCombatTransition.library_test_requested()
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false
	if (
		request_fullscreen
		and not _library_test
		and not Engine.is_editor_hint()
		and not Engine.is_embedded_in_editor()
		and DisplayServer.get_name() != "headless"
	):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_authored_encounter = EmberCombatTransition.consume_encounter()
	if _library_test:
		var request := EmberCombatTransition.library_test_request(OS.get_cmdline_user_args())
		if not request.get("ok", false):
			printerr("Не удалось открыть тест встречи: ", request.get("error", ""))
			get_tree().quit(2)
			return
		_authored_encounter = request.encounter
		_library_setup = request.preparedSetup
		if not str(request.setupPath).is_empty(): DirAccess.remove_absolute(str(request.setupPath))
	if _authored_encounter != null:
		# The shell is still propagating child _ready; replace its arena only
		# after that traversal completes, before building HUD or battle state.
		await get_tree().process_frame
		if not _install_encounter_arena():
			get_tree().quit(2)
			return
	_party_snapshot = EmberCombatTransition.active_party_snapshot()
	_active_hero_ids_snapshot = EmberCombatTransition.active_hero_ids_snapshot()
	_inventory_snapshot = EmberCombatTransition.active_inventory_snapshot()
	if _library_test: _inventory_snapshot = _library_setup.inventory.duplicate(true)
	_strategy_snapshot = EmberCombatTransition.active_strategy_snapshot()
	if _strategy_snapshot.is_empty() and not _library_test:
		var progress := get_node_or_null("/root/EmberExploreProgress") as EmberExploreState
		if progress != null:
			_strategy_snapshot = progress.combat_strategy_snapshot()
	if not external_3d_world_path.is_empty():
		_external_3d_world = get_node_or_null(external_3d_world_path) as Node3D
		if is_instance_valid(_external_3d_world):
			_external_3d_world.connect("action_presentation_finished", _action_presentation_finished)
			if _external_3d_world.has_signal("action_phase"):
				_external_3d_world.connect("action_phase", _show_compass_fire_ticks)
		if (
			_external_3d_world != null
			and _external_3d_world.has_signal("cell_chosen")
			and not _external_3d_world.is_connected("cell_chosen", _on_grid_cell_chosen)
		):
			_external_3d_world.connect("cell_chosen", _on_grid_cell_chosen)
		if _external_3d_world != null and not _external_3d_world.is_connected("cell_hovered", _on_grid_cell_hovered):
			_external_3d_world.connect("cell_hovered", _on_grid_cell_hovered)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	if _authored_encounter != null:
		_encounter_mode = "encounter"
		_select_mode_metadata("encounter:%s" % _authored_encounter.encounter_id)
		_mode_picker.disabled = true
	else:
		_mode_picker.select(1)
	_reset_lab()
	if _library_test:
		DisplayServer.window_set_title("Ember · Тест: " + _authored_encounter.display_name)
		print("EMBER_LIBRARY_LAB_READY ", _authored_encounter.encounter_id)
		if not _library_setup.setup.is_empty(): print("EMBER_LIBRARY_LAB_SETUP ", JSON.stringify(_library_setup.setup))
	if in_place_context.get("continuousEntry",false): _fade_overlay.hide()
	presentation_ready.emit()
	if not in_place_context.get("continuousEntry",false): call_deferred("_fade_in")


func _install_encounter_arena() -> bool:
	# The Lab shell keeps HUD/lifecycle; the selected arena keeps the existing
	# world projection, authored decoration, camera and lighting.
	var previous := get_node_or_null(external_3d_world_path) as Node3D
	var instance := _authored_encounter.arena_scene.instantiate()
	var arena := instance as EmberCombatGrid3DWorld
	if arena == null:
		if instance != null: instance.free()
		printerr("Не удалось открыть бой: сцена арены несовместима с общим боевым полем.")
		return false
	if previous == null:
		arena.free()
		printerr("Не удалось открыть бой: оболочка Lab не содержит арену.")
		return false
	var parent := previous.get_parent()
	var position_in_parent := previous.get_index()
	var arena_name := previous.name
	parent.remove_child(previous)
	previous.free()
	arena.name = arena_name
	# Assign before _ready, so the arena's own preview field cannot supersede
	# the encounter's semantic cells or physical projection.
	arena.battlefield = in_place_context.get("battlefield", _authored_encounter.battlefield)
	if not in_place_context.is_empty():
		arena.existing_world_surface = true
		arena.world_surface_floor = in_place_context.get("surfaceFloor", Callable())
		arena.world_water_surface = in_place_context.get("waterSurface", Callable())
		arena.field_entry_impact = in_place_context.get("fieldEntryImpact")
		if _uses_field_dock():
			arena.field_hud_margin = _field_hud_margin()
		arena.world_surface_paint = in_place_context.get("surfacePaint", Callable())
		arena.transform = in_place_context.transform
		arena.unit_visual_scenes = in_place_context.get("unitVisuals", {})
		arena.actor_visuals = in_place_context.get("actorVisuals", {})
		arena.external_actor_ids.assign(in_place_context.get("worldActorIds",[]))
		arena.external_label_offsets = in_place_context.get("labelOffsets",{})
		var rig := arena.get_node("CameraRig") as OrbitCamera
		var world_scale := arena.transform.basis.get_scale().x
		for property in ["min_distance", "max_distance", "min_orthographic_size", "max_orthographic_size", "keyboard_pan_speed"]:
			rig.set(property, float(rig.get(property)) * world_scale)
		for path in ["WorldEnvironment", "CombatKeyLight"]:
			var node := arena.get_node_or_null(path)
			if node != null: node.free()
	parent.add_child(arena)
	parent.move_child(arena, position_in_parent)
	# Picking and rendering must use the same camera, even if the authored
	# scene contains an extra camera used while arranging its decoration.
	(arena.get_node("CameraRig/CombatCamera3D") as Camera3D).make_current()
	return true


func _process(_delta: float) -> void:
	if is_instance_valid(_external_3d_world):
		_external_3d_world.set_tactical_input_enabled(_tactical_camera_available())
	if _radial_menu != null and _radial_menu.visible and not _uses_field_dock():
		_position_radial_menu()


func state_snapshot() -> Dictionary:
	return _state.duplicate(true)


func deployment_snapshot() -> Dictionary:
	return {
		"active": _deployment_active,
		"ready": _deployment_ready,
		"editing": _deployment_editing,
		"allowedCells": _deployment_allowed_cells.duplicate(),
		"placement": _deployment_placement.duplicate(true),
		"confirmedPlacement": _confirmed_deployment.duplicate(true),
		"selectedHeroId": _deployment_selected_hero_id,
		"selectingCell": _deployment_selecting_cell,
	}


func _build_ui() -> void:
	_background = ColorRect.new()
	_background.color = Color(COLOR_BG, 0.0) if _external_3d_world != null else COLOR_BG
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)

	_field_panel = _build_field_panel() as PanelContainer
	_field_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_field_panel)

	var header_panel := PanelContainer.new()
	_header_panel = header_panel
	header_panel.name = "CombatHeaderPanel"
	header_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	header_panel.offset_left = 14
	header_panel.offset_top = 12
	header_panel.offset_right = -14
	header_panel.offset_bottom = 84
	header_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.07, 0.12, 0.88), Color(0.24, 0.31, 0.43, 0.8)))
	var header_margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		header_margin.add_theme_constant_override(side, 10)
	header_panel.add_child(header_margin)
	header_margin.add_child(_build_header())
	add_child(header_panel)

	_timeline_panel = _build_timeline() as PanelContainer
	_timeline_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_timeline_panel.offset_left = 16
	_timeline_panel.offset_top = 96
	_timeline_panel.offset_right = 236
	_timeline_panel.offset_bottom = 574
	add_child(_timeline_panel)

	_console_panel = _build_console_panel()
	_console_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_console_panel.offset_left = 16
	_console_panel.offset_top = -220
	_console_panel.offset_right = 650
	_console_panel.offset_bottom = -18
	add_child(_console_panel)

	_command_panel = _build_command_panel() as PanelContainer
	_command_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_command_panel.offset_left = -450
	_command_panel.offset_top = -356
	_command_panel.offset_right = -16
	_command_panel.offset_bottom = -18
	add_child(_command_panel)

	_build_deployment_panel()

	_build_ability_info_panel()
	_build_enemy_info_panel()
	if _hud_trial_picker != null:
		_hud_trial_context = HudTrial.new()
		add_child(_hud_trial_context)
		_hud_trial_context.hide()

	_footer = Label.new()
	_footer.modulate = COLOR_MUTED
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_footer.offset_left = 665
	_footer.offset_top = -42
	_footer.offset_right = -470
	_footer.offset_bottom = -16
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_footer)
	_compass = Compass.new()
	_compass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_compass)
	_compass.hide()
	_compass.set_art(_compass_art())
	if _external_3d_world != null and _uses_field_dock():
		_external_3d_world.set_storybook_art(_compass_art())
	_compass.unit_browsed.connect(_compass_unit_browsed)
	_compass.unit_activated.connect(_compass_unit_activated)
	_compass.unit_departed.connect(_compass_unit_departed)
	_compass.move_requested.connect(_toggle_move_mode)
	_compass.unstage_requested.connect(_cancel_pending_move)
	_compass.details_requested.connect(_toggle_compass_details)
	if _uses_field_dock():
		_bind_battle_pad()
	_build_radial_menu()
	_build_result_overlay()
	_build_pause_overlay()
	_build_fade_overlay()
	resized.connect(_fit_hud_layout.call_deferred)
	for control in [_header_panel, _console_panel, _footer]:
		control.minimum_size_changed.connect(_fit_hud_layout.call_deferred)
	_fit_hud_layout.call_deferred()


func _fit_hud_layout() -> void:
	if _header_panel == null or not is_inside_tree(): return
	var screen := get_viewport_rect().size
	var compact := screen.x < 1440.0
	_header_panel.visible = not _compass_visible() or _deployment_active
	_header_title_box.visible = not _compass_visible() or _deployment_active
	if _compass_visible() and not _camera_menu.has_theme_stylebox_override("normal"):
		_style_compass_button(_camera_menu)
	elif not _compass_visible() and _camera_menu.has_theme_stylebox_override("normal"):
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			_camera_menu.remove_theme_stylebox_override(state)
		for property in ["font_color", "font_hover_color", "font_pressed_color"]:
			_camera_menu.remove_theme_color_override(property)
	_header_panel.offset_left = maxf(12.0, screen.x - (495.0 if _hud_trial_picker != null else 342.0)) if _compass_visible() else 14.0
	_header_panel.add_theme_stylebox_override("panel", Compass.panel_style(Color.TRANSPARENT, Color.TRANSPARENT, 0)
		if _compass_visible() else _panel_style(Color(0.04, 0.07, 0.12, 0.88), Color(0.24, 0.31, 0.43, 0.8)))
	_header_title_box.custom_minimum_size.x = 180.0 if compact else 360.0
	_mode_picker.custom_minimum_size.x = 180.0 if compact else 270.0
	_view_picker.custom_minimum_size.x = 110.0 if compact else 150.0
	_outcome_label.visible = not compact and not _uses_field_dock()
	_header_panel.offset_top = 12.0
	_header_panel.offset_bottom = _header_panel.offset_top + maxf(72.0, _header_panel.get_combined_minimum_size().y)
	_title_label.tooltip_text = _title_label.text
	_subtitle_label.tooltip_text = _subtitle_label.text
	_field_heading.tooltip_text = _field_heading.text
	if _uses_field_dock():
		_fit_field_dock(screen)
		return
	var command_width := 300.0 if compact else 434.0
	_command_panel.offset_left = -command_width - 16.0
	_console_panel.offset_right = 336.0 if compact else 650.0
	var console_height := maxf(202.0, _console_panel.get_combined_minimum_size().y)
	_console_panel.offset_top = -18.0 - console_height
	_ability_info_panel.offset_left = 352.0 if compact else 665.0
	_ability_info_panel.offset_right = -command_width - 36.0
	_footer.offset_left = _ability_info_panel.offset_left
	_footer.offset_right = _ability_info_panel.offset_right
	_footer.offset_top = -maxf(42.0, _footer.get_combined_minimum_size().y + 8.0)
	_footer.offset_bottom = -6.0
	_ability_info_panel.offset_bottom = minf(-52.0, _footer.offset_top - 6.0)
	_ability_info_panel.offset_top = _ability_info_panel.offset_bottom - 166.0
	_timeline_panel.offset_right = 196.0 if compact else 236.0
	_timeline_panel.offset_top = _header_panel.offset_bottom + 12.0
	_timeline_panel.offset_bottom = minf(574.0, screen.y + _console_panel.offset_top - 14.0) if compact else maxf(574.0, _timeline_panel.offset_top + 300.0)
	_enemy_info_panel.offset_top = _header_panel.offset_bottom + 12.0


func _uses_field_dock() -> bool:
	return in_place_context.has("fieldView")


func _field_walk_active() -> bool:
	if not _uses_field_dock() or not _is_grid_mode() or _deployment_active or _radial_page != "root":
		return false
	if _radial_targeting or not _selected_action.is_empty() or not _lifted_target_id.is_empty():
		return false
	var actor_id := Combat.current_unit_id(_state)
	return Combat.outcome(_state) == "active" and Combat.unit_definition(_state, actor_id).get("team") == "hero" \
		and Combat.held_target_id(_state, actor_id).is_empty()


func _moving_on_field() -> bool:
	return _move_mode or _field_walk_active()


func _field_dock_width() -> float:
	return clampf(get_viewport_rect().size.x * 0.23, 248.0, 336.0)


func _field_hud_margin() -> Vector2:
	if _compass_visible():
		return Vector2(322, 143)
	if _hud_trial == HudTrial.Layout.SIDE:
		return Vector2(_trial_width() + 24.0, 100.0)
	if _hud_trial == HudTrial.Layout.STRIP:
		return Vector2(260.0, 218.0)
	return Vector2(_field_dock_width() + 32.0, 100.0)


func _fit_field_dock(screen: Vector2) -> void:
	var top := _header_panel.offset_bottom + 12.0
	var right_width := _field_dock_width()
	var left_width := clampf(screen.x * 0.145, 164.0, 214.0)
	var console_height := maxf(210.0, _console_panel.get_combined_minimum_size().y)
	_timeline_panel.offset_top = top
	_timeline_panel.offset_right = 16.0 + left_width
	_timeline_panel.offset_bottom = minf(top + 445.0, screen.y - console_height - 28.0)
	_console_panel.offset_right = 16.0 + left_width
	_console_panel.offset_top = -18.0 - console_height
	_command_panel.offset_left = -16.0 - right_width
	_command_panel.offset_top = top - screen.y
	_command_panel.offset_bottom = top + 148.0 - screen.y
	_ability_info_panel.offset_left = screen.x - right_width - 16.0
	_ability_info_panel.offset_right = -16.0
	_ability_info_panel.offset_top = -186.0
	_ability_info_panel.offset_bottom = -18.0
	_enemy_info_panel.position = Vector2(16.0, screen.y - console_height - 18.0)
	_enemy_info_panel.size = Vector2(left_width, console_height)
	_footer.offset_left = 16.0 + left_width + 12.0
	_footer.offset_right = -right_width - 28.0
	_footer.offset_top = -36.0
	_footer.offset_bottom = -6.0
	if _compass_visible():
		_console_panel.offset_right = 404.0
		_console_panel.offset_bottom = -113.0
		_console_panel.offset_top = -113.0 - console_height
		_compass.fit()
	else:
		_console_panel.offset_bottom = -18.0
	if _trial_visible():
		_fit_trial_context(screen)
	_position_radial_menu()
	if _external_3d_world != null:
		_external_3d_world.call("set_field_hud_margin", _field_hud_margin())


func _test_run() -> Dictionary:
	var provider: Callable = in_place_context.get("dungeonTestContext", Callable())
	return provider.call() if provider.is_valid() else {}


func _bind_battle_pad() -> void:
	# Use Godot GUI accept/cancel during this battle, then restore InputMap.
	var bindings := {"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B}
	for binding in bindings:
		var event := InputEventJoypadButton.new()
		event.device = -1
		event.button_index = bindings[binding]
		if not InputMap.action_has_event(binding, event):
			InputMap.action_add_event(binding, event)
			_battle_pad_bindings[binding] = event


func _trial_visible() -> bool:
	return _hud_trial_context != null and _hud_trial in [HudTrial.Layout.SIDE, HudTrial.Layout.STRIP] and _uses_field_dock()


func _compass_visible() -> bool:
	return _compass != null and _uses_field_dock() and _is_grid_mode() and _field_view_mode == "3d" and _hud_trial >= HudTrial.Layout.COMPASS


func _compass_art() -> Compass.Art:
	match _hud_trial:
		HudTrial.Layout.FAITHFUL: return Compass.Art.FAITHFUL
		HudTrial.Layout.AIRY: return Compass.Art.AIRY
		HudTrial.Layout.POLISHED: return Compass.Art.POLISHED
		HudTrial.Layout.REFINED: return Compass.Art.REFINED
	return Compass.Art.ORIGINAL


func _trial_width() -> float:
	var width := get_viewport_rect().size.x
	return clampf(width * 0.22, 318.0, 375.0) if _hud_trial == HudTrial.Layout.SIDE else minf(width * 0.64, 900.0)


func _fit_trial_context(screen: Vector2) -> void:
	var width := _trial_width()
	var top := _header_panel.offset_bottom + 12.0
	var left := screen.x - width - 16.0
	if _hud_trial == HudTrial.Layout.STRIP:
		left = (screen.x - width) * 0.5
		top = screen.y - 302.0
	_hud_trial_context.position = Vector2(left, top)
	_hud_trial_context.size = Vector2(width, maxf(120.0, _hud_trial_context.get_combined_minimum_size().y))


func _select_hud_trial(index: int) -> void:
	if _hud_trial_picker == null or index < 0 or index >= _hud_trial_picker.item_count:
		return
	if _action_presenting() or entry_transition_active:
		_hud_trial_picker.select(_hud_trial_picker.get_item_index(_hud_trial))
		return
	var choice: Callable = _test_run().get("selectHud", Callable())
	_hud_trial = _hud_trial_picker.get_item_id(index)
	if choice.is_valid():
		choice.call(_hud_trial)
	elif _hud_trial >= HudTrial.Layout.COMPASS:
		HudTrial.store(get_node_or_null("/root/EmberExploreProgress") as EmberExploreState, _hud_trial)
	_hud_trial_picker.select(index)
	_compass.set_art(_compass_art())
	if _external_3d_world != null:
		_external_3d_world.set_storybook_art(_compass_art() if _compass_visible() else Compass.Art.ORIGINAL)
	_refresh(false)
	if _pause_overlay.visible:
		return
	if _field_walk_active():
		_focus_walk_field()
	elif _radial_targeting:
		_hud_trial_picker.release_focus()
	elif _radial_page == "root":
		_focus_first_radial_button.call_deferred()
	else:
		_focus_first_command_button.call_deferred()


func _build_deployment_panel() -> void:
	_build_deployment_ready_panel()
	_deployment_panel = PanelContainer.new()
	_deployment_panel.name = "CombatDeploymentPanel"
	_deployment_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_deployment_panel.offset_left = -430
	_deployment_panel.offset_top = -500
	_deployment_panel.offset_right = -16
	_deployment_panel.offset_bottom = -18
	_deployment_panel.add_theme_stylebox_override(
		"panel", _panel_style(Color(0.035, 0.12, 0.16, 0.94), Color("35dcea"))
	)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 16)
	_deployment_panel.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	margin.add_child(content)
	var title := Label.new()
	title.name = "CombatDeploymentTitle"
	title.text = "РАССТАНОВКА"
	title.add_theme_font_size_override("font_size", 25)
	title.modulate = Color("8cf7ff")
	content.add_child(title)
	var hint := Label.new()
	hint.text = "Выберите героя, затем свободную бирюзовую клетку.\nКлик по занятой героем клетке меняет их местами."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.modulate = COLOR_MUTED
	content.add_child(hint)
	_deployment_hero_list = VBoxContainer.new()
	_deployment_hero_list.name = "CombatDeploymentHeroes"
	_deployment_hero_list.add_theme_constant_override("separation", 6)
	content.add_child(_deployment_hero_list)
	_deployment_feedback = Label.new()
	_deployment_feedback.name = "CombatDeploymentFeedback"
	_deployment_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_deployment_feedback.modulate = Color("b8f8ff")
	content.add_child(_deployment_feedback)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	content.add_child(buttons)
	_deployment_reset = Button.new()
	_deployment_reset.name = "CombatDeploymentReset"
	_deployment_reset.text = "Сбросить"
	_deployment_reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deployment_reset.pressed.connect(_reset_deployment)
	buttons.add_child(_deployment_reset)
	_deployment_start = Button.new()
	_deployment_start.name = "CombatDeploymentStart"
	_deployment_start.text = "Начать бой"
	_deployment_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deployment_start.pressed.connect(_confirm_deployment)
	buttons.add_child(_deployment_start)
	_deployment_panel.visible = false
	add_child(_deployment_panel)


func _build_deployment_ready_panel() -> void:
	_deployment_ready_panel = PanelContainer.new()
	_deployment_ready_panel.name = "CombatDeploymentReadyPanel"
	_deployment_ready_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_deployment_ready_panel.offset_left = -390
	_deployment_ready_panel.offset_top = -190
	_deployment_ready_panel.offset_right = -18
	_deployment_ready_panel.offset_bottom = -22
	_deployment_ready_panel.add_theme_stylebox_override(
		"panel", _panel_style(Color(0.035, 0.08, 0.12, 0.94), Color("35dcea"))
	)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 14)
	_deployment_ready_panel.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	margin.add_child(content)
	var title := Label.new()
	title.text = "ГРУППА ГОТОВА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = Color("8cf7ff")
	content.add_child(title)
	var hint := Label.new()
	hint.text = "Стартовая расстановка встречи готова." if _library_test else "Сохранённая стратегия уже применена."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate = COLOR_MUTED
	content.add_child(hint)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	content.add_child(buttons)
	_deployment_ready_start = Button.new()
	_deployment_ready_start.name = "CombatDeploymentReadyStart"
	_deployment_ready_start.text = "НАЧАТЬ БОЙ"
	_deployment_ready_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deployment_ready_start.pressed.connect(_confirm_deployment)
	buttons.add_child(_deployment_ready_start)
	_deployment_ready_edit = Button.new()
	_deployment_ready_edit.name = "CombatDeploymentReadyEdit"
	_deployment_ready_edit.text = "ИЗМЕНИТЬ СТРАТЕГИЮ"
	_deployment_ready_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deployment_ready_edit.pressed.connect(_enter_deployment_edit)
	buttons.add_child(_deployment_ready_edit)
	_deployment_ready_panel.visible = false
	add_child(_deployment_ready_panel)


func _build_header() -> Control:
	var header := HFlowContainer.new()
	header.add_theme_constant_override("separation", 14)
	var title_box := VBoxContainer.new()
	_header_title_box = title_box
	title_box.custom_minimum_size.x = 360.0
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)
	_title_label = Label.new()
	_title_label.text = "EMBER COMBAT LAB · E1"
	_title_label.clip_text = true
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_label.add_theme_font_size_override("font_size", 25)
	_title_label.modulate = COLOR_ACCENT
	title_box.add_child(_title_label)
	_subtitle_label = Label.new()
	_subtitle_label.text = "Мокрый проводник · D1, не production battle/save schema"
	_subtitle_label.clip_text = true
	_subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_subtitle_label.modulate = COLOR_MUTED
	title_box.add_child(_subtitle_label)
	_charge_warning = Label.new()
	_charge_warning.name = "CombatChargeWarning"
	_charge_warning.text = "Рывок кабана · выйди с красной полосы"
	_charge_warning.add_theme_color_override("font_color", Color("ffac87"))
	_charge_warning.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_charge_warning.hide()
	title_box.add_child(_charge_warning)
	_mode_picker = OptionButton.new()
	_mode_picker.name = "CombatEncounterMode"
	_mode_picker.fit_to_longest_item = false
	_mode_picker.custom_minimum_size.x = 270.0
	_mode_picker.add_item("E1 · Области")
	_mode_picker.set_item_metadata(0, "zones")
	_mode_picker.add_item("E2 · Сетка 7×5")
	_mode_picker.set_item_metadata(1, "grid")
	_mode_picker.add_item("E3 · Хранитель оттепели")
	_mode_picker.set_item_metadata(2, "terrain")
	_mode_picker.add_item("E4 · Вертикаль 10×8")
	_mode_picker.set_item_metadata(3, "vertical")
	_mode_picker.add_item("E5 · Нагрузка 16×12")
	_mode_picker.set_item_metadata(4, "stress")
	for encounter_id in EncounterCatalog.ids():
		var encounter := EncounterCatalog.definition(encounter_id)
		if encounter == null:
			continue
		_mode_picker.add_item("Встреча · %s" % encounter.display_name)
		_mode_picker.set_item_metadata(_mode_picker.item_count - 1, "encounter:%s" % encounter_id)
	_mode_picker.item_selected.connect(_select_encounter_mode)
	header.add_child(_mode_picker)
	_view_picker = OptionButton.new()
	_view_picker.name = "CombatFieldViewMode"
	_view_picker.fit_to_longest_item = false
	_view_picker.custom_minimum_size.x = 150.0
	_view_picker.add_item("Вид · 3D")
	_view_picker.set_item_metadata(0, "3d")
	_view_picker.add_item("Вид · 2D диагностика")
	_view_picker.set_item_metadata(1, "2d")
	_view_picker.item_selected.connect(_select_field_view_mode)
	header.add_child(_view_picker)
	_camera_menu = MenuButton.new()
	_camera_menu.name = "CombatCameraMenu"
	_camera_menu.text = "Камера ▾"
	_camera_menu.tooltip_text = "WASD / СКМ — панорама · ПКМ — поворот и наклон · колесо — масштаб\nPgUp/PgDn — высота · F — план · V — цель · End — следовать · Home — весь план\nСтик R — поворот · удерживать L3: стик R — панорама, крестовина — масштаб и высота, A — герой, X — цель, Y — обзор"
	var camera_popup := _camera_menu.get_popup()
	camera_popup.add_item("Весь план и автообзор · Home", CAMERA_MENU_OVERVIEW)
	camera_popup.add_item("Следовать за бойцом · End", CAMERA_MENU_FOLLOW)
	camera_popup.add_item("К выбранной цели · V", CAMERA_MENU_TARGET)
	camera_popup.add_check_item("Умная тактическая камера", CAMERA_MENU_SMART)
	camera_popup.add_check_item("Помогать при смене хода", CAMERA_MENU_FOLLOW_TURN)
	camera_popup.add_check_item("Акцент камеры на действиях", CAMERA_MENU_ACTION)
	if _uses_field_dock():
		camera_popup.add_check_item("Приближённый обзор · проба", CAMERA_MENU_CLOSE_FIELD)
	camera_popup.add_separator()
	camera_popup.add_check_item("Инверсия по вертикали", CAMERA_MENU_INVERT_VERTICAL)
	camera_popup.add_check_item("Поворот по сторонам · плавно", CAMERA_MENU_STEP_ROTATION)
	camera_popup.add_separator()
	camera_popup.add_check_item("Блокировать горизонтальный поворот", CAMERA_MENU_LOCK_HORIZONTAL)
	camera_popup.add_check_item("Блокировать вертикальный наклон", CAMERA_MENU_LOCK_VERTICAL)
	camera_popup.id_pressed.connect(_on_camera_menu_pressed)
	header.add_child(_camera_menu)
	var test_run := _test_run()
	if _uses_field_dock():
		_hud_trial_picker = OptionButton.new()
		_hud_trial_picker.name = "CombatHudTrialPicker" if not test_run.is_empty() else "CombatCompassAppearancePicker"
		_hud_trial_picker.tooltip_text = "Сравнение оформления боя"
		_hud_trial = HudTrial.selected(get_node_or_null("/root/EmberExploreProgress") as EmberExploreState)
		var diagnostic_layout := int(test_run.get("hud", -1))
		if diagnostic_layout >= 0 and diagnostic_layout < HudTrial.Layout.COMPASS:
			_hud_trial = diagnostic_layout
		HudTrial.fill_picker(_hud_trial_picker, _hud_trial, not test_run.is_empty())
		_hud_trial_picker.item_selected.connect(_select_hud_trial)
	_outcome_label = Label.new()
	_outcome_label.add_theme_font_size_override("font_size", 18)
	_outcome_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_outcome_label)
	_return_button = Button.new()
	_return_button.name = "CombatReturn"
	_return_button.text = "Вернуться в локацию"
	_return_button.visible = false
	_return_button.pressed.connect(_return_from_encounter)
	header.add_child(_return_button)
	var pause_button := Button.new()
	pause_button.name = "CombatPauseButton"
	pause_button.text = "Меню · Esc"
	pause_button.pressed.connect(_open_pause_menu)
	header.add_child(pause_button)
	_reset_button = Button.new()
	_reset_button.text = "Сбросить · R"
	_reset_button.pressed.connect(_reset_lab)
	header.add_child(_reset_button)
	return header


func _build_timeline() -> Control:
	var panel := PanelContainer.new()
	panel.name = "CombatTimelinePanel"
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.09, 0.15, 0.86), Color("38445d")))
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 10)
	panel.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	margin.add_child(content)
	var caption := Label.new()
	caption.text = "ОЧЕРЕДЬ ХОДОВ"
	caption.modulate = COLOR_MUTED
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(caption)
	_timeline_row = VBoxContainer.new()
	_timeline_row.name = "CombatTimeline"
	_timeline_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_timeline_row.add_theme_constant_override("separation", 5)
	var scroll := ScrollContainer.new()
	scroll.name = "CombatTimelineScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_timeline_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(scroll)
	scroll.add_child(_timeline_row)
	return panel


func _build_field_panel() -> Control:
	var panel := PanelContainer.new()
	_field_panel = panel
	panel.name = "CombatFieldPanel"
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0)))
	_field_row = HBoxContainer.new()
	_field_row.name = "CombatZoneField"
	_field_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_field_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if _external_3d_world != null:
		_field_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_field_row.add_theme_constant_override("separation", 9)
	panel.add_child(_field_row)
	return panel


func _build_console_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "CombatConsolePanel"
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.045, 0.075, 0.88), Color(0.22, 0.36, 0.52, 0.82)))
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	panel.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 5)
	margin.add_child(content)
	_field_heading = Label.new()
	_field_heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_field_heading.max_lines_visible = 2
	_field_heading.modulate = COLOR_ACCENT
	_field_heading.add_theme_font_size_override("font_size", 15)
	content.add_child(_field_heading)
	_source_note = Label.new()
	_source_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_source_note.modulate = Color("8ea0bb")
	_source_note.max_lines_visible = 2
	content.add_child(_source_note)
	_log_label = RichTextLabel.new()
	_log_label.name = "CombatLog"
	_log_label.bbcode_enabled = true
	_log_label.fit_content = false
	_log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_label.custom_minimum_size = Vector2(0, 80)
	_log_label.scroll_active = true
	_log_label.scroll_following = true
	_log_label.add_theme_font_size_override("normal_font_size", 14)
	content.add_child(_log_label)
	_console_input = LineEdit.new()
	_console_input.name = "CombatConsoleInput"
	_console_input.placeholder_text = "~ команда…  help — список команд"
	_console_input.clear_button_enabled = true
	_console_input.text_submitted.connect(_submit_console_command)
	content.add_child(_console_input)
	return panel


func _build_command_panel() -> Control:
	var panel := PanelContainer.new()
	panel.name = "CombatCommandPanel"
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.09, 0.15, 0.9), Color("44516b")))
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 16)
	panel.add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)
	_turn_label = Label.new()
	_turn_label.name = "CombatTurnLabel"
	_turn_label.add_theme_font_size_override("font_size", 21)
	content.add_child(_turn_label)
	_movement_row = HBoxContainer.new()
	_movement_row.name = "CombatMovementRow"
	_movement_row.add_theme_constant_override("separation", 6)
	content.add_child(_movement_row)
	_move_button = Button.new()
	_move_button.name = "CombatMoveMode"
	_move_button.text = "Перемещение по клеткам · M"
	_move_button.toggle_mode = true
	_move_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_move_button.pressed.connect(_toggle_move_mode)
	_movement_row.add_child(_move_button)
	_cancel_move_button = Button.new()
	_cancel_move_button.name = "CombatCancelMove"
	_cancel_move_button.text = "Вернуть"
	_cancel_move_button.pressed.connect(_cancel_pending_move)
	_movement_row.add_child(_cancel_move_button)
	var action_caption := Label.new()
	action_caption.text = "ДЕЙСТВИЯ"
	action_caption.modulate = COLOR_MUTED
	content.add_child(action_caption)
	_action_list = VBoxContainer.new()
	_action_list.name = "CombatActions"
	_action_list.add_theme_constant_override("separation", 6)
	content.add_child(_action_list)
	_target_hint = Label.new()
	_target_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_target_hint.modulate = COLOR_MUTED
	content.add_child(_target_hint)
	_preview_caption = Label.new()
	_preview_caption.name = "CombatPreviewCaption"
	_preview_caption.text = "УСЛОВИЯ И ЭФФЕКТ"
	_preview_caption.modulate = COLOR_ACCENT
	content.add_child(_preview_caption)
	_preview_label = RichTextLabel.new()
	_preview_label.name = "CombatPreview"
	_preview_label.bbcode_enabled = true
	_preview_label.fit_content = true
	_preview_label.custom_minimum_size = Vector2(0, 92)
	_preview_label.add_theme_stylebox_override("normal", _panel_style(Color("151b27"), Color("49566e")))
	content.add_child(_preview_label)
	_predicted_label = Label.new()
	_predicted_label.name = "CombatPredictedTimeline"
	_predicted_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_predicted_label.modulate = Color("a9b8d0")
	content.add_child(_predicted_label)
	_confirm_button = Button.new()
	_confirm_button.name = "CombatConfirm"
	_confirm_button.text = "Действие выполняется после выбора цели"
	_confirm_button.custom_minimum_size = Vector2(0, 44)
	_confirm_button.pressed.connect(_confirm_action)
	_confirm_button.visible = false
	content.add_child(_confirm_button)
	_lift_choice_row = HBoxContainer.new()
	_lift_choice_row.name = "CombatLiftChoice"
	_lift_choice_row.add_theme_constant_override("separation", 8)
	_lift_choice_row.visible = false
	content.add_child(_lift_choice_row)
	_lift_throw_button = Button.new()
	_lift_throw_button.name = "CombatLiftThrowNow"
	_lift_throw_button.text = "Бросить"
	_lift_throw_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lift_throw_button.pressed.connect(_choose_lift_throw)
	_lift_choice_row.add_child(_lift_throw_button)
	_lift_hold_button = Button.new()
	_lift_hold_button.name = "CombatLiftKeepHeld"
	_lift_hold_button.text = "Удерживать\nи защищаться"
	_lift_hold_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lift_hold_button.pressed.connect(_choose_lift_hold)
	_lift_choice_row.add_child(_lift_hold_button)
	var lower := Button.new()
	lower.name = "CombatLiftLower"
	lower.text = "Опустить"
	lower.pressed.connect(_choose_lift_lower)
	_lift_choice_row.add_child(lower)
	_scope_label = Label.new()
	_scope_label.text = "Лаборатория не сохраняет прогресс и не создаёт battle Resources. Здесь проверяются только решения D1."
	_scope_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scope_label.modulate = Color("77869f")
	_scope_label.visible = false
	content.add_child(_scope_label)
	return panel


func _build_ability_info_panel() -> void:
	_ability_info_panel = PanelContainer.new()
	_ability_info_panel.name = "CombatAbilityInfoPanel"
	_ability_info_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_ability_info_panel.offset_left = 665
	_ability_info_panel.offset_top = -218
	_ability_info_panel.offset_right = -470
	_ability_info_panel.offset_bottom = -52
	_ability_info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_info_panel.add_theme_stylebox_override(
		"panel", _panel_style(Color(0.035, 0.055, 0.09, 0.94), Color("44516b"))
	)
	add_child(_ability_info_panel)
	_ability_info_label = RichTextLabel.new()
	_ability_info_label.name = "CombatAbilityInfo"
	_ability_info_label.bbcode_enabled = true
	_ability_info_label.fit_content = false
	_ability_info_label.scroll_active = true
	_ability_info_label.add_theme_font_size_override("normal_font_size", 14)
	_ability_info_panel.add_child(_ability_info_label)


func _build_enemy_info_panel() -> void:
	_enemy_info_panel = PanelContainer.new()
	_enemy_info_panel.name = "CombatEnemyInfoPanel"
	_enemy_info_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_enemy_info_panel.offset_left = -430
	_enemy_info_panel.offset_top = 96
	_enemy_info_panel.offset_right = -16
	_enemy_info_panel.offset_bottom = 392
	_enemy_info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_enemy_info_panel.add_theme_stylebox_override(
		"panel", _panel_style(Color(0.045, 0.055, 0.085, 0.96), Color(COLOR_ENEMY, 0.8))
	)
	_enemy_info_panel.visible = false
	add_child(_enemy_info_panel)
	_enemy_info_label = RichTextLabel.new()
	_enemy_info_label.name = "CombatEnemyInfo"
	_enemy_info_label.bbcode_enabled = true
	_enemy_info_label.fit_content = false
	_enemy_info_label.scroll_active = true
	_enemy_info_label.add_theme_font_size_override("normal_font_size", 14)
	_enemy_info_panel.add_child(_enemy_info_label)


func _build_radial_menu() -> void:
	_radial_menu = Control.new()
	_radial_menu.name = "CombatRadialMenu"
	if not _uses_field_dock():
		_radial_menu.custom_minimum_size = Vector2(360, 360)
		_radial_menu.size = Vector2(360, 360)
	_radial_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radial_menu.visible = false
	add_child(_radial_menu)
	_compass_command_feedback = Compass.CommandFeedback.new()
	_compass_command_feedback.name = "CompassCommandFeedback"
	add_child(_compass_command_feedback)

	_radial_ring = Panel.new()
	_radial_ring.name = "CombatRadialRing"
	_radial_ring.position = Vector2(87, 87)
	_radial_ring.size = Vector2(186, 186)
	_radial_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radial_ring.visible = not _uses_field_dock()
	var ring_style := StyleBoxFlat.new()
	ring_style.bg_color = Color(0.04, 0.07, 0.12, 0.32)
	ring_style.border_color = Color(COLOR_HERO, 0.8)
	ring_style.set_border_width_all(3)
	ring_style.set_corner_radius_all(96)
	_radial_ring.add_theme_stylebox_override("panel", ring_style)
	_radial_menu.add_child(_radial_ring)
	_compass_rose = Compass.CommandRose.new()
	_compass_rose.name = "CompassRose"
	_compass_rose.position = Vector2(117, 97)
	_compass_rose.size = Vector2(38, 38)
	_compass_rose.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_compass_rose.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass_rose.texture = _compass.icon("rose")
	_compass_rose.hide()
	_radial_menu.add_child(_compass_rose)

	_radial_confirm = Button.new()
	_radial_confirm.name = "CombatRadialConfirm"
	_radial_confirm.position = Vector2(119, 184)
	_radial_confirm.size = Vector2(122, 36)
	_radial_confirm.text = "ВЫПОЛНЯЕТСЯ ПО ЦЕЛИ"
	_radial_confirm.visible = false
	_radial_menu.add_child(_radial_confirm)

	_command_drawer = PanelContainer.new()
	_command_drawer.name = "CombatCommandDrawer"
	if not _uses_field_dock():
		_command_drawer.custom_minimum_size = Vector2(330, 300)
		_command_drawer.size = Vector2(330, 300)
	_command_drawer.mouse_filter = Control.MOUSE_FILTER_STOP
	_command_drawer.visible = false
	_command_drawer.add_theme_stylebox_override(
		"panel", _panel_style(Color(0.025, 0.045, 0.075, 0.98), Color("536886"))
	)
	add_child(_command_drawer)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	_command_drawer.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	margin.add_child(content)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	content.add_child(header)
	_command_drawer_title = Label.new()
	_command_drawer_title.name = "CombatCommandDrawerTitle"
	_command_drawer_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_command_drawer_title.add_theme_color_override("font_color", COLOR_ACCENT)
	_command_drawer_title.add_theme_font_size_override("font_size", 16)
	header.add_child(_command_drawer_title)
	_command_drawer_close = Button.new()
	_command_drawer_close.name = "CombatCommandDrawerClose"
	_command_drawer_close.text = "Назад · Esc"
	_command_drawer_close.pressed.connect(_open_radial_page.bind("root"))
	header.add_child(_command_drawer_close)
	var scroll := ScrollContainer.new()
	scroll.name = "CombatCommandDrawerScroll"
	scroll.custom_minimum_size = Vector2(0, 130 if _uses_field_dock() else 238)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	_command_drawer_list = VBoxContainer.new()
	_command_drawer_list.name = "CombatCommandDrawerList"
	if not _uses_field_dock():
		_command_drawer_list.custom_minimum_size = Vector2(300, 0)
	_command_drawer_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_command_drawer_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_command_drawer_list)


func _build_result_overlay() -> void:
	_result_overlay = ColorRect.new()
	_result_overlay.name = "CombatResultOverlay"
	_result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_overlay.color = Color(0.025, 0.035, 0.06, 0.82)
	_result_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_overlay.visible = false
	add_child(_result_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "CombatResultPanel"
	panel.custom_minimum_size = Vector2(680, 440)
	panel.add_theme_stylebox_override("panel", _panel_style(Color("182234"), COLOR_ACCENT))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 28)
	panel.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 18)
	margin.add_child(content)
	_result_title = Label.new()
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title.add_theme_font_size_override("font_size", 34)
	_result_title.modulate = COLOR_ACCENT
	content.add_child(_result_title)
	_result_body = Label.new()
	_result_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_body.add_theme_font_size_override("font_size", 18)
	_result_body.modulate = COLOR_TEXT
	content.add_child(_result_body)
	_build_result_load_panel(content)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(spacer)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	content.add_child(buttons)
	_result_retry = Button.new()
	_result_retry.name = "CombatResultRetry"
	_result_retry.text = "Повторить · R"
	_result_retry.custom_minimum_size = Vector2(155, 48)
	_result_retry.pressed.connect(_retry_encounter)
	buttons.add_child(_result_retry)
	_result_load = Button.new()
	_result_load.name = "CombatResultLoad"
	_result_load.text = "Начать забег заново" if in_place_context.has("restartBattleSession") else "Загрузить сохранение"
	_result_load.custom_minimum_size = Vector2(210, 48)
	_result_load.pressed.connect(_open_defeat_load_choices)
	buttons.add_child(_result_load)
	_result_continue = Button.new()
	_result_continue.name = "CombatResultContinue"
	_result_continue.text = "Продолжить · Enter"
	_result_continue.custom_minimum_size = Vector2(190, 48)
	_result_continue.pressed.connect(_return_from_encounter)
	buttons.add_child(_result_continue)


func _build_result_load_panel(parent: VBoxContainer) -> void:
	_result_load_panel = VBoxContainer.new()
	_result_load_panel.name = "CombatDefeatLoadPanel"
	_result_load_panel.add_theme_constant_override("separation", 8)
	_result_load_panel.visible = false
	parent.add_child(_result_load_panel)
	var title := Label.new()
	title.text = "ВЫБЕРИТЕ СОХРАНЕНИЕ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.modulate = COLOR_ACCENT
	_result_load_panel.add_child(title)
	for slot in EmberExploreState.MANUAL_SLOT_COUNT:
		var button := Button.new()
		button.name = "CombatDefeatLoadSlot%d" % (slot + 1)
		button.custom_minimum_size = Vector2(0, 44)
		button.pressed.connect(_load_defeat_save.bind("manual", slot))
		_result_load_panel.add_child(button)
		_result_load_buttons.append(button)
	var autosave := Button.new()
	autosave.name = "CombatDefeatLoadAutosave"
	autosave.custom_minimum_size = Vector2(0, 44)
	autosave.pressed.connect(_load_defeat_save.bind("autosave", -1))
	_result_load_panel.add_child(autosave)
	_result_load_buttons.append(autosave)
	_result_load_feedback = Label.new()
	_result_load_feedback.name = "CombatDefeatLoadFeedback"
	_result_load_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_load_feedback.modulate = COLOR_ENEMY
	_result_load_panel.add_child(_result_load_feedback)
	_result_load_back = Button.new()
	_result_load_back.name = "CombatDefeatLoadBack"
	_result_load_back.text = "Назад · Esc"
	_result_load_back.custom_minimum_size = Vector2(0, 44)
	_result_load_back.pressed.connect(_close_defeat_load_choices)
	_result_load_panel.add_child(_result_load_back)


func _build_pause_overlay() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.name = "CombatPauseOverlay"
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.color = Color(0.015, 0.025, 0.045, 0.86)
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_overlay.visible = false
	add_child(_pause_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "CombatPausePanel"
	panel.custom_minimum_size = Vector2(430, 360)
	panel.add_theme_stylebox_override("panel", Compass.panel_style(Color("332839"), Compass.GOLD) if _uses_field_dock() else _panel_style(Color("182234"), COLOR_HERO))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 30)
	panel.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	margin.add_child(content)
	var title := Label.new()
	title.text = "ПАУЗА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.modulate = COLOR_ACCENT
	content.add_child(title)
	var hint := Label.new()
	hint.text = "Бой остановлен. Esc — продолжить."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate = COLOR_MUTED
	var test_run := _test_run()
	if not test_run.is_empty():
		hint.text = _test_run_diagnostics(test_run)
	content.add_child(hint)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(spacer)
	_pause_resume = Button.new()
	_pause_resume.name = "CombatPauseResume"
	_pause_resume.text = "Продолжить"
	_pause_resume.custom_minimum_size = Vector2(0, 50)
	_pause_resume.pressed.connect(_close_pause_menu)
	content.add_child(_pause_resume)
	var retry := Button.new()
	retry.name = "CombatPauseRetry"
	retry.text = "Повторить бой"
	retry.custom_minimum_size = Vector2(0, 50)
	retry.pressed.connect(_restart_from_pause)
	content.add_child(retry)
	if _uses_field_dock():
		var settings := VBoxContainer.new()
		settings.name = "CombatPauseDisplaySettings"
		settings.add_theme_constant_override("separation", 6)
		content.add_child(settings)
		var heading := Label.new()
		heading.text = "Оформление и камера"
		heading.add_theme_color_override("font_color", Compass.GOLD)
		settings.add_child(heading)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		settings.add_child(row)
		_camera_menu.reparent(row, false)
		_camera_menu.flat = false
		row.add_child(_hud_trial_picker)
		_hud_trial_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_view_picker.reparent(settings, false)

	if not test_run.is_empty():
		var restore := Button.new()
		restore.name = "CombatTrialRestoreVitals"
		restore.text = "Восстановить HP / MP в этом бою"
		restore.custom_minimum_size.y = 42.0
		restore.pressed.connect(_restore_test_combat_vitals)
		content.add_child(restore)
	var quit := Button.new()
	quit.name = "CombatPauseQuit"
	quit.text = "Закрыть игру"
	quit.custom_minimum_size = Vector2(0, 50)
	quit.pressed.connect(_quit_game)
	content.add_child(quit)


func _build_fade_overlay() -> void:
	_fade_overlay = ColorRect.new()
	_fade_overlay.name = "CombatFadeOverlay"
	_fade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_overlay.color = Color.BLACK
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_fade_overlay)


func _reset_lab(reopen_deployment: bool = true, retry_confirmed: bool = false) -> void:
	release_world_presentation()
	_last_enemy_decision = ""
	_lift_menu_ready = false
	if not retry_confirmed:
		_confirmed_deployment = {}
	_refresh_mode_copy()
	var laboratory_field := _field_for_mode()
	_battle_seed_serial += 1
	var battle_seed := int(in_place_context.get("battleSeed", int(Time.get_ticks_usec()) ^ (_battle_seed_serial * 7919)))
	_state = (
		_authored_encounter.initial_state(_party_snapshot, battle_seed, _active_hero_ids_snapshot)
		if _authored_encounter != null
		else (Grid.field_mutation_state(null, battle_seed)
		if _encounter_mode == "terrain"
		else (Grid.initial_state(laboratory_field, battle_seed) if _is_grid_mode() else Combat.initial_state(battle_seed)))
	)
	if _library_test:
		_state = EmberCombatTransition.LabSetup.apply(_state, _library_setup)
	var actor_cells: Dictionary = in_place_context.get("fieldActorCells", {})
	var active_field := in_place_context.get("battlefield") as EmberBattlefieldResource
	if not in_place_context.is_empty():
		if active_field != null:
			_state["grid"] = active_field.to_grid_dictionary()
		if in_place_context.has("fieldIntro"):
			_state["log"][0] = in_place_context.fieldIntro
		for id: String in actor_cells:
			_state.units[id]["cell"] = actor_cells[id]
		_state = preload("res://scripts/ember_field_encounter.gd").with_initiative(
			_state, str(in_place_context.get("initiative", "player")), str(in_place_context.get("entryAttacker", "")))
		if in_place_context.has("passageRule"):
			_state["passageRule"] = in_place_context.passageRule.duplicate(true)
		if in_place_context.has("reinforcementNames"):
			_state.log.append("Подкрепление вступает в бой · " + ", ".join(in_place_context.reinforcementNames))
		_state = preload("res://scripts/ember_combat_world_items.gd").install(_state,in_place_context.get("worldItems",{}))
		_state["fieldGeometry"] = in_place_context.get("fieldGeometry", {}).duplicate(true)
		var wet_cells: Array = in_place_context.get("wetCells", [])
		for cell: Vector2i in wet_cells:
			var row: Dictionary = _state.grid.cells[EmberCombatTerrain.cell_key(cell)]
			row["tags"] = ["wet"]
			row["group"] = "field_puddle"
			row["terrain"] = EmberBattlefieldResource.TerrainKind.WET
		var shallow: Dictionary = in_place_context.get("shallowWaterCells", {})
		preload("res://scripts/ember_field_encounter.gd").install_painted_surfaces(_state, shallow, "shallow_")
		var painted_surfaces: Dictionary = in_place_context.get("paintedSurfaceCells", {})
		preload("res://scripts/ember_field_encounter.gd").install_painted_surfaces(_state, painted_surfaces)
		var leaves_key := EmberCombatTerrain.cell_key(in_place_context.get("dryLeavesCell", Vector2i(-1, -1)))
		if _state.grid.cells.has(leaves_key):
			var leaves: Dictionary = _state.grid.cells[leaves_key]
			if leaves.get("tags", []).is_empty():
				leaves["tags"] = ["dry_leaves"]
		if (not shallow.is_empty() and _authored_encounter != null and _authored_encounter.encounter_id == "shore_boar") \
				or (not wet_cells.is_empty() and _authored_encounter != null and _authored_encounter.encounter_id == "tide_pressure"):
			_add_lab_effect_actions("mira", ["spark", "chill"])
		elif "wet" in painted_surfaces.values():
			_add_lab_effect_actions("mira", ["chill"])
		if "burning_leaves" in painted_surfaces.values():
			_add_lab_effect_actions("mira", ["douse"])
	if _authored_encounter == null and _is_grid_mode():
		_add_lab_effect_actions("mira", ["earth_raise", "earth_wall", "wind_spread"])
	var trials: Dictionary = _test_run().get("trialActions", {})
	for unit_id: String in trials:
		var action_ids: Array[String] = []
		action_ids.assign(trials[unit_id])
		_add_lab_effect_actions(unit_id, action_ids)
	var battle_inventory := (
		_inventory_snapshot
		if _authored_encounter != null
		else {"herb": 2, "qingxin_tea": 1, "revival_spark": 1}
	)
	_state = Combat.with_inventory(
		_state, battle_inventory, _combat_item_definitions(battle_inventory)
	)
	var deployment_field := active_field
	if deployment_field == null:
		deployment_field = _authored_encounter.battlefield if _authored_encounter != null else laboratory_field
	_deployment_allowed_cells.clear()
	if deployment_field != null and actor_cells.is_empty():
		_deployment_allowed_cells.assign(in_place_context.get("fieldPartySlots", deployment_field.party_deployment_cells))
	var defaults := Grid.deployment_default_placement(_state, _deployment_allowed_cells) if actor_cells.is_empty() else {}
	var customizable := actor_cells.is_empty() and Grid.deployment_enabled(_state, _deployment_allowed_cells)
	_strategy_deployment = (
		Grid.deployment_strategy_placement(
			_state,
			_deployment_allowed_cells,
			EmberPartyState.normalize_battle_strategy(_strategy_snapshot),
		)
		if customizable
		else defaults
	)
	if retry_confirmed and not _confirmed_deployment.is_empty():
		_deployment_placement = _confirmed_deployment.duplicate(true)
	else:
		_deployment_placement = _strategy_deployment.duplicate(true)
	_state = Grid.with_deployment(_state, _deployment_placement)
	_deployment_active = (
		reopen_deployment
		and customizable
	)
	_deployment_ready = _deployment_active
	_deployment_editing = false
	_deployment_selected_hero_id = ""
	_deployment_selecting_cell = false
	if _deployment_active:
		_deployment_feedback.text = "Выберите героя для размещения."
	if _external_3d_world != null:
		if _external_3d_world.has_method("request_camera_overview"):
			_external_3d_world.call("request_camera_overview")
		_external_3d_world.set(
			"battlefield",
			deployment_field,
		)
	_selected_action = ""
	_selected_target = ""
	_selected_target_cell = Combat.INVALID_CELL
	_selected_secondary_cell = Combat.INVALID_CELL
	_lifted_target_id = ""
	_current_preview = {}
	_move_mode = false
	_radial_targeting = false
	_radial_page = "root"
	_radial_actor_id = ""
	_selection_actor_id = ""
	_browsed_command_id = ""
	_selection_origin_page = "root"
	_selection_origin_action = ""
	_hovered_unit_id = ""
	_pending_actor_id = ""
	_manual_move_selected = false
	_pending_cell = Vector2i(-1, -1)
	_transition_in_progress = false
	if retry_confirmed and is_instance_valid(_external_3d_world):
		_external_3d_world.call("face_battle_formation", _state)
	if not _deployment_active and not entry_transition_active: _advance_enemy_turns()
	_refresh()
	if _deployment_ready:
		call_deferred("_focus_deployment_ready")


func finish_world_entry() -> void:
	entry_transition_active = false
	if not _deployment_active: _advance_enemy_turns()
	_refresh()


func _add_lab_effect_actions(unit_id: String, action_ids: Array[String]) -> void:
	## Local encounter and laboratory actions leave canonical hero Resources intact.
	var units: Dictionary = _state.get("units", {})
	if not units.has(unit_id):
		return
	var unit: Dictionary = units[unit_id]
	if unit.has("abilityLoadout"):
		return
	var actions: Array = unit.get("actions", []).duplicate()
	for action_id in action_ids:
		if action_id not in actions:
			actions.append(action_id)
	unit["actions"] = actions
	units[unit_id] = unit
	_state["units"] = units


func _refresh_deployment_ui() -> void:
	if _deployment_panel == null or _deployment_ready_panel == null:
		return
	_deployment_ready_panel.visible = _deployment_ready
	_deployment_panel.visible = _deployment_editing
	var errors := Grid.deployment_validation_errors(
		_state, _deployment_allowed_cells, _deployment_placement
	)
	_deployment_ready_start.disabled = not errors.is_empty()
	if not _deployment_editing:
		return
	_clear(_deployment_hero_list)
	for hero_id in Grid.deployment_hero_ids(_state):
		var unit := Combat.unit_definition(_state, hero_id)
		var cell: Vector2i = _deployment_placement.get(hero_id, Combat.INVALID_CELL)
		var button := Button.new()
		button.name = "CombatDeploymentHero_%s" % hero_id
		button.text = "%s  ·  %s" % [str(unit.get("name", hero_id)), Grid.cell_label(cell)]
		button.toggle_mode = true
		button.button_pressed = hero_id == _deployment_selected_hero_id
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 50)
		button.pressed.connect(_select_deployment_hero.bind(hero_id))
		_deployment_hero_list.add_child(button)
	_deployment_start.disabled = not errors.is_empty()
	if not errors.is_empty():
		_deployment_feedback.text = errors[0]


func _select_deployment_hero(hero_id: String) -> void:
	if not _deployment_editing or hero_id not in Grid.deployment_hero_ids(_state):
		return
	_deployment_selected_hero_id = hero_id
	_deployment_selecting_cell = true
	_hover_cell = _deployment_placement.get(hero_id, Combat.INVALID_CELL)
	_deployment_feedback.text = "%s: выберите бирюзовую клетку на поле. Esc/B — назад." % str(
		Combat.unit_definition(_state, hero_id).get("name", hero_id)
	)
	_refresh()


func _place_selected_hero(cell: Vector2i) -> bool:
	if not _deployment_editing or _deployment_selected_hero_id.is_empty():
		return false
	var moved := Grid.deployment_move(
		_state,
		_deployment_allowed_cells,
		_deployment_placement,
		_deployment_selected_hero_id,
		cell,
	)
	if not bool(moved.get("ok", false)):
		_deployment_feedback.text = str(moved.get("error", "Клетка недоступна."))
		_refresh()
		return false
	_deployment_placement = (moved.get("placement", {}) as Dictionary).duplicate(true)
	_state = Grid.with_deployment(_state, _deployment_placement)
	_hover_cell = cell
	var swapped_id := str(moved.get("swappedHeroId", ""))
	_deployment_feedback.text = (
		"Герои поменялись местами."
		if not swapped_id.is_empty()
		else "%s размещён на %s." % [
			str(Combat.unit_definition(_state, _deployment_selected_hero_id).get("name", _deployment_selected_hero_id)),
			Grid.cell_label(cell),
		]
	)
	_refresh()
	return true


func _reset_deployment() -> void:
	if not _deployment_editing:
		return
	_deployment_placement = _strategy_deployment.duplicate(true)
	_state = Grid.with_deployment(_state, _deployment_placement)
	_deployment_selected_hero_id = ""
	_deployment_selecting_cell = false
	_hover_cell = Combat.INVALID_CELL
	_deployment_feedback.text = "Возвращена сохранённая стратегия."
	_refresh()
	call_deferred("_focus_first_deployment_hero")


func _confirm_deployment() -> bool:
	if entry_transition_active: return false
	if not _deployment_active:
		return false
	var errors := Grid.deployment_validation_errors(
		_state, _deployment_allowed_cells, _deployment_placement
	)
	if not errors.is_empty():
		_deployment_feedback.text = errors[0]
		_refresh()
		return false
	_confirmed_deployment = _deployment_placement.duplicate(true)
	_state = Grid.with_deployment(_state, _confirmed_deployment)
	var actor_id := Combat.current_unit_id(_state)
	_pending_actor_id = actor_id
	_pending_cell = Combat.unit_definition(_state, actor_id).get("cell", Combat.INVALID_CELL)
	_manual_move_selected = false
	_move_mode = false
	_deployment_active = false
	_deployment_ready = false
	_deployment_editing = false
	_deployment_selected_hero_id = ""
	_deployment_selecting_cell = false
	_hover_cell = Combat.INVALID_CELL
	if is_instance_valid(_external_3d_world):
		_external_3d_world.call("face_battle_formation", _state)
	_advance_enemy_turns()
	_refresh()
	call_deferred("_focus_first_radial_button")
	return true


func _return_deployment_focus() -> void:
	_deployment_selecting_cell = false
	var hero_id := _deployment_selected_hero_id
	_deployment_selected_hero_id = ""
	_hover_cell = Combat.INVALID_CELL
	_deployment_feedback.text = "Выберите героя для размещения."
	_refresh()
	call_deferred("_focus_deployment_hero", hero_id)


func _enter_deployment_edit() -> void:
	if not _deployment_ready:
		return
	_deployment_ready = false
	_deployment_editing = true
	_deployment_feedback.text = "Выберите героя для размещения."
	_refresh()
	call_deferred("_focus_first_deployment_hero")


func _focus_deployment_ready() -> void:
	if _deployment_ready and _deployment_ready_start != null and _deployment_ready_start.is_inside_tree():
		_deployment_ready_start.grab_focus()


func _focus_first_deployment_hero() -> void:
	if (
		not is_inside_tree()
		or not _deployment_editing
		or _deployment_hero_list == null
		or not _deployment_hero_list.is_inside_tree()
	):
		return
	for child in _deployment_hero_list.get_children():
		if child is Button and child.is_inside_tree() and not (child as Button).disabled:
			(child as Button).grab_focus()
			return


func _focus_deployment_hero(hero_id: String) -> void:
	if not _deployment_editing:
		return
	var button := find_child("CombatDeploymentHero_%s" % hero_id, true, false) as Button
	if button != null and button.is_inside_tree():
		button.grab_focus()
	else:
		_focus_first_deployment_hero()


func _refresh(refresh_world := true) -> void:
	_invalidate_plan_cache()
	_ensure_selection()
	_invalidate_plan_cache()
	var queued: bool = refresh_world and is_instance_valid(_external_3d_world) and _external_3d_world.call("has_queued_action_animations")
	if refresh_world and (queued or _action_presenting()):
		_refresh_field()
		refresh_world = false
	if _action_presenting():
		_refresh_compass()
		_result_overlay.hide()
		_radial_menu.hide()
		_command_drawer.hide()
		_ability_info_panel.hide()
		if _hud_trial_context != null:
			_hud_trial_context.hide()
		return
	_refresh_timeline()
	_refresh_commands()
	if refresh_world:
		_refresh_field()
	_refresh_log()
	_refresh_radial_actions()
	_refresh_ability_info()
	_refresh_enemy_info()
	_refresh_result_overlay()
	_sync_camera_controls()
	_refresh_deployment_ui()
	var compass := _compass_visible()
	_timeline_panel.visible = not _deployment_active and not compass
	_console_panel.visible = not _deployment_active and (not compass or _compass_console_open)
	_command_panel.visible = not _deployment_active and not _trial_visible() and not compass
	_reset_button.visible = not _deployment_active and _authored_encounter == null
	_ability_info_panel.visible = not _deployment_active and _ability_info_panel.visible
	_enemy_info_panel.visible = not _deployment_active and _enemy_info_panel.visible
	_footer.visible = not _deployment_active and not _trial_visible() and not compass
	_refresh_trial_context()
	_refresh_compass()
	_fit_hud_layout.call_deferred()


func _invalidate_plan_cache() -> void:
	var key := "%s|%s|%s" % [hash(_state), _pending_cell, _manual_move_selected]
	if key == _plan_cache_key:
		return
	_plan_cache_key = key
	_action_target_cache.clear()
	_action_target_cell_cache.clear()
	_plan_contexts.clear()
	if not _deployment_active:
		_hover_cell = Combat.INVALID_CELL


func _ensure_selection() -> void:
	if Combat.outcome(_state) != "active":
		_clear_selected_action_state()
		_browsed_command_id = ""
		return
	if _deployment_active:
		_clear_selected_action_state()
		_browsed_command_id = ""
		_pending_actor_id = ""
		_pending_cell = Combat.INVALID_CELL
		_manual_move_selected = false
		_move_mode = false
		return
	var actor_id := Combat.current_unit_id(_state)
	var actor := Combat.unit_definition(_state, actor_id)
	if actor_id != _selection_actor_id:
		_selection_actor_id = actor_id
		_clear_selected_action_state()
		_browsed_command_id = ""
		_selection_origin_page = "root"
		_selection_origin_action = ""
		if _uses_field_dock():
			_radial_page = "root"
	if _is_grid_mode():
		var reachable := Grid.reachable_cells(_state, actor_id)
		if _pending_actor_id != actor_id or _pending_cell not in reachable:
			_pending_actor_id = actor_id
			_pending_cell = actor.get("cell", Vector2i.ZERO)
			_manual_move_selected = false
			_move_mode = false
	if str(actor.get("team", "")) != "hero":
		_clear_selected_action_state()
		_browsed_command_id = ""
		return
	var selection_state := _selection_state()
	var actions: Array[String] = Combat.command_ids_for_current_actor(selection_state, false)
	var item_commands: Array[String] = []
	if Combat.held_target_id(selection_state, actor_id).is_empty():
		item_commands = Combat.combat_item_ids(selection_state)
	if (
		not _browsed_command_id.is_empty()
		and not _browsed_command_id.begins_with("__")
		and _browsed_command_id not in actions
		and _browsed_command_id not in item_commands
	):
		_browsed_command_id = ""
	if _selected_action.is_empty():
		_selected_target = ""
		_selected_target_cell = Combat.INVALID_CELL
		_selected_secondary_cell = Combat.INVALID_CELL
		_lifted_target_id = ""
		_lift_choice = ""
		return
	var command_owned := (
		_selected_action in actions
		or _selected_action in item_commands
	)
	if not command_owned:
		_clear_selected_action_state()
		return
	var selected_definition := Combat.command_definition(selection_state, _selected_action)
	if str(selected_definition.get("target", "")) == "cell":
		_selected_target = ""
	if Combat.aims_at_cells(selected_definition):
		var valid_cells := _action_target_cells(_selected_action)
		if _selected_target_cell not in valid_cells:
			_selected_target_cell = Combat.INVALID_CELL
	else:
		_selected_target_cell = Combat.INVALID_CELL
	var targets := _action_target_ids(_selected_action)
	if (
		str(Combat.command_definition(selection_state, _selected_action).get("effect", "")) != "lift_throw"
		or _lifted_target_id not in targets
	):
		_lifted_target_id = ""
	var ground_selected := _selected_target.is_empty() and _selected_target_cell != Combat.INVALID_CELL and Combat.aims_at_cells(selected_definition)
	if _selected_target not in targets and not ground_selected:
		_selected_target = (
			""
			if _radial_targeting and str(Combat.command_definition(selection_state, _selected_action).get("target", "")) != "self"
			else (targets[0] if not targets.is_empty() else "")
		)
	var valid_secondary_cells := (
		Grid.approach_secondary_cells(
			_state, _selected_action, _selected_target, _pending_cell
		)
		if _is_grid_mode()
		else Combat.valid_secondary_cells(
			selection_state, _selected_action, _selected_target
		)
	)
	if (
		str(Combat.command_definition(selection_state, _selected_action).get("effect", "")) != "lift_throw"
		or _selected_target.is_empty()
		or _selected_secondary_cell not in valid_secondary_cells
	):
		_selected_secondary_cell = Combat.INVALID_CELL


func _refresh_timeline() -> void:
	if _compass_visible():
		return
	_clear(_timeline_row)
	var entries := Combat.timeline(_state, 8)
	var pending: Dictionary = _state.get("charges", {}).duplicate()
	for index in entries.size():
		var entry: Dictionary = entries[index]
		var unit_id := str(entry.get("unitId", ""))
		var unit := Combat.unit_definition(_state, unit_id)
		var intent: Dictionary = pending.get(unit_id, {})
		pending.erase(unit_id)
		var badge := Button.new()
		badge.custom_minimum_size = Vector2(0, 42)
		badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		badge.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var team_color := _unit_color(unit)
		var has_threat := not intent.is_empty()
		var border := Color("ffac87") if has_threat else team_color if index == 0 else team_color.darkened(0.25)
		badge.add_theme_stylebox_override(
			"normal",
			_panel_style(team_color.darkened(0.72), border),
		)
		badge.add_theme_stylebox_override("hover", _panel_style(team_color.darkened(0.55), border.lightened(0.3)))
		badge.text = "%d · %s" % [index + 1, str(unit.get("name", "?"))]
		if _trial_visible() and index == 0:
			badge.text = "Сейчас · %s" % str(unit.get("name", "?"))
		badge.tooltip_text = "%s · speed %d · t %.1f" % [
			str(unit.get("name", "?")), int(unit.get("speed", 0)), float(entry.get("at", 0.0)),
		]
		if has_threat:
			badge.name = "CombatTimelineThreat_" + unit_id
			var detail := str(intent.get("hint", ""))
			var name := str(intent.get("name", ""))
			badge.text = "%d · %s" % [index + 1, name] if intent.has("preparedAction") else "! " + badge.text
			badge.tooltip_text = "%s · %s" % [unit.get("name", "?"), name] + ("\n" + detail if not detail.is_empty() else "")
		badge.focus_mode = Control.FOCUS_ALL if _targets_unit() else Control.FOCUS_NONE
		badge.mouse_entered.connect(_timeline_target.bind(unit_id, false))
		badge.focus_entered.connect(_timeline_target.bind(unit_id, false))
		badge.pressed.connect(_timeline_target.bind(unit_id, true))
		_timeline_row.add_child(badge)


func _targets_unit() -> bool:
	if not _radial_targeting or _move_mode or _selected_action.is_empty() or not _lifted_target_id.is_empty():
		return false
	var target := str(Combat.command_definition(_state, _selected_action).get("target", ""))
	return target not in ["", "self", "cell"]


func _timeline_target(unit_id: String, confirm: bool) -> void:
	if not _targets_unit():
		return
	var cell: Vector2i = Combat.unit_definition(_selection_state(), unit_id).get("cell", Combat.INVALID_CELL)
	_on_grid_cell_hovered(cell, unit_id)
	if confirm:
		_on_grid_cell_chosen(cell, unit_id)


func _refresh_field() -> void:
	if _uses_field_dock() and _state.has("grid"):
		_field_heading.text = "ПОЛЕ · %d×%d" % [_state.grid.width, _state.grid.height]
	var field_action := _selected_action
	var field_target := _selected_target
	var field_move_mode := _moving_on_field()
	if _external_3d_world != null:
		var show_standard_world := _is_grid_mode() and _field_view_mode == "3d"
		_external_3d_world.visible = show_standard_world
		if show_standard_world:
			_clear(_field_row)
			var input_surface := Control.new()
			input_surface.name = "CombatFieldInputSurface"
			input_surface.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			input_surface.size_flags_vertical = Control.SIZE_EXPAND_FILL
			input_surface.mouse_filter = Control.MOUSE_FILTER_STOP
			input_surface.gui_input.connect(_on_external_field_gui_input.bind(input_surface))
			_field_row.add_child(input_surface)
			_external_3d_world.call(
				"configure",
				_state,
				field_action,
				field_target,
				_pending_cell,
				field_move_mode,
				_public_field_preview(field_action),
				_selected_secondary_cell,
				_lifted_target_id,
				_selected_target_cell,
				_deployment_projection(),
			)
			_sync_pair_context_visual()
			return
	if _is_grid_mode():
		var desired_name := "CombatGrid3DField" if _field_view_mode == "3d" else "CombatGridField"
		var grid_view = null
		if _field_row.get_child_count() == 1 and _field_row.get_child(0).name == desired_name:
			grid_view = _field_row.get_child(0) as Control
		else:
			_clear(_field_row)
			grid_view = Grid3DView.new() if _field_view_mode == "3d" else GridView.new()
			grid_view.name = desired_name
			grid_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
			grid_view.cell_chosen.connect(_on_grid_cell_chosen)
			grid_view.cell_hovered.connect(_on_grid_cell_hovered)
			_field_row.add_child(grid_view)
		grid_view.configure(
			_state, field_action, field_target, _pending_cell, field_move_mode,
			_public_field_preview(field_action), _selected_secondary_cell, _selected_target_cell,
			_deployment_projection(),
		)
		if grid_view.has_method("set_pair_context_action"):
			grid_view.call("set_pair_context_action", _active_pair_context_action())
		return
	_clear(_field_row)
	var zones: Array = _state.get("zones", [])
	for zone_index in zones.size():
		var zone: Dictionary = zones[zone_index]
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(180, 300)
		var zone_color: Color = zone.get("color", Color("384052"))
		card.add_theme_stylebox_override("panel", _panel_style(zone_color.darkened(0.35), zone_color.lightened(0.18)))
		var margin := MarginContainer.new()
		for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
			margin.add_theme_constant_override(side, 10)
		card.add_child(margin)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 7)
		margin.add_child(column)
		var name := Label.new()
		name.text = str(zone.get("name", "Область"))
		name.add_theme_font_size_override("font_size", 17)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(name)
		var rule := Label.new()
		rule.text = str(zone.get("subtitle", ""))
		rule.modulate = Color("9ed9ea") if "wet" in zone.get("tags", []) else COLOR_MUTED
		rule.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(rule)
		var separator := HSeparator.new()
		column.add_child(separator)
		for raw_id in _state.get("units", {}):
			var unit_id := str(raw_id)
			var unit := Combat.unit_definition(_state, unit_id)
			if int(unit.get("zone", -1)) != zone_index:
				continue
			column.add_child(_build_unit_button(unit_id, unit))
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(spacer)
		_field_row.add_child(card)


func _deployment_projection() -> Dictionary:
	return {
		"active": _deployment_editing,
		"prebattleActive": _deployment_active,
		"allowedCells": _deployment_allowed_cells,
		"placement": _deployment_placement,
		"selectedHeroId": _deployment_selected_hero_id,
		"hoverCell": _hover_cell,
	}


func _public_field_preview(field_action: String) -> Dictionary:
	# Cell/state deltas in the internal preview depend on the hidden hit result.
	# Sending them to either field projection would reveal that result visually.
	var walking := _moving_on_field()
	var result := {"intentMode": "move" if walking else "neutral"}
	var intent_action := "__move" if walking else _selected_action
	var owns_intent: bool = not intent_action.is_empty() \
		and _action_plan.get("requestedActionId") == intent_action \
		and _action_plan.get("actorId") == Combat.current_unit_id(_state) \
		and _action_plan.get("stateHash") == _plan_context(intent_action).get("stateHash")
	if walking:
		var movement := _plan_context("__move")
		result["movementCells"] = movement.movementCells
		result["iceMoveCells"] = movement.iceMoveCells
		result["fieldWalk"] = _uses_field_dock()
	if _manual_move_selected and not _deployment_active:
		var movement_field: Dictionary = _plan_context("__move").movementField
		var path := Grid.movement_path(_state, Combat.current_unit_id(_state), _pending_cell, movement_field)
		if path.size() > 1:
			result["stagedMovementPath"] = path
			result["ghostCell"] = _pending_cell
	var projection_action := field_action if field_action == _selected_action else ""
	var selection := _selection_state()
	var action := Combat.command_definition(selection, projection_action)
	var mobility := Combat.action_moves_actor(action)
	var targets_cells := Combat.aims_at_cells(action)
	if not projection_action.is_empty():
		result["intentMode"] = "mobility" if mobility else "aim"
		var context := _plan_context(field_action)
		var direct_cells: Array[Vector2i] = []
		if targets_cells:
			direct_cells = Combat.valid_target_cells(selection, projection_action)
		result["directTargetCells"] = direct_cells
		result["castCells"] = direct_cells if mobility else context.get("castCells", [])
		if owns_intent and field_action == intent_action:
			for key in ["applicationCell", "effectCell", "footprint", "elementalIntent", "ok", "reason", "commitRule"]:
				if _action_plan.has(key):
					result[key] = _action_plan[key]
	if owns_intent and _current_preview.get("requestedActionId") == intent_action:
		for key in [
			"requestedActionId", "approachTargetId", "approachTargetCell",
			"approachAttackPosition", "approachWillExecute", "approachFallbackDefend",
		]:
			if _current_preview.has(key):
				result[key] = _current_preview[key]
		var path: Array = _current_preview.get("approachPath", [])
		if not walking and _action_plan.get("willExecute", false):
			result["ghostCell"] = _action_plan.get("executionCell", result.get("ghostCell", Combat.INVALID_CELL))
			result["ghostAim"] = _action_plan.get("effectCell", Combat.INVALID_CELL)
		if mobility and _action_plan.get("ok", false):
			result["specialDestination"] = _action_plan.destination
		elif path.size() > 1 and (walking or not _manual_move_selected):
			result["approachPath"] = path
			result["approachDestination"] = _current_preview.get("approachDestination", Combat.INVALID_CELL)
	result["pickUnits"] = _targets_unit()
	result["hybridAim"] = result.pickUnits and targets_cells
	if targets_cells:
		result["validTargetCells"] = _action_target_cells(field_action)
	if not projection_action.is_empty() and action.get("target") != "cell" and action.get("target") != "self":
		result["validTargetIds"] = _action_target_ids(field_action)
	if not result.has("validTargetIds"):
		result["validTargetIds"] = []
	if not result.has("validTargetCells"):
		result["validTargetCells"] = []
	result["secondaryCells"] = []
	if str(action.get("effect", "")) == "lift_throw" and not _lifted_target_id.is_empty():
		var context := _plan_context(field_action)
		if not context.has("secondaryCells"):
			context["secondaryCells"] = Grid.approach_secondary_cells(_state, field_action, _lifted_target_id, _pending_cell)
		result["secondaryCells"] = context["secondaryCells"]

	return result


func _approach_intent_copy(preview: Dictionary) -> String:
	if not preview.has("approachDestination"):
		return ""
	var destination: Vector2i = preview.get("approachDestination", Combat.INVALID_CELL)
	if destination == Combat.INVALID_CELL:
		return ""
	var labels := PackedStringArray()
	for raw_cell in preview.get("approachPath", []):
		if raw_cell is Vector2i:
			labels.append(Grid.cell_label(raw_cell))
	var route_copy := "Маршрут: %s" % " → ".join(labels) if labels.size() > 1 else "С места"
	var costs := "Движение %d / %d" % [int(_action_plan.get("movementCost", 0)), int(_action_plan.get("moveBudget", 0))]
	var mp := int(_action_plan.get("mpCost", 0))
	if mp > 0:
		costs += " · %d MP" % mp
	if int(_action_plan.get("itemCost", 0)) > 0:
		costs += " · 1 предмет"
	if bool(preview.get("approachFallbackDefend", false)):
		return "%s\nОстановка: %s · ◆ ЗАЩИТА\nВыбранная команда не достанет цель и не расходует ресурсы." % [
			route_copy, Grid.cell_label(destination),
		]
	var requested_action := str(preview.get("requestedActionId", preview.get("actionId", "")))
	if requested_action == "__move":
		var ice_copy := " · скольжение по льду" if Terrain.path_slides(_state, preview.get("approachPath", [])) else ""
		return "%s\nОстановка: %s%s\n%s" % [route_copy, Grid.cell_label(destination), ice_copy, costs]
	var action := Combat.command_definition(_state, requested_action)
	var copy := ""
	if Combat.action_moves_actor(action):
		var from: Vector2i = preview.get("approachAttackPosition", _pending_cell)
		copy = "Особое перемещение · %s → %s · %d MP" % [Grid.cell_label(from), Grid.cell_label(destination), mp]
		if _manual_move_selected:
			copy = _staged_position_copy() + "\n" + copy
	elif _manual_move_selected:
		copy = _staged_position_copy()
		if mp > 0:
			copy += " · %d MP" % mp
	elif labels.size() > 1:
		copy = "Предложенный подход · %s\nПозиция действия: %s · %s" % [" → ".join(labels), Grid.cell_label(destination), costs]
	elif mp > 0:
		copy = "С места · %d MP" % mp
	var elemental: Dictionary = _action_plan.get("elementalIntent", {})
	var reaction_labels: PackedStringArray = elemental.get("labels", PackedStringArray())
	if not reaction_labels.is_empty():
		var prefix := "При попадании: " if _action_plan.get("aimMode") == "unit" and preview.get("hostile", false) else "Воздействие: "
		copy += "\n" + prefix + " · ".join(reaction_labels)
		var names := PackedStringArray()
		for id in elemental.get("targets", []):
			names.append(str(Combat.unit_definition(_state, id).get("name", id)))
		if not names.is_empty(): copy += "\nМожет затронуть: " + ", ".join(names)
	return copy


func _staged_position_copy() -> String:
	var movement: Dictionary = _plan_context("__move").movementField
	var spent := int(movement.get("costs", {}).get(_pending_cell, 0))
	return "Позиция запланирована · %s · %d MOVE" % [Grid.cell_label(_pending_cell), spent]


func _on_external_field_gui_input(event: InputEvent, surface: Control) -> void:
	if not is_instance_valid(_external_3d_world):
		return
	if bool(_external_3d_world.call("handle_camera_input", event)):
		surface.accept_event()
		return
	if _action_presenting():
		return
	if event is InputEventMouseMotion:
		_inspect_unit_at(event.global_position)
		_preview_target_at(event.global_position)
		return
	if not (event is InputEventMouseButton):
		return
	if event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
		return
	if _field_walk_active() and _radial_has_focus():
		_focus_walk_field()
		_refresh_compass_context()
	if bool(_external_3d_world.call("choose_cell_at", event.global_position)):
		surface.accept_event()


func _inspect_unit_at(screen_position: Vector2) -> void:
	if _external_3d_world == null:
		_set_inspected_enemy("")
		return
	var pick: Dictionary = _external_3d_world.call("target_at", screen_position, true)
	var unit_id := str(pick.get("unitId", ""))
	var unit := Combat.unit_definition(_state, unit_id)
	if unit.is_empty() or str(unit.get("team", "")) != "enemy":
		unit_id = ""
	_set_inspected_enemy(unit_id)


func _set_inspected_enemy(unit_id: String) -> void:
	if unit_id == _hovered_unit_id:
		return
	_hovered_unit_id = unit_id
	_refresh_enemy_info()


func _clear_inspected_enemy(unit_id: String) -> void:
	if unit_id == _hovered_unit_id:
		_set_inspected_enemy("")


func _preview_target_at(screen_position: Vector2) -> void:
	if _external_3d_world != null:
		_external_3d_world.call("hover_cell_at", screen_position)


func _plan_context(action_id: String) -> Dictionary:
	if not _plan_contexts.has(action_id):
		_plan_contexts[action_id] = Grid.action_plan_context(_state, action_id, _pending_cell, _manual_move_selected)
	return _plan_contexts[action_id]


func _rebuild_action_plan() -> void:
	if not _locked_lift_plan.is_empty() and _locked_lift_plan.get("stateHash") != hash(_state):
		_current_preview = {"ok": false, "error": "Состояние боя изменилось. Отмените подъём и выберите действие заново."}
		_action_plan = {"ok": false, "reason": _current_preview.error}
		return
	var cell := _selected_target_cell
	if not _selected_target.is_empty():
		cell = Combat.unit_definition(_selection_state(), _selected_target).get("cell", Combat.INVALID_CELL)
	var destination := _pending_cell
	var context := _plan_context(_selected_action)
	if not _locked_lift_plan.is_empty():
		cell = _locked_lift_plan.applicationCell
		destination = _locked_lift_plan.destination
		context = {
			"stateHash": hash(_state), "actionId": _selected_action, "destination": destination, "fixedDestination": true,
			"eligibleIds": [_locked_lift_plan.occupantId], "eligibleCells": [],
		}
	var has_ground_target := _selected_target.is_empty() and cell in _action_target_cells(_selected_action)
	_action_plan = Grid.action_plan(
		_state, _selected_action, cell, destination, _selected_secondary_cell,
		"hold" if _lift_choice.is_empty() else _lift_choice, context, _selected_target, "cell" if has_ground_target else "",
	)
	_current_preview = _action_plan.get("resolved", {})
	if _current_preview.is_empty():
		_current_preview = {"ok": false, "error": _action_plan.get("reason", ""), "summary": _action_plan.get("reason", "")}


func _on_grid_cell_hovered(cell: Vector2i, unit_id: String = "") -> void:
	if _action_presenting():
		return
	if _deployment_editing:
		if _deployment_selecting_cell and cell != _hover_cell:
			_hover_cell = cell
			_update_deployment_cursor_projection(cell)
		return
	if _deployment_active:
		return
	var walking := _moving_on_field()
	if (not walking and (not _radial_targeting or _selected_action.is_empty())):
		return
	if _self_area(Combat.command_definition(_state, _selected_action)):
		return
	var occupant := ""
	if _targets_unit():
		occupant = unit_id if not unit_id.is_empty() else Grid.action_occupant_id(_state, _selected_action, cell)
		if Combat.aims_at_cells(Combat.command_definition(_state, _selected_action)) and (unit_id.is_empty() or occupant not in _action_target_ids(_selected_action)) and cell in _action_target_cells(_selected_action):
			occupant = ""
	if not occupant.is_empty() and occupant == Combat.current_unit_id(_state):
		cell = Combat.unit_definition(_selection_state(), occupant).get("cell", cell)
	if cell == _hover_cell and occupant == _selected_target:
		return
	_hover_cell = cell
	if walking:
		_action_plan = Grid.action_plan(_state, "__move", cell, _pending_cell, Combat.INVALID_CELL, "hold", _plan_context("__move"))
		_current_preview = _action_plan.get("resolved", {})
		_preview_label.text = _approach_intent_copy(_current_preview) + str(_action_plan.get("reason", ""))
		_target_hint.text = _preview_label.text
		_update_hover_projection(_public_field_preview("__move"))
		_refresh_trial_context()
		_refresh_compass_context()
		return
	if _lift_choice == "throw" and not _lifted_target_id.is_empty():
		_selected_secondary_cell = cell
	else:
		_selected_target_cell = cell
		_selected_target = occupant
	_rebuild_action_plan()
	_preview_label.text = Combat.describe_intent(_state, _selected_action, _selected_target,
		_action_plan.get("destination", _pending_cell), _selection_state(), _selected_target_cell, _current_preview)
	_preview_label.text += "\n" + _approach_intent_copy(_current_preview)
	if not bool(_action_plan.get("ok", false)):
		_preview_label.text += "\n" + str(_action_plan.get("reason", ""))
	var center: Vector2i = _action_plan.get("effectCell", cell)
	_target_hint.text = "Клетка применения: %s\n%s" % [Grid.cell_label(center) if Grid.is_inside(_state, center) else "—", _approach_intent_copy(_current_preview)]
	if not bool(_action_plan.get("ok", false)):
		_target_hint.text += "\n" + str(_action_plan.get("reason", ""))
	_refresh_predicted_timeline()
	_refresh_ability_info()
	_update_hover_projection(_public_field_preview(_selected_action))
	_refresh_trial_context()


func _update_deployment_cursor_projection(cell: Vector2i) -> void:
	if _external_3d_world != null and _external_3d_world.visible:
		if _external_3d_world.has_method("update_deployment_cursor"):
			_external_3d_world.call("update_deployment_cursor", cell)
		return
	if _field_row.get_child_count() == 1:
		var view := _field_row.get_child(0)
		if view.has_method("update_deployment_cursor"):
			view.call("update_deployment_cursor", cell)


func _update_hover_projection(projection: Dictionary) -> void:
	if _external_3d_world != null and _external_3d_world.visible:
		_external_3d_world.call("update_action_preview", projection, _selected_target, _selected_target_cell, _selected_secondary_cell)
	elif _field_row.get_child_count() == 1:
		var view := _field_row.get_child(0)
		if view.has_method("update_action_preview"):
			view.call("update_action_preview", projection, _selected_target, _selected_target_cell, _selected_secondary_cell)


func _build_unit_button(unit_id: String, unit: Dictionary) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, 72)
	var status_text := _status_text(unit)
	var valid_targets := _action_target_ids(_selected_action)
	button.text = "%s%s\nHP %d/%d · MP %d/%d%s" % [
		"▶ " if unit_id == _selected_target else "",
		str(unit.get("name", unit_id)),
		int(unit.get("hp", 0)), int(unit.get("maxHp", 0)),
		int(unit.get("mp", 0)), int(unit.get("maxMp", 0)),
		" · %s" % status_text if not status_text.is_empty() else "",
	]
	var team_color := _unit_color(unit)
	button.modulate = team_color if int(unit.get("hp", 0)) > 0 else Color(0.45, 0.45, 0.5, 0.65)
	button.disabled = (
		int(unit.get("hp", 0)) <= 0
		or not _radial_targeting
		or _selected_action.is_empty()
		or unit_id not in valid_targets
	)
	button.tooltip_text = "%s\nОбласть: %s\nСтатусы: %s" % [
		str(unit.get("name", unit_id)),
		Combat.zone_name(_state, int(unit.get("zone", -1))),
		status_text if not status_text.is_empty() else "нет",
	]
	button.pressed.connect(_select_target.bind(unit_id))
	if str(unit.get("team", "")) == "enemy":
		button.mouse_entered.connect(_set_inspected_enemy.bind(unit_id))
		button.mouse_exited.connect(_clear_inspected_enemy.bind(unit_id))
		button.focus_entered.connect(_set_inspected_enemy.bind(unit_id))
		button.focus_exited.connect(_clear_inspected_enemy.bind(unit_id))
	return button


func _refresh_enemy_info() -> void:
	if _enemy_info_panel == null or _enemy_info_label == null:
		return
	if _compass_visible():
		_enemy_info_panel.hide()
		_refresh_compass_inspector()
		return
	var unit := Combat.unit_definition(_state, _hovered_unit_id)
	if unit.is_empty() or str(unit.get("team", "")) != "enemy":
		_enemy_info_panel.visible = false
		_enemy_info_label.text = ""
		return
	var resistances := unit.get("resistances", {}) as Dictionary
	var status_resistances := unit.get("statusResistances", {}) as Dictionary
	var status_resistance_labels := _status_resistance_labels(status_resistances)
	var status_copy := _status_icon_text(unit)
	_enemy_info_label.text = (
		"[color=#f07883]ИЗУЧЕНИЕ ПРОТИВНИКА[/color]\n"
		+ "[b]%s[/b] · уровень %d\n" % [
			str(unit.get("name", _hovered_unit_id)), int(unit.get("level", 1)),
		]
		+ "%s\n" % str(unit.get("description", "Описание пока не задано."))
		+ "HP [b]%d/%d[/b] · MP %d/%d\n" % [
			int(unit.get("hp", 0)), int(unit.get("maxHp", 0)),
			int(unit.get("mp", 0)), int(unit.get("maxMp", 0)),
		]
		+ "Тип: %s · размер: %s\n" % [
			str(unit.get("creatureTypeLabel", "Иное")), str(unit.get("sizeLabel", "?")),
		]
		+ "\n[color=#ffc85a]СТИХИИ[/color]\n"
		+ "Огонь: %s · Вода: %s\n" % [
			_resistance_copy(int(resistances.get("fire", 0))),
			_resistance_copy(int(resistances.get("water", 0))),
		]
		+ "Холод: %s · Молния: %s\n" % [
			_resistance_copy(int(resistances.get("cold", 0))),
			_resistance_copy(int(resistances.get("lightning", 0))),
		]
		+ "Воздух: %s · Земля: %s\n" % [
			_resistance_copy(int(resistances.get("air", 0))),
			_resistance_copy(int(resistances.get("earth", 0))),
		]
		+ "\n[color=#ffc85a]ЭФФЕКТЫ[/color]\n"
		+ (" · ".join(status_resistance_labels) + "\n" if not status_resistance_labels.is_empty() else "")
		+ "Стойкость к толчку: %s\n" % _push_resistance_copy(
			int(unit.get("pushResistance", 0))
		)
		+ "Активно: %s" % (status_copy if not status_copy.is_empty() else "—")
	)
	_enemy_info_panel.visible = true


func _resistance_copy(value: int) -> String:
	if value >= 100:
		return "иммунитет"
	if value > 0:
		return "сопр. %d%%" % value
	if value < 0:
		return "слабость %d%%" % absi(value)
	return "обычно"


func _status_resistance_copy(value: int) -> String:
	if value == -1:
		return "иммунитет"
	if value <= 0:
		return "обычно"
	return "сокр. на %d %s" % [value, "ход" if value == 1 else "хода"]


func _status_resistance_labels(resistances: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var ids: Array = resistances.keys()
	ids.sort()
	for id in ids:
		var value := int(resistances[id])
		if value != 0:
			lines.append("%s · %s" % [Combat.status_name(str(id)), _status_resistance_copy(value)])
	return lines


func _push_resistance_copy(value: int) -> String:
	if value <= 0:
		return "нет"
	return "%d · блокирует силу ≤ %d" % [value, value]


func _status_icon_text(unit: Dictionary) -> String:
	var entries: Array[String] = []
	for raw_status in unit.get("statuses", {}):
		var raw: Variant = unit.get("statuses", {}).get(raw_status, 0)
		var duration := Combat.StatusRules.remaining(raw)
		if duration <= 0:
			continue
		var definition := Combat.status_definition(str(raw_status))
		entries.append("%s %s %s" % [
			str(definition.get("icon", "●")), str(definition.get("name", raw_status)), Combat.StatusRules.timer_text(raw),
		])
	return " · ".join(entries)


func _refresh_ability_info() -> void:
	if _ability_info_panel == null or _ability_info_label == null:
		return
	var actor := Combat.unit_definition(_state, Combat.current_unit_id(_state))
	_ability_info_panel.visible = (
		not _trial_visible() and not _compass_visible() and Combat.outcome(_state) == "active" and str(actor.get("team", "")) == "hero"
	)
	if not _ability_info_panel.visible:
		return
	if not _selected_action.is_empty():
		_show_radial_entry_help({"id": _selected_action})
		return
	if not _browsed_command_id.is_empty():
		_show_radial_entry_help({"id": _browsed_command_id})
		return
	if _radial_page == "skill":
		_show_radial_entry_help({"id": "__skills"})
		return
	if _radial_page == "magic":
		_show_radial_entry_help({"id": "__magic"})
		return
	if _radial_page == "item":
		_show_radial_entry_help({"id": "__items"})
		return
	_ability_info_label.text = (
		"[color=#ffc85a]КОМАНДЫ[/color]\n"
		+ "Выберите движение, обычное действие, Умения, Магию или Предметы. "
		+ "Наведение или фокус только показывают описание, условия, дальность и допустимые цели. "
		+ "Подтвердите команду, чтобы перейти к выбору цели."
	)


func _show_radial_entry_help(entry: Dictionary) -> void:
	if _ability_info_label == null:
		return
	var entry_id := str(entry.get("id", ""))
	match entry_id:
		"__move":
			_ability_info_label.text = "[color=#65cfe1]ДВИЖЕНИЕ[/color]\nНаведите на клетку, чтобы увидеть маршрут и остановку."
			if _state.has("fieldGeometry"):
				_ability_info_label.text += "\nШтриховка — клетка закрыта. Оранжевая линия — через край нельзя пройти."
		"__skills":
			_ability_info_label.text = "[color=#ffc85a]УМЕНИЯ[/color]\nФизические, парные и позиционные приёмы. Они опираются на размер, вес, союзников и состояние цели."
		"__magic":
			_ability_info_label.text = "[color=#ffc85a]МАГИЯ[/color]\nСтихийные действия расходуют личную MP и взаимодействуют со статусами и поверхностью поля."
		"__items":
			_ability_info_label.text = "[color=#79d8a3]ПРЕДМЕТЫ[/color]\nРасходуются из общей сумки. Применение детерминировано, занимает полное действие и не списывается до выбора допустимой цели."
		"__back":
			_ability_info_label.text = "[color=#91a0b8]НАЗАД[/color]\nВернуться к основным командам."
		"__lift_finish_throw":
			_ability_info_label.text = "[color=#ffc85a]БРОСИТЬ[/color]\nВыберите клетку приземления. Дальность и допустимые клетки будут показаны на поле."
		"__lift_finish_lower":
			_ability_info_label.text = "[color=#65cfe1]ОПУСТИТЬ[/color]\nВернуть поднятую цель на исходную соседнюю клетку и завершить действие."
		"__lift_finish_hold":
			_ability_info_label.text = "[color=#ad8cff]УДЕРЖИВАТЬ И ЗАЩИЩАТЬСЯ[/color]\nОставить цель над носителем и завершить его ход в Защите."
		_:
			var phase_copy := (
				"[color=#65cfe1]КОМАНДА ПОДТВЕРЖДЕНА · выберите цель · Esc/B — назад к списку[/color]"
				if entry_id == _selected_action and _radial_targeting
				else "[color=#91a0b8]ПРОСМОТР · подтвердите команду, чтобы выбирать цель[/color]"
			)
			var selected := entry_id == _selected_action
			var planned_cell: Vector2i = _action_plan.get("destination", _pending_cell) if selected else _pending_cell
			_ability_info_label.text = "[b]%s[/b]\n%s" % [Combat.describe_intent(
				_state, entry_id, _selected_target, planned_cell, _selection_state(),
				_selected_target_cell, _current_preview if selected else {},
			), phase_copy]


func _browse_radial_entry(entry: Dictionary) -> void:
	var entry_id := str(entry.get("id", ""))
	if entry_id.is_empty():
		return
	if entry_id.begins_with("__lift_finish_"):
		_show_radial_entry_help(entry)
		return
	if _browsed_command_id != entry_id:
		_compass_details = false
	_browsed_command_id = entry_id
	if _compass_visible() and entry_id.begins_with("__"):
		var refusal := str(entry.get("reason", ""))
		if not refusal.is_empty():
			_compass.notify(refusal)
	_sync_browsed_button_states()
	_show_radial_entry_help(entry)
	_refresh_trial_context()


func _refresh_trial_context() -> void:
	if _compass_visible():
		_refresh_compass_context()
	if _hud_trial_context == null:
		return
	_hud_trial_context.visible = _trial_visible() and not _deployment_active and Combat.outcome(_state) == "active"
	if not _hud_trial_context.visible:
		return
	var actor := Combat.unit_definition(_state, Combat.current_unit_id(_state))
	var vitals := "HP %d/%d  ·  MP %d/%d" % [actor.get("hp", 0), actor.get("maxHp", 0), actor.get("mp", 0), actor.get("maxMp", 0)]
	var phase := "Выбери действие"
	var plan := ""
	var detail := ""
	var invalid := false
	if _manual_move_selected:
		var origin: Vector2i = actor.get("cell", Combat.INVALID_CELL)
		var movement: Dictionary = _plan_context("__move").movementField
		plan = "План MOVE · %s → %s · %d" % [
			Grid.cell_label(origin), Grid.cell_label(_pending_cell), int(movement.costs.get(_pending_cell, 0))]
		plan += " · применится с действием"
	if _moving_on_field():
		phase = "Движение · выбери остановку"
		if Grid.is_inside(_state, _hover_cell):
			invalid = not _action_plan.get("ok", false)
			detail = str(_action_plan.get("reason", "")) if invalid else "Остановка %s · %d MOVE" % [
				Grid.cell_label(_action_plan.destination), _action_plan.movementCost]
	elif not _selected_action.is_empty():
		var selection := _selection_state()
		var action := Combat.command_definition(selection, _selected_action)
		phase = str(_radial_action_entry(_selected_action, "").label)
		var target := str(Combat.unit_definition(_state, _selected_target).get("name", ""))
		var center: Vector2i = _action_plan.get("applicationCell", Combat.INVALID_CELL)
		if _lift_finish_menu_active():
			detail = "Подъём запланирован · выбери, чем закончить действие."
		elif Grid.is_inside(_state, center) and (Grid.is_inside(_state, _hover_cell) or _self_area(action)):
			invalid = not _action_plan.get("ok", false)
			if invalid:
				detail = str(_action_plan.get("reason", "Цель недоступна"))
			elif _action_plan.get("fallbackDefend", false):
				detail = "Цель вне досягаемости. Подход закончится Защитой."
			elif Combat.action_moves_actor(action):
				var launch: Vector2i = _current_preview.get("approachAttackPosition", actor.cell)
				detail = "Старт %s → посадка %s" % [Grid.cell_label(launch), Grid.cell_label(_action_plan.destination)]
			else:
				detail = "Цель · " + (target if not target.is_empty() else Grid.cell_label(center))
				if not _manual_move_selected and _action_plan.get("movementPath", []).size() > 1:
					detail += " · подход к " + Grid.cell_label(_action_plan.destination)
				var effects: PackedStringArray = _action_plan.get("elementalIntent", {}).get("labels", PackedStringArray())
				if not effects.is_empty():
					detail += "\n" + " · ".join(effects)
		else:
			var choices := PackedStringArray()
			if Combat.aims_at_cells(action):
				choices.append("клеток %d" % _action_target_cells(_selected_action).size())
			if _targets_unit():
				choices.append("бойцов %d" % _action_target_ids(_selected_action).size())
			detail = "Выбери цель на поле"
			if not choices.is_empty():
				detail += " · " + " · ".join(choices)
	elif not _browsed_command_id.is_empty() and not _browsed_command_id.begins_with("__"):
		phase = str(_radial_action_entry(_browsed_command_id, "").label)
		detail = _command_availability_copy(_browsed_command_id, _selection_state())
		invalid = not detail.is_empty()
		if not invalid:
			detail = str(Combat.command_definition(_selection_state(), _browsed_command_id).get("hint", ""))
	else:
		match _radial_page:
			"skill": phase = "Умения"
			"magic": phase = "Магия"
			"item": phase = "Предметы"
	if str(actor.get("team", "")) != "hero":
		phase = "Противник выбирает действие"
	_hud_trial_context.present("Ход · " + str(actor.get("name", "")), vitals, phase, plan, detail, invalid)
	_fit_trial_context(get_viewport_rect().size)


func _focus_and_browse_entry(button: Button, entry: Dictionary) -> void:
	if not _compass_visible() and not _field_walk_active() and button != null and not button.disabled:
		button.grab_focus()
	_browse_radial_entry(entry)


func _sync_browsed_button_states() -> void:
	for container in [_radial_menu, _command_drawer_list, _action_list]:
		if container == null:
			continue
		for child in container.get_children():
			var button := child as Button
			if button == null or not button.has_meta("combat_command_id"):
				continue
			var command_id := str(button.get_meta("combat_command_id"))
			button.button_pressed = (
				command_id == _selected_action
				or (_compass_visible() and command_id == "__skills" and _radial_page == "compass")
				or (_selected_action.is_empty() and command_id == _browsed_command_id)
			)


func _active_pair_context_action() -> String:
	if _selected_action.is_empty() or _move_mode:
		return ""
	var selected := Combat.command_definition(_selection_state(), _selected_action)
	return _selected_action if not str(selected.get("partnerId", "")).is_empty() else ""


func _sync_pair_context_visual() -> void:
	if (
		_external_3d_world != null
		and _is_grid_mode()
		and _field_view_mode == "3d"
		and _external_3d_world.has_method("set_pair_context_action")
	):
		_external_3d_world.call("set_pair_context_action", _active_pair_context_action())


func _refresh_commands() -> void:
	_clear(_action_list)
	_lift_choice_row.visible = false
	var outcome := Combat.outcome(_state)
	var radial_mode := _is_grid_mode() and _field_view_mode == "3d"
	_action_list.visible = not radial_mode
	_preview_caption.visible = not radial_mode
	_preview_label.visible = not radial_mode
	_outcome_label.text = {
		"active": "Лаборатория активна",
		"victory": "ПОБЕДА · реакции проверены",
		"defeat": "ПОРАЖЕНИЕ · R для повтора",
	}.get(outcome, outcome)
	_outcome_label.modulate = COLOR_MUTED if outcome == "active" else COLOR_ACCENT
	# The old header button could leave the viewport when a long encounter title
	# expanded the row. Outcome navigation now lives in the centered result layer.
	_return_button.visible = false
	if outcome != "active":
		_movement_row.visible = false
		_turn_label.text = "Encounter завершён"
		_target_hint.text = "Выберите продолжение в окне результата."
		_preview_label.text = "[center]Нет следующего действия.[/center]"
		_predicted_label.text = ""
		_confirm_button.disabled = true
		return
	var actor_id := Combat.current_unit_id(_state)
	var actor := Combat.unit_definition(_state, actor_id)
	_movement_row.visible = (
		_is_grid_mode() and not radial_mode and str(actor.get("team", "")) == "hero"
		and Combat.held_target_id(_state, actor_id).is_empty()
	)
	if _movement_row.visible:
		_move_button.button_pressed = _moving_on_field()
		_move_button.text = "Выберите клетку…" if _moving_on_field() else "Перемещение по клеткам · M"
		var origin: Vector2i = actor.get("cell", Vector2i.ZERO)
		_cancel_move_button.visible = _pending_cell != origin
	_turn_label.text = "Ход: %s" % str(actor.get("name", "?"))
	_turn_label.modulate = COLOR_HERO if str(actor.get("team", "")) == "hero" else COLOR_ENEMY
	if str(actor.get("team", "")) != "hero":
		_target_hint.text = "Враг выбирает deterministic действие…"
		_preview_label.text = "[center]Ход противника рассчитывается тем же resolver.[/center]"
		_predicted_label.text = ""
		_confirm_button.disabled = true
		return
	var selection_state := _selection_state()
	var commands := Combat.command_ids_for_current_actor(selection_state)
	for index in commands.size():
		var action_id := commands[index]
		var action := Combat.command_definition(selection_state, action_id)
		var button := Button.new()
		button.name = "CombatAction_%s" % action_id
		button.set_meta("combat_command_id", action_id)
		button.toggle_mode = true
		button.button_pressed = (
			action_id == _selected_action
			or (_selected_action.is_empty() and action_id == _browsed_command_id)
		)
		var shortcut := "G" if action_id == "defend" else str(index + 1)
		var mp_copy := " · MP %d" % int(action.get("mpCost", 0)) if int(action.get("mpCost", 0)) > 0 else ""
		if not str(action.get("partnerId", "")).is_empty():
			mp_copy = " · MP %d+%d" % [
				int(action.get("mpCost", 0)), int(action.get("partnerMpCost", 0)),
			]
		if Combat.is_item_command(action_id):
			mp_copy = " · ×%d" % int((_state.get("inventory", {}) as Dictionary).get(
				Combat.item_id_from_command(action_id), 0
			))
		button.text = "%s. %s%s\n%s" % [
			shortcut,
			str(action.get("name", action_id)),
			mp_copy,
			str(action.get("hint", "")),
		]
		button.icon = _command_icon(action)
		button.expand_icon = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 54)
		button.disabled = not _can_open_action_targeting(action_id)
		button.modulate = _action_color(action)
		button.pressed.connect(_select_action.bind(action_id))
		button.mouse_entered.connect(_focus_and_browse_entry.bind(button, {"id": action_id}))
		button.focus_entered.connect(_browse_radial_entry.bind({"id": action_id}))
		_action_list.add_child(button)
	if _selected_action.is_empty():
		_target_hint.text = "Выбери остановку." if _moving_on_field() else "Выбери действие."
	else:
		_target_hint.text = "Цель: %s" % [
			(
				Grid.cell_label(_selected_target_cell)
				if _selected_target_cell != Combat.INVALID_CELL
				else "выберите клетку на поле"
			)
			if str(Combat.command_definition(selection_state, _selected_action).get("target", "")) == "cell"
			else (
				str(Combat.unit_definition(_state, _selected_target).get("name", "выберите на поле"))
				if not _selected_target.is_empty() else "выберите на поле"
			),
		]
		if str(Combat.command_definition(selection_state, _selected_action).get("effect", "")) == "lift_throw":
			_target_hint.text += (
				" · выберите: бросить сейчас или оставить поднятой"
				if _lift_choice.is_empty() and not _selected_target.is_empty()
				else (
				" · приземление: %s" % Grid.cell_label(_selected_secondary_cell)
				if _selected_secondary_cell != Combat.INVALID_CELL
				else " · затем выберите клетку приземления"
				)
			)
		if _radial_targeting:
			_target_hint.text += " · Esc/B — назад к списку"
		if _self_area(Combat.command_definition(selection_state, _selected_action)):
			_target_hint.text = "Область вокруг себя · нажми Enter или выбери свою клетку."
	if _manual_move_selected:
		_target_hint.text = _staged_position_copy() + "\n" + _target_hint.text
	if _selected_action.is_empty():
		_current_preview = {
			"ok": false,
			"summary": "Выбери клетку на поле или команду." if _uses_field_dock() else "Выбери клетку движения через M.",
		}
	else:
		if _is_grid_mode():
			_rebuild_action_plan()
		else:
			_current_preview = Combat.preview(_state, _selected_action, _selected_target)

	# The three completion choices live in the character-centred radial menu.
	# Keep the legacy row hidden so the same decision is never shown twice.
	_lift_choice_row.visible = false
	_preview_label.text = "[b]%s[/b]" % (
		Combat.describe_intent(
			_state, _selected_action, _selected_target, _action_plan.get("destination", _pending_cell),
			_selection_state(), _selected_target_cell, _current_preview,
		)
		if not _selected_action.is_empty()
		else "Выберите действие и цель."
	)
	var approach_copy := _approach_intent_copy(_current_preview)
	if not approach_copy.is_empty():
		_preview_label.text += "\n\n%s" % approach_copy
		_target_hint.text += " · %s" % approach_copy.replace("\n", " · ")
	_refresh_predicted_timeline()
	_predicted_label.visible = _lifted_target_id.is_empty()
	if not _lifted_target_id.is_empty() and _lift_choice.is_empty():
		_target_hint.text = "Подъём: %s · остановка %s\nВыберите завершение. Esc — отмена." % [
			str(Combat.unit_definition(_state, _lifted_target_id).get("name", _lifted_target_id)),
			Grid.cell_label(_action_plan.get("destination", _pending_cell)),
		]
	_confirm_button.disabled = true


func _refresh_predicted_timeline() -> void:
	var timeline_action := _planned_timeline_action()
	var predicted := Combat.timeline(_state, 6, timeline_action, _action_plan.get("waitingInitiative", {}) if not timeline_action.is_empty() else {},
		_action_plan.get("timing", {}) if not timeline_action.is_empty() else {})
	var names: Array[String] = []
	for entry in predicted:
		var name := str(Combat.unit_definition(_state, str(entry.get("unitId", ""))).get("name", "?"))
		names.append(str(entry.get("preparedName", name)))
	var heading := "Текущая очередь" if timeline_action.is_empty() else "После действия"
	_predicted_label.text = "%s: %s" % [heading, "  →  ".join(names)]
	if _compass != null and _compass.visible:
		_refresh_compass_queue(Combat.current_unit_id(_state))


func _planned_timeline_action() -> String:
	if not _current_preview.get("ok", false):
		return ""
	return str(_current_preview.get("actionId", ""))


func _refresh_radial_actions() -> void:
	if _radial_menu == null:
		return
	var lift_finish_menu := _lift_finish_menu_active()
	var focus_owner := get_viewport().gui_get_focus_owner()
	var preserve_radial_focus := (
		focus_owner != null and _radial_menu.is_ancestor_of(focus_owner)
	)
	var preserve_drawer_focus := (
		focus_owner != null
		and _command_drawer != null
		and _command_drawer.is_ancestor_of(focus_owner)
	)
	for child in _radial_menu.get_children():
		if child != _radial_ring and child != _radial_confirm and child != _compass_rose:
			_radial_menu.remove_child(child)
			child.queue_free()
	var outcome := Combat.outcome(_state)
	if (
		outcome != "active"
		or _deployment_active
		or not _is_grid_mode()
		or _field_view_mode != "3d"
		or (_radial_targeting and not lift_finish_menu)
		or (not _lifted_target_id.is_empty() and not lift_finish_menu)
	):
		_radial_menu.visible = false
		if _command_drawer != null:
			_command_drawer.visible = false
		return
	var actor_id := Combat.current_unit_id(_state)
	var actor := Combat.unit_definition(_state, actor_id)
	if str(actor.get("team", "")) != "hero":
		_radial_menu.visible = false
		if _command_drawer != null:
			_command_drawer.visible = false
		return
	if actor_id != _radial_actor_id:
		_radial_actor_id = actor_id
		_radial_page = "root"
	var compass := _compass_visible()
	var trial_drawer := (_trial_visible() or compass) and _radial_page != "root" and not lift_finish_menu
	_radial_menu.visible = not trial_drawer
	_radial_ring.visible = not _uses_field_dock() and not compass
	_compass_rose.visible = compass and not lift_finish_menu
	var entries := _lift_finish_entries() if lift_finish_menu else (_compass_entries(actor) if compass else _radial_entries(actor))
	var radius := 137.0 if entries.size() > 4 else 122.0
	for index in entries.size():
		var entry: Dictionary = entries[index]
		var angle := -PI * 0.5 + TAU * float(index) / float(entries.size())
		var entry_id := str(entry.get("id", ""))
		if compass:
			_build_compass_entry(entry)
			continue
		var button := Button.new()
		button.name = "CombatRadial_%s" % entry_id.trim_prefix("__").replace(":", "_")
		button.set_meta("combat_command_id", entry_id)
		var button_size := Vector2(132, 64) if lift_finish_menu else Vector2(108, 50)
		button.position = Vector2(180, 180) + Vector2.from_angle(angle) * radius - button_size * 0.5
		button.size = button_size
		var shortcut := str(entry.get("shortcut", ""))
		var label := str(entry.get("label", ""))
		button.text = "%s  %s" % [shortcut, label] if _uses_field_dock() else "%s\n%s" % [shortcut, label]
		button.clip_text = _uses_field_dock()
		if lift_finish_menu:
			button.tooltip_text = str(entry.get("help", ""))
		if not entry_id.begins_with("__"):
			var action_definition := Combat.command_definition(_selection_state(), entry_id)
			var action_icon := _command_icon(action_definition)
			button.icon = action_icon
			button.expand_icon = true
			button.tooltip_text = "%s — %s\n%s" % [
				str(entry.get("shortcut", "")),
				str(action_definition.get("name", entry_id)),
				(
					"В сумке: %d" % int((_state.get("inventory", {}) as Dictionary).get(
						Combat.item_id_from_command(entry_id), 0
					))
					if Combat.is_item_command(entry_id)
					else "Стоимость: %d MP" % int(action_definition.get("mpCost", 0))
				),
			]
		button.add_theme_font_size_override("font_size", 13)
		if _trial_visible():
			button.add_theme_font_size_override("font_size", 16)
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT if _hud_trial == HudTrial.Layout.SIDE else HORIZONTAL_ALIGNMENT_CENTER
		button.toggle_mode = true
		button.button_pressed = (
			_move_mode if entry_id == "__move"
			else (
				_radial_page == "skill" if entry_id == "__skills"
				else (
					_radial_page == "magic" if entry_id == "__magic"
					else (
						_radial_page == "item" if entry_id == "__items"
						else (
							entry_id == _selected_action
							or (_selected_action.is_empty() and entry_id == _browsed_command_id)
						)
					)
				)
			)
		)
		var entry_color := _radial_entry_color(entry_id)
		button.add_theme_color_override("font_color", COLOR_TEXT)
		button.add_theme_color_override("font_hover_color", Color.WHITE)
		button.add_theme_stylebox_override("normal", _panel_style(Color(0.035, 0.055, 0.09, 0.94), Color(entry_color, 0.9)))
		button.add_theme_stylebox_override("hover", _panel_style(Color(entry_color.darkened(0.68), 0.98), entry_color))
		button.add_theme_stylebox_override("pressed", _panel_style(Color(entry_color.darkened(0.58), 1.0), entry_color.lightened(0.18)))
		if not entry_id.begins_with("__"):
			button.disabled = not _can_open_action_targeting(entry_id)
			if _trial_visible() and button.disabled:
				button.tooltip_text = _command_availability_copy(entry_id, _selection_state())
		button.pressed.connect(_activate_radial_entry.bind(entry))
		button.mouse_entered.connect(_focus_and_browse_entry.bind(button, entry))
		button.focus_entered.connect(_browse_radial_entry.bind(entry))
		_radial_menu.add_child(button)
	_radial_confirm.visible = false
	_radial_confirm.disabled = true
	_refresh_command_drawer(actor)
	_position_radial_menu()
	if preserve_drawer_focus and _radial_page != "root":
		call_deferred("_focus_first_command_button")
	elif preserve_radial_focus and _radial_page == "root":
		call_deferred("_focus_first_radial_button")


func _refresh_command_drawer(actor: Dictionary) -> void:
	if _command_drawer == null or _command_drawer_list == null:
		return
	if _radial_page == "root" or _radial_targeting or (not _lifted_target_id.is_empty() and _radial_page != "interaction"):
		_command_drawer.visible = false
		if _compass_visible():
			_compass.drawer_detail_top = -1.0
		return
	var opening := not _command_drawer.visible
	_command_drawer.visible = true
	var scroll := _command_drawer.find_child("CombatCommandDrawerScroll", true, false) as ScrollContainer
	var compass := _compass_visible()
	_command_drawer.add_theme_stylebox_override("panel", Compass.panel_style() if compass else _panel_style(Color(0.025, 0.045, 0.075, 0.98), Color("536886")))
	if scroll != null and _uses_field_dock():
		scroll.custom_minimum_size.y = 74.0 if _hud_trial == HudTrial.Layout.STRIP else 130.0
	_command_drawer_close.text = _compass_drawer_back() if compass else "Назад · Esc"
	_command_drawer_title.text = {
		"compass": "Умения и магия",
		"skill": "УМЕНИЯ",
		"magic": "МАГИЯ",
		"item": "ПРЕДМЕТЫ",
		"interaction": "Взаимодействовать",
	}.get(_radial_page, "КОМАНДЫ")
	for child in _command_drawer_list.get_children():
		_command_drawer_list.remove_child(child)
		child.queue_free()
	var selection_state := _selection_state()
	for entry in _drawer_entries(actor):
		var entry_id := str(entry.get("id", ""))
		var action := Combat.command_definition(selection_state, entry_id)
		var button := Button.new()
		button.name = "CombatCommand_%s" % entry_id.replace(":", "_")
		button.set_meta("combat_command_id", entry_id)
		button.toggle_mode = true
		button.button_pressed = (
			entry_id == _selected_action
			or (_selected_action.is_empty() and entry_id == _browsed_command_id)
		)
		button.custom_minimum_size = Vector2(0, 64)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.clip_text = true
		button.icon = _command_icon(action)
		button.expand_icon = true
		var availability := _command_availability_copy(entry_id, selection_state)
		if _trial_visible() and availability.is_empty():
			button.custom_minimum_size.y = 44.0
		button.text = "%s   %s" % [str(entry.get("shortcut", "")), str(entry.get("label", entry_id))]
		if not availability.is_empty():
			button.text += "\n%s" % availability
		button.disabled = not _can_open_action_targeting(entry_id)
		button.tooltip_text = str(action.get("conditionsRu", availability))
		var entry_color := _radial_entry_color(entry_id)
		button.add_theme_color_override("font_color", COLOR_TEXT)
		button.add_theme_color_override("font_hover_color", Color.WHITE)
		button.add_theme_color_override("font_disabled_color", Color(COLOR_MUTED, 0.72))
		button.add_theme_stylebox_override("normal", _panel_style(Color(0.04, 0.065, 0.105, 0.98), Color(entry_color, 0.7)))
		button.add_theme_stylebox_override("hover", _panel_style(Color(entry_color.darkened(0.68), 1.0), entry_color))
		button.add_theme_stylebox_override("pressed", _panel_style(Color(entry_color.darkened(0.58), 1.0), entry_color.lightened(0.18)))
		button.add_theme_stylebox_override("disabled", _panel_style(Color(0.035, 0.045, 0.065, 0.92), Color(COLOR_MUTED, 0.32)))
		button.pressed.connect(_activate_compass_entry.bind(entry) if compass else _select_action.bind(entry_id))
		button.mouse_entered.connect(_focus_and_browse_entry.bind(button, entry))
		button.focus_entered.connect(_browse_radial_entry.bind(entry))
		if compass:
			var unavailable := button.disabled
			var ink := Color(Compass.CREAM, 0.62) if unavailable else Compass.CREAM
			var badge := str(entry.shortcut) if _compass_device == "keyboard" else ""
			var icon := _command_icon(action)
			if icon == null:
				icon = _compass.command_icon("items" if Combat.is_item_command(entry_id) else "skills")
			Storybook.fill_list_row(button, icon, str(action.get("name", entry_id)),
				badge, str(entry.get("cost", "")), ink, Color(Compass.GOLD, ink.a), 27, null, 22.0)
			button.tooltip_text = str(action.get("name", entry_id)) + "\n" + (
				availability if not availability.is_empty() else _compass_ability_summary(action))
			_style_compass_button(button)
			if unavailable:
				# Browsing an unavailable action must still reveal the reason on a pad.
				button.disabled = false
				for skin in ["normal", "hover", "pressed"]:
					button.add_theme_stylebox_override(skin, Compass.button_style("disabled"))
		_command_drawer_list.add_child(button)
	_position_command_drawer()
	if compass and opening:
		_command_drawer.modulate.a = 0.8
		create_tween().tween_property(_command_drawer, "modulate:a", 1.0, 0.12)


func _command_availability_copy(action_id: String, selection_state: Dictionary) -> String:
	if _action_has_valid_target(action_id):
		return ""
	var action := Combat.command_definition(selection_state, action_id)
	var actor := Combat.unit_definition(selection_state, Combat.current_unit_id(selection_state))
	var mp_cost := int(action.get("mpCost", 0))
	if mp_cost > int(actor.get("mp", 0)):
		return "Недоступно: нужно %d MP" % mp_cost
	var partner_reason := Combat.duo_partner_unavailable_reason(selection_state, action_id)
	if not partner_reason.is_empty():
		return "Недоступно: %s" % partner_reason
	var condition_reason := Combat.action_condition_reason(selection_state, action_id)
	if not condition_reason.is_empty(): return "Недоступно: " + condition_reason
	if Combat.is_item_command(action_id):
		var item_id := Combat.item_id_from_command(action_id)
		if int((selection_state.get("inventory", {}) as Dictionary).get(item_id, 0)) <= 0:
			return "Недоступно: предмет закончился"
	return "Недоступно: нет подходящей цели"


func _lift_finish_menu_active() -> bool:
	return (
		_lift_menu_ready
		and not _lifted_target_id.is_empty()
		and _lift_choice.is_empty()
	)


func _lift_finish_entries() -> Array[Dictionary]:
	return [
		{
			"id": "__lift_finish_throw",
			"shortcut": "1",
			"label": "Бросить",
			"help": "Выбрать клетку приземления и завершить действие броском.",
		},
		{
			"id": "__lift_finish_lower",
			"shortcut": "2",
			"label": "Опустить",
			"help": "Вернуть цель на исходную соседнюю клетку и завершить действие.",
		},
		{
			"id": "__lift_finish_hold",
			"shortcut": "3",
			"label": "Удержать\n+ защита",
			"help": "Оставить цель поднятой и завершить ход носителя в Защите.",
		},
	]


func _radial_entries(actor: Dictionary) -> Array[Dictionary]:
	var basic: Array[String] = []
	var skills: Array[String] = []
	var magic: Array[String] = []
	var selection_state := _selection_state()
	var items: Array[String] = []
	if Combat.held_target_id(
		selection_state, Combat.current_unit_id(selection_state)
	).is_empty():
		items = Combat.combat_item_ids(selection_state)
	var defend_id := ""
	for raw_id in Combat.command_ids_for_current_actor(selection_state, false):
		var action_id := str(raw_id)
		var action := Combat.command_definition(selection_state, action_id)
		if str(action.get("effect", "")) == "defend":
			defend_id = action_id
			continue
		match str(action.get("menuGroup", "basic")):
			"skill":
				skills.append(action_id)
			"magic":
				magic.append(action_id)
			_:
				basic.append(action_id)
	var result: Array[Dictionary] = []
	if Combat.held_target_id(selection_state, Combat.current_unit_id(selection_state)).is_empty():
		result.append({"id": "__move", "shortcut": "M", "label": "Движение"})
	var next_number := 1
	for action_id in basic:
		result.append(_radial_action_entry(action_id, str(next_number)))
		next_number += 1
	if not skills.is_empty():
		result.append({"id": "__skills", "shortcut": str(next_number), "label": "Умения"})
		next_number += 1
	if not magic.is_empty():
		result.append({"id": "__magic", "shortcut": str(next_number), "label": "Магия"})
		next_number += 1
	if not items.is_empty():
		result.append({"id": "__items", "shortcut": str(next_number), "label": "Предметы"})
	if not defend_id.is_empty():
		result.append(_radial_action_entry(defend_id, "G"))
	return result


func _interaction_command(id: String) -> bool:
	return id in ["push_world_item", "break_barrier"] or id.begins_with(Combat.Mechanisms.CHARGE_PREFIX)


func _drawer_entries(actor: Dictionary) -> Array[Dictionary]:
	var action_ids: Array[String] = []
	if _radial_page == "interaction":
		action_ids = Combat.command_ids_for_current_actor(_selection_state(), false).filter(_interaction_command)
	elif _radial_page == "item":
		action_ids = Combat.combat_item_ids(_selection_state())
	else:
		for raw_id in Combat.command_ids_for_current_actor(_selection_state(), false):
			var action_id := str(raw_id)
			var action := Combat.command_definition(_selection_state(), action_id)
			var group := str(action.get("menuGroup", "basic"))
			if group == _radial_page or (_radial_page == "compass" and group in ["skill", "magic"] and not _interaction_command(action_id)):
				action_ids.append(action_id)
	var result: Array[Dictionary] = []
	for index in action_ids.size():
		result.append(_radial_action_entry(action_ids[index], str(index + 1)))
	return result


func _radial_action_entry(action_id: String, shortcut: String) -> Dictionary:
	var action := Combat.command_definition(_selection_state(), action_id)
	var mp_cost := int(action.get("mpCost", 0))
	var cost_copy := " · %dMP" % mp_cost if mp_cost > 0 else ""
	if not str(action.get("partnerId", "")).is_empty():
		cost_copy = " · %d+%dMP" % [mp_cost, int(action.get("partnerMpCost", 0))]
	if Combat.is_item_command(action_id):
		cost_copy = " · ×%d" % int((_state.get("inventory", {}) as Dictionary).get(
			Combat.item_id_from_command(action_id), 0
		))
	return {
		"id": action_id,
		"shortcut": shortcut,
		"cost": cost_copy.trim_prefix(" · ").replace("MP", " MP"),
		"label": "%s%s" % [
			str(action.get("name", action_id)),
			cost_copy,
		],
	}


func _radial_entry_color(entry_id: String) -> Color:
	match entry_id:
		"__move":
			return COLOR_HERO
		"__skills":
			return COLOR_ACCENT
		"__magic":
			return Color("ad8cff")
		"__items":
			return Color("79d8a3")
		"__back":
			return COLOR_MUTED
		"__lift_finish_throw":
			return COLOR_ACCENT
		"__lift_finish_lower":
			return COLOR_HERO
		"__lift_finish_hold":
			return Color("ad8cff")
		_:
			return _action_color(Combat.command_definition(_selection_state(), entry_id))


func _activate_radial_entry(entry: Dictionary) -> void:
	var entry_id := str(entry.get("id", ""))
	match entry_id:
		"__move":
			_toggle_move_mode()
		"__skills":
			_open_radial_page("compass" if _compass_visible() else "skill")
		"__magic":
			_open_radial_page("magic")
		"__items":
			_open_radial_page("item")
		"__interaction":
			_open_radial_page("interaction")
		"__back":
			_open_radial_page("root")
		"__lift_finish_throw":
			_choose_lift_throw()
		"__lift_finish_lower":
			_choose_lift_lower()
		"__lift_finish_hold":
			_choose_lift_hold()
		_:
			_select_action(entry_id)


func _open_radial_page(page: String) -> void:
	var was_drawer_open := _radial_page != "root"
	if not _radial_targeting:
		_clear_selected_action_state()
	_browsed_command_id = ""
	_radial_page = page if page in ["root", "skill", "magic", "item", "compass", "interaction"] else "root"
	_refresh_radial_actions()
	_refresh_ability_info()
	_refresh_field()
	_refresh_trial_context()
	_refresh_compass_context()
	if _radial_page != "root":
		call_deferred("_focus_first_command_button")
	elif _field_walk_active():
		_focus_walk_field()
	elif was_drawer_open:
		call_deferred("_focus_first_radial_button")


func _activate_radial_number(number: int) -> bool:
	var actor := Combat.unit_definition(_state, Combat.current_unit_id(_state))
	var entries := (
		_lift_finish_entries()
		if _lift_finish_menu_active()
		else (_drawer_entries(actor) if _radial_page != "root" else (_compass_entries(actor) if _compass_visible() else _radial_entries(actor)))
	)
	for entry in entries:
		if str(entry.get("shortcut", "")) == str(number):
			if _compass_visible():
				_activate_compass_entry(entry)
			else:
				_activate_radial_entry(entry)
			return true
	return false


func _focus_first_radial_button() -> void:
	if _radial_menu == null or not _radial_menu.visible:
		return
	for child in _radial_menu.get_children():
		var button := child as Button
		if (
			button != null
			and button != _radial_confirm
			and not button.is_queued_for_deletion()
			and button.visible
			and not button.disabled
		):
			button.grab_focus()
			return


func _radial_has_focus() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus != null and _radial_menu.is_ancestor_of(focus)


func _focus_walk_field() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and is_ancestor_of(focus):
		focus.release_focus()


func _focus_first_command_button() -> void:
	if _command_drawer == null or not _command_drawer.visible or _command_drawer_list == null:
		return
	for child in _command_drawer_list.get_children():
		var button := child as Button
		if button != null and not button.is_queued_for_deletion() and button.visible and not button.disabled:
			button.grab_focus()
			return
	if _command_drawer_close != null and _command_drawer_close.visible:
		_command_drawer_close.grab_focus()


func _focus_radial_command(command_id: String) -> void:
	if _radial_menu == null or not _radial_menu.visible:
		return
	for child in _radial_menu.get_children():
		var button := child as Button
		if (
			button != null
			and not button.is_queued_for_deletion()
			and not button.disabled
			and str(button.get_meta("combat_command_id", "")) == command_id
		):
			button.grab_focus()
			return
	_focus_first_radial_button()


func _focus_drawer_command(command_id: String) -> void:
	if _command_drawer == null or not _command_drawer.visible or _command_drawer_list == null:
		return
	for child in _command_drawer_list.get_children():
		var button := child as Button
		if (
			button != null
			and not button.is_queued_for_deletion()
			and not button.disabled
			and str(button.get_meta("combat_command_id", "")) == command_id
		):
			button.grab_focus()
			return
	_focus_first_command_button()


func _focus_action_list_command(command_id: String) -> void:
	if _action_list == null or not _action_list.visible:
		return
	for child in _action_list.get_children():
		var button := child as Button
		if (
			button != null
			and not button.is_queued_for_deletion()
			and not button.disabled
			and str(button.get_meta("combat_command_id", "")) == command_id
		):
			button.grab_focus()
			return


func _position_radial_menu() -> void:
	if _radial_menu == null or _external_3d_world == null:
		return
	if _compass_visible():
		_position_compass_commands()
		return
	_radial_menu.scale = Vector2.ONE
	if _trial_visible():
		if _radial_menu.visible or _command_drawer.visible:
			_position_trial_commands()
		return
	if not _radial_menu.visible:
		return
	if _uses_field_dock():
		var width := _field_dock_width()
		var top := _header_panel.offset_bottom + 168.0
		_radial_menu.position = Vector2(size.x - 16.0 - width, top)
		var index := 0
		for child in _radial_menu.get_children():
			if not child is Button or child == _radial_confirm:
				continue
			child.size = Vector2((width - 8.0) * 0.5, 36.0)
			child.position = Vector2(float(index % 2) * (child.size.x + 8.0), floorf(index / 2.0) * 42.0)
			index += 1
		_command_drawer.position = _radial_menu.position
		_command_drawer.size = Vector2(width, maxf(180.0, minf(270.0, size.y - top - 194.0)))
		return
	var actor_id := Combat.current_unit_id(_state)
	var actor := Combat.unit_definition(_state, actor_id)
	var actor_cell: Vector2i = _pending_cell if _pending_actor_id == actor_id else actor.get("cell", Vector2i.ZERO)
	if not _lifted_target_id.is_empty() and not _locked_lift_plan.is_empty():
		actor_cell = _locked_lift_plan.get("destination", actor_cell)
	var screen_position := _external_3d_world.call("screen_position_for_cell", actor_cell) as Vector2
	if not screen_position.is_finite():
		_radial_menu.visible = false
		return
	var half := _radial_menu.size * 0.5
	var safe_center := Vector2(
		clampf(screen_position.x, half.x, size.x - half.x),
		clampf(screen_position.y, half.y, size.y - half.y),
	)
	_radial_menu.position = safe_center - half
	_position_command_drawer()


func _position_command_drawer() -> void:
	if _command_drawer == null or not _command_drawer.visible or _radial_menu == null:
		return
	if _compass_visible():
		_position_compass_commands()
		return
	if _trial_visible():
		_position_trial_commands()
		return
	var gap := 14.0
	var drawer_size := _command_drawer.size
	if drawer_size.x <= 0.0 or drawer_size.y <= 0.0:
		drawer_size = _command_drawer.custom_minimum_size
	var left_space := _radial_menu.position.x
	var right_space := size.x - (_radial_menu.position.x + _radial_menu.size.x)
	# Keep the chosen side until the opposite one is clearly roomier. Without
	# this small hysteresis a slow camera orbit near screen centre can make the
	# drawer flicker from side to side.
	var side_switch_margin := 120.0
	var place_right := (
		not (left_space > right_space + side_switch_margin)
		if _command_drawer_side == "right"
		else right_space > left_space + side_switch_margin
	)
	_command_drawer_side = "right" if place_right else "left"
	var drawer_x := (
		_radial_menu.position.x + _radial_menu.size.x + gap
		if place_right
		else _radial_menu.position.x - drawer_size.x - gap
	)
	var safe_top := 126.0
	var safe_bottom := maxf(safe_top + drawer_size.y, size.y - 52.0)
	_command_drawer.position = Vector2(
		clampf(drawer_x, 8.0, maxf(8.0, size.x - drawer_size.x - 8.0)),
		clampf(
			_radial_menu.position.y + (_radial_menu.size.y - drawer_size.y) * 0.5,
			safe_top,
			safe_bottom - drawer_size.y
		),
	)


func _position_trial_commands() -> void:
	_fit_trial_context(get_viewport_rect().size)
	var width := _trial_width()
	var top := _hud_trial_context.position.y + _hud_trial_context.size.y + 8.0
	var anchor := Vector2(_hud_trial_context.position.x, top)
	var columns := 1 if _hud_trial == HudTrial.Layout.SIDE else 4
	var button_width := (width - 7.0 * (columns - 1)) / columns
	_radial_menu.position = anchor
	var index := 0
	for child in _radial_menu.get_children():
		if not child is Button or child == _radial_confirm:
			continue
		child.size = Vector2(button_width, 38.0)
		child.position = Vector2(float(index % columns) * (child.size.x + 7.0), floorf(float(index) / columns) * 44.0)
		index += 1
	_command_drawer.position = anchor
	_command_drawer.size = Vector2(width, clampf(size.y - top - 16.0, 118.0, 270.0))


func _refresh_result_overlay() -> void:
	if _result_overlay == null:
		return
	var outcome := Combat.outcome(_state)
	if outcome == "victory" and not _action_presenting() and _continuous_victory().is_valid():
		_result_overlay.hide()
		if not _transition_in_progress:
			_return_from_encounter()
		return
	_result_overlay.visible = outcome != "active" and not _action_presenting()
	if not _result_overlay.visible:
		_defeat_load_open = false
		_result_load_panel.visible = false
		return
	if outcome != "defeat" or _authored_encounter == null or _library_test:
		_defeat_load_open = false
	_result_title.text = "ПОБЕДА" if outcome == "victory" else "ПОРАЖЕНИЕ"
	_result_title.modulate = COLOR_ACCENT if outcome == "victory" else COLOR_ENEMY
	if _compass_visible():
		_result_title.add_theme_font_override("font", _compass.title_font())
		_result_title.modulate = Compass.GOLD if outcome == "victory" else Compass.CORAL
		_result_overlay.color = Color(0.10, 0.075, 0.13, 0.65)
		if not _result_overlay.has_meta("compass_style"):
			var panel := _result_overlay.find_child("CombatResultPanel", true, false) as PanelContainer
			panel.add_theme_stylebox_override("panel", Compass.panel_style(Compass.PANEL, Compass.GOLD))
			_result_overlay.set_meta("compass_style", true)
	var encounter_name := (
		_authored_encounter.display_name if _authored_encounter != null else "Тренировочная встреча"
	)
	_result_body.text = (
		"%s завершена. Нажмите «Продолжить»: результат применится один раз, затем вы вернётесь туда, где начался бой."
		% encounter_name
		if outcome == "victory" and _authored_encounter != null
		else ("%s завершена поражением. Можно повторить бой или начать забег заново." % encounter_name
		if in_place_context.has("restartBattleSession")
		else "%s завершена поражением. Можно повторить точное предбоевое состояние или загрузить сохранение." % encounter_name
		if _authored_encounter != null
		else "%s завершена. Это лабораторный бой — прогресс мира не изменяется." % encounter_name)
	)
	if _authored_encounter != null:
		var report := CombatResult.build(_authored_encounter, _state, outcome)
		if _library_test: _result_body.text = "Тест встречи завершён. Расчёт XP и предметов показан для проверки; награды не выдаются, игровой прогресс не изменяется. Можно повторить бой или закрыть тест."
		var detail_lines: Array[String] = []
		var defeated: Array = report.get("defeatedEnemyIds", [])
		if not defeated.is_empty():
			detail_lines.append("Побеждено врагов: %d" % defeated.size())
		var xp_reward := int(report.get("xpReward", 0))
		if xp_reward > 0:
			detail_lines.append("Опыт: +%d XP каждому герою" % xp_reward)
			var level_ups: Array[String] = []
			for raw_row in report.get("xpRows", []):
				var row: Dictionary = raw_row
				if int(row.get("levelAfter", 1)) > int(row.get("levelBefore", 1)):
					level_ups.append("%s → ур. %d" % [
						str(row.get("nameRu", row.get("heroId", "?"))),
						int(row.get("levelAfter", 1)),
					])
			if not level_ups.is_empty():
				detail_lines.append("Повышение уровня: %s" % ", ".join(level_ups))
		var reward_parts: Array[String] = []
		for raw_reward in report.get("rewards", []):
			var reward: Dictionary = raw_reward
			reward_parts.append("%s ×%d" % [reward.get("nameRu", reward.get("itemId", "?")), reward.get("count", 1)])
		if not reward_parts.is_empty():
			detail_lines.append(("Расчёт предметов: %s" if _library_test else "Награда после возврата: %s") % ", ".join(reward_parts))
		if not detail_lines.is_empty():
			_result_body.text += "\n\n" + "\n".join(detail_lines)
	_result_load_panel.visible = _defeat_load_open
	if _defeat_load_open:
		_refresh_defeat_load_choices()
	_result_continue.visible = (
		(outcome == "victory" or _library_test) and _authored_encounter != null and not _defeat_load_open
	)
	_result_load.visible = (
		outcome == "defeat" and _authored_encounter != null and not _defeat_load_open and not _library_test
	)
	_result_retry.visible = (
		(outcome == "defeat" or _authored_encounter == null or _library_test) and not _defeat_load_open
	)
	_result_continue.text = "Закрыть тест · Enter" if _library_test else "Продолжить · Enter"
	_set_result_buttons_disabled(_transition_in_progress)
	if _defeat_load_open and not _transition_in_progress:
		_focus_first_defeat_save()
	elif _result_continue.visible and not _transition_in_progress:
		_result_continue.grab_focus()
	elif _result_retry.visible and not _transition_in_progress:
		_result_retry.grab_focus()


func _continuous_victory() -> Callable:
	if _authored_encounter == null or _library_test:
		return Callable()
	return in_place_context.get("continuousVictory", Callable())

func _refresh_log() -> void:
	var log: Array = _state.get("log", [])
	var start := maxi(0, log.size() - 7)
	var lines: Array[String] = []
	for index in range(start, log.size()):
		lines.append("• %s" % str(log[index]))
	var console_text := ""
	if not _console_messages.is_empty():
		console_text = "\n[color=#65cfe1]КОМАНДЫ[/color]\n%s" % "\n".join(_console_messages)
	if not _last_enemy_decision.is_empty():
		console_text += "\n[color=#65cfe1]РЕШЕНИЕ ПРОТИВНИКА[/color]\n" + _last_enemy_decision
	var warning: Dictionary = _state.get("charges", {})
	_charge_warning.visible = not warning.is_empty() and Combat.outcome(_state) == "active"
	if _charge_warning.visible:
		var intent: Dictionary = warning.values()[0]
		_charge_warning.text = "%s · %s" % [intent.name, intent.get("hint", "выйди с красной полосы")]
	_subtitle_label.visible = not _charge_warning.visible
	_log_label.text = "[color=#91a0b8]ЖУРНАЛ БОЯ[/color]\n%s%s" % ["\n".join(lines), console_text]


func _select_action(action_id: String) -> void:
	if _deployment_active or not _lifted_target_id.is_empty():
		return
	_selection_origin_page = _radial_page
	_selection_origin_action = action_id
	_move_mode = false
	_browsed_command_id = action_id
	_selected_action = action_id
	_selected_target_cell = Combat.INVALID_CELL
	_selected_secondary_cell = Combat.INVALID_CELL
	_lifted_target_id = ""
	_lift_choice = ""
	_lift_menu_ready = false
	_hover_cell = Combat.INVALID_CELL
	var action := Combat.command_definition(_selection_state(), action_id)
	_selected_target = (
		Combat.current_unit_id(_state)
		if str(action.get("target", "")) == "self"
		else ""
	)
	var self_area := _self_area(action)
	_radial_targeting = str(action.get("target", "")) != "self" or self_area
	_refresh()
	if self_area:
		_frame_deliberate_aim(_pending_cell)
	if (
		str(action.get("target", "")) == "self"
		and not self_area
		and bool(_current_preview.get("ok", false))
	):
		_confirm_action()


func _self_area(action: Dictionary) -> bool:
	return _is_grid_mode() and action.get("target") == "self" and action.get("areaShape") == "radius"


func _select_target(unit_id: String) -> void:
	if not _lifted_target_id.is_empty():
		return
	if unit_id not in _action_target_ids(_selected_action):
		return
	_selected_target = unit_id
	if str(Combat.command_definition(_selection_state(), _selected_action).get("effect", "")) == "lift_throw":
		_selected_secondary_cell = Combat.INVALID_CELL
		_lift_choice = ""
		_lift_menu_ready = false
		_rebuild_action_plan()
		if bool(_action_plan.get("fallbackDefend", false)):
			_confirm_action()
			return
		if not bool(_action_plan.get("ok", false)):
			return
		_lifted_target_id = unit_id
		_radial_targeting = false
		_locked_lift_plan = _action_plan.duplicate(true)
		_lift_menu_ready = true
		_refresh()
		call_deferred("_focus_first_radial_button")
		return
	_radial_targeting = false
	_refresh()
	if bool(_current_preview.get("ok", false)):
		_confirm_action()


func _confirm_action() -> void:
	if entry_transition_active: return
	if _deployment_active:
		return
	if not bool(_current_preview.get("ok", false)) or Combat.outcome(_state) != "active":
		return
	if _current_preview.has("stateHash") and _current_preview.stateHash != hash(_state):
		_refresh()
		return
	var resolved := _current_preview
	var committed := Combat.commit(_state, resolved)
	if int(committed.get("turn", 0)) == int(_state.get("turn", 0)):
		return
	_queue_world_animation(_state, resolved, committed)
	if _compass_visible():
		_compass.notify(_combat_feedback(resolved, true))
	_state = committed
	_clear_selected_action_state()
	_browsed_command_id = ""
	_selection_origin_page = "root"
	_selection_origin_action = ""
	_pending_actor_id = ""
	_manual_move_selected = false
	_pending_cell = Vector2i(-1, -1)
	_move_mode = false
	_radial_page = "root"
	_advance_enemy_turns()
	_refresh()


func _clear_selected_action_state() -> void:
	_compass_details = false
	_compass_inspected = ""
	_locked_lift_plan = {}
	_action_plan = {}
	_current_preview = {}
	_hover_cell = Combat.INVALID_CELL
	_selected_action = ""
	_selected_target = ""
	_selected_target_cell = Combat.INVALID_CELL
	_selected_secondary_cell = Combat.INVALID_CELL
	_lifted_target_id = ""
	_lift_choice = ""
	_lift_menu_ready = false
	_radial_targeting = false


func _selection_state() -> Dictionary:
	if not _is_grid_mode():
		return _state
	var actor := Combat.unit_definition(_state, Combat.current_unit_id(_state))
	if _pending_cell == Combat.INVALID_CELL or _pending_cell == actor.get("cell"):
		return _state
	var snapshot_hash := hash(_state)
	if _selection_cache_cell != _pending_cell or _selection_cache_hash != snapshot_hash:
		_selection_cache_cell = _pending_cell
		_selection_cache_hash = snapshot_hash
		_selection_cache = Grid.stage_move(_state, _pending_cell)
	return _state if _selection_cache.is_empty() else _selection_cache


func _action_target_ids(action_id: String) -> Array[String]:
	if action_id.is_empty():
		return []
	if _action_target_cache.has(action_id):
		return (_action_target_cache[action_id] as Array[String]).duplicate()
	var result: Array[String]
	if _is_grid_mode() and _manual_move_selected:
		result = Combat.valid_target_ids(_selection_state(), action_id)
	elif _is_grid_mode():
		result = Grid.approach_target_ids(_state, action_id, _pending_cell)
	else:
		result = Combat.valid_target_ids(_state, action_id)
	_action_target_cache[action_id] = result
	return result.duplicate()


func _action_target_cells(action_id: String) -> Array[Vector2i]:
	if action_id.is_empty():
		return []
	if _action_target_cell_cache.has(action_id):
		return (_action_target_cell_cache[action_id] as Array[Vector2i]).duplicate()
	var result: Array[Vector2i]
	if _is_grid_mode() and _manual_move_selected:
		result = Combat.valid_target_cells(_selection_state(), action_id)
	elif _is_grid_mode():
		result = Grid.approach_target_cells(_state, action_id, _pending_cell)
	else:
		result = Combat.valid_target_cells(_selection_state(), action_id)
	_action_target_cell_cache[action_id] = result
	return result.duplicate()


func _action_has_valid_target(action_id: String) -> bool:
	var action := Combat.command_definition(_selection_state(), action_id)
	if Combat.aims_at_cells(action) and not _action_target_cells(action_id).is_empty():
		return true
	return not _action_target_ids(action_id).is_empty()


func _can_open_action_targeting(action_id: String) -> bool:
	if _action_has_valid_target(action_id):
		return true
	if not Grid.supports_auto_approach(_state, action_id):
		return false
	var context := _plan_context(action_id)
	return not context.get("eligibleIds", []).is_empty() or not context.get("eligibleCells", []).is_empty()


func _choose_lift_throw() -> void:
	if _selected_target.is_empty() or _lifted_target_id.is_empty():
		return
	_lift_choice = "throw"
	_lift_menu_ready = false
	_radial_targeting = true
	_refresh()


func _choose_lift_hold() -> void:
	if _selected_target.is_empty() or _lifted_target_id.is_empty():
		return
	_lift_choice = "hold"
	_lift_menu_ready = false
	_rebuild_action_plan()
	_confirm_action()


func _choose_lift_lower() -> void:
	if _selected_target.is_empty() or _lifted_target_id.is_empty():
		return
	_lift_choice = "lower"
	_lift_menu_ready = false
	_rebuild_action_plan()
	_confirm_action()


func _combat_item_definitions(inventory: Dictionary) -> Dictionary:
	var result := {}
	for raw_id in inventory:
		var item_id := str(raw_id)
		var definition := ItemCatalog.native_definition(item_id)
		if not definition.is_empty():
			result[item_id] = definition
	return result


func _select_encounter_mode(index: int) -> void:
	var selected := str(_mode_picker.get_item_metadata(index))
	if selected.begins_with("encounter:"):
		_authored_encounter = EncounterCatalog.definition(selected.trim_prefix("encounter:"))
		_encounter_mode = "encounter"
	else:
		_authored_encounter = null
		_encounter_mode = selected
	_reset_lab()


func _select_field_view_mode(index: int) -> void:
	_field_view_mode = str(_view_picker.get_item_metadata(index))
	_refresh()


func _show_camera_overview() -> void:
	if _external_3d_world != null and _external_3d_world.has_method("show_battlefield_overview"):
		_external_3d_world.call("show_battlefield_overview", true)


func _on_camera_menu_pressed(item_id: int) -> void:
	if _external_3d_world == null:
		return
	var settings := _external_3d_world.call("camera_control_snapshot") as Dictionary
	match item_id:
		CAMERA_MENU_OVERVIEW:
			_show_camera_overview()
		CAMERA_MENU_FOLLOW:
			_external_3d_world.follow_active_unit()
		CAMERA_MENU_TARGET:
			_focus_tactical_target()
		CAMERA_MENU_FOLLOW_TURN:
			_external_3d_world.set_camera_preference("battle_follow_turn", not bool(settings.get("followNewTurn", true)))
		CAMERA_MENU_ACTION:
			_external_3d_world.set_camera_preference("battle_action_camera", not bool(settings.get("actionCamera", false)))
		CAMERA_MENU_SMART:
			_external_3d_world.set_camera_preference("battle_smart_camera", not bool(settings.get("smartCamera", true)))
		CAMERA_MENU_CLOSE_FIELD:
			_external_3d_world.set_field_closeup(not bool(settings.get("fieldCloseup", false)))
		CAMERA_MENU_INVERT_VERTICAL:
			_external_3d_world.call(
				"set_camera_invert_vertical", not bool(settings.get("invertVertical", false))
			)
		CAMERA_MENU_STEP_ROTATION:
			_external_3d_world.call(
				"set_camera_axis_lock", not bool(settings.get("axisLock", false))
			)
		CAMERA_MENU_LOCK_HORIZONTAL:
			_external_3d_world.call(
				"set_camera_horizontal_lock", not bool(settings.get("horizontalLock", false))
			)
		CAMERA_MENU_LOCK_VERTICAL:
			_external_3d_world.call(
				"set_camera_vertical_lock", not bool(settings.get("verticalLock", false))
			)
	_sync_camera_controls()


func _sync_camera_controls() -> void:
	if _camera_menu == null:
		return
	var available := (
		_external_3d_world != null and _is_grid_mode() and _field_view_mode == "3d"
	)
	_camera_menu.disabled = not available
	if not available or not _external_3d_world.has_method("camera_control_snapshot"):
		return
	var settings := _external_3d_world.call("camera_control_snapshot") as Dictionary
	var popup := _camera_menu.get_popup()
	popup.set_item_checked(popup.get_item_index(CAMERA_MENU_SMART), bool(settings.get("smartCamera", true)))
	popup.set_item_checked(popup.get_item_index(CAMERA_MENU_FOLLOW_TURN), bool(settings.get("followNewTurn", true)))
	popup.set_item_checked(popup.get_item_index(CAMERA_MENU_ACTION), bool(settings.get("actionCamera", false)))
	var close_index := popup.get_item_index(CAMERA_MENU_CLOSE_FIELD)
	if close_index >= 0:
		popup.set_item_checked(close_index, bool(settings.get("fieldCloseup", false)))
	popup.set_item_checked(
		popup.get_item_index(CAMERA_MENU_INVERT_VERTICAL),
		bool(settings.get("invertVertical", false)),
	)
	popup.set_item_checked(
		popup.get_item_index(CAMERA_MENU_STEP_ROTATION),
		bool(settings.get("axisLock", false)),
	)
	popup.set_item_checked(
		popup.get_item_index(CAMERA_MENU_LOCK_HORIZONTAL),
		bool(settings.get("horizontalLock", false)),
	)
	popup.set_item_checked(
		popup.get_item_index(CAMERA_MENU_LOCK_VERTICAL),
		bool(settings.get("verticalLock", false)),
	)


func _refresh_mode_copy() -> void:
	var authored := _authored_encounter != null
	_mode_picker.visible = not authored
	_view_picker.visible = not authored and _is_grid_mode()
	_outcome_label.visible = not authored
	_reset_button.visible = not authored
	if _authored_encounter != null:
		_title_label.text = "EMBER · %s" % _authored_encounter.display_name.to_upper()
		_subtitle_label.text = _authored_encounter.description
		var field := in_place_context.get("battlefield", _authored_encounter.battlefield) as EmberBattlefieldResource
		_field_heading.text = "ПОЛЕ · %s" % (field.display_name if field != null else "не назначено")
		_source_note.text = str(in_place_context.get("fieldIntro", _authored_encounter.intro_text))
		_footer.text = "M движение · цифры: команды/категории · G защита · Esc назад/пауза"
		_scope_label.text = "Авторская встреча. После подтверждения результата исход и награда применяются один раз, затем загружается исходная локация."
		if _library_test:
			_title_label.text = "ТЕСТ · %s" % _authored_encounter.display_name.to_upper()
			_scope_label.text = "Тест из библиотеки: используются сохранённые данные. XP и предметы только для проверки, игровой прогресс не меняется."
		return
	if _encounter_mode == "terrain":
		_title_label.text = "EMBER COMBAT LAB · E3"
		_subtitle_label.text = "Хранитель оттепели · высота и атомарное изменение поверхности"
		_field_heading.text = "ИЗМЕНЯЕМОЕ ПОЛЕ · лёд и вода в предпросмотре"
		_source_note.text = "Сначала Орик замораживает связанные мокрые панели; затем Сена может растопить их огнём. Высота уже ограничивает перемещение и толчок."
		_footer.text = "ПКМ ракурс · СКМ сдвиг · M движение · цифры: круг/категория · Esc назад"
		_scope_label.text = "Лабораторный режим: прогресс мира не сохраняется. Здесь проверяются поверхность и тактические решения."
		return
	if _encounter_mode == "vertical":
		_title_label.text = "EMBER COMBAT LAB · E4"
		_subtitle_label.text = "Вертикальная кузница · 10×8, полный риск-тест высоты"
		_field_heading.text = "ПОЛЕ 10×8 · Jump, LOS, падение, толчок и бросок"
		_source_note.text = "Зелёные клетки учитывают Jump. Выберите Подъём и бросок: сначала бойца, затем янтарную клетку приземления."
		_footer.text = "ПКМ ракурс · F фокус · M движение · цифры: Умения/Магия/Предметы · Esc назад"
		_scope_label.text = "Лаборатория этапа 1: save и прогресс мира не меняются. Все результаты проходят общий preview/commit."
		return
	if _encounter_mode == "stress":
		_title_label.text = "EMBER COMBAT LAB · E5"
		_subtitle_label.text = "Сердце кузницы · 16×12, большой вертикальный профиль"
		_field_heading.text = "ПОЛЕ 16×12 · нагрузка pathfinding, preview и AI"
		_source_note.text = "То же dense Battlefield: одна высота на колонку, без второго resolver и без stacked-этажей."
		_footer.text = "ПКМ ракурс · F фокус · M движение · цифры: Умения/Магия/Предметы · Esc назад"
		_scope_label.text = "Нагрузочная лаборатория этапа 1. Она проверяет масштаб, но не является финальной ареной босса."
		return
	if _encounter_mode == "grid":
		_title_label.text = "EMBER COMBAT LAB · E2"
		_subtitle_label.text = "Цветная переправа · 7×5, предпросмотр движения + действия"
		_field_heading.text = "ПОЛЕ 7×5 · M: выбрать клетку, затем действие и цель"
		_source_note.text = "Disgaea: связанные цветные панели несут общее правило  •  синие: вода и проводимость  •  янтарные + фокус: огонь +2"
		_footer.text = "ПКМ вращать · СКМ двигать · M движение · цифры: круг/категория · G защита · Esc назад/пауза"
		_scope_label.text = "Лабораторный режим: прогресс мира не сохраняется. Здесь проверяются сетка, движение и действия."
		return
	_title_label.text = "EMBER COMBAT LAB · E1"
	_subtitle_label.text = "Мокрый проводник · области без сетки"
	_field_heading.text = "ПОЗИЦИОННЫЕ ОБЛАСТИ · кликните по доступной цели"
	_source_note.text = "Trails: видим следующий ход  •  Magicka: состояние + новая стихия  •  область несёт читаемое правило"
	_footer.text = "1–4: умения · G: защита · клик по бойцу сразу выполняет действие · Esc: пауза"
	_scope_label.text = "Лабораторный режим: прогресс мира не сохраняется. Здесь проверяются области и стихийные реакции."


func _toggle_move_mode() -> void:
	if _deployment_active or not _lifted_target_id.is_empty():
		return
	if not _is_grid_mode() or Combat.outcome(_state) != "active":
		return
	var actor := Combat.unit_definition(_state, Combat.current_unit_id(_state))
	if str(actor.get("team", "")) != "hero":
		return
	if not Combat.held_target_id(_state, Combat.current_unit_id(_state)).is_empty():
		return
	if _uses_field_dock():
		if _radial_targeting:
			_cancel_radial_targeting()
		_open_radial_page("root")
		return
	if _move_mode:
		_cancel_radial_targeting()
		return
	_clear_selected_action_state()
	_selection_origin_page = "root"
	_selection_origin_action = "__move"
	_browsed_command_id = "__move"
	_move_mode = true
	_radial_targeting = true
	_lifted_target_id = ""
	_refresh()


func _cancel_pending_move() -> void:
	if not _is_grid_mode():
		return
	var actor_id := Combat.current_unit_id(_state)
	_pending_actor_id = actor_id
	_manual_move_selected = false
	_pending_cell = Combat.unit_definition(_state, actor_id).get("cell", Vector2i.ZERO)
	_move_mode = false
	_radial_targeting = false
	_refresh_walk_plan()


func _refresh_walk_plan() -> void:
	if not _compass_visible() or not _selected_action.is_empty():
		_refresh()
		return
	# Staging a cell changes field intent and command availability. The
	# party, turn queue, log and result panels use the unchanged battle state.
	_invalidate_plan_cache()
	_refresh_field()
	_refresh_radial_actions()
	_refresh_ability_info()
	_refresh_compass_context()


func _on_grid_cell_chosen(cell: Vector2i, unit_id: String) -> void:
	if _action_presenting():
		return
	if _deployment_active:
		if not _deployment_editing:
			return
		if _deployment_selected_hero_id.is_empty():
			var unit := Combat.unit_definition(_state, unit_id)
			if str(unit.get("team", "")) == "hero":
				_select_deployment_hero(unit_id)
			return
		_place_selected_hero(cell)
		return
	var walking := _moving_on_field()
	if (not walking and not _radial_targeting):
		return
	if walking:
		var plan := Grid.action_plan(_state, "__move", cell, _pending_cell, Combat.INVALID_CELL, "hold", _plan_context("__move"))
		if not plan.ok:
			return
		var origin: Vector2i = Combat.unit_definition(_state, Combat.current_unit_id(_state)).cell
		_manual_move_selected = plan.destination != origin
		_pending_cell = plan.destination
		_move_mode = false
		_radial_targeting = false
		_browsed_command_id = ""
		_selection_origin_page = "root"
		_selection_origin_action = ""
		var valid_targets := _action_target_ids(_selected_action)
		if _selected_target not in valid_targets:
			_selected_target = valid_targets[0] if not valid_targets.is_empty() else ""
		_refresh_walk_plan()
		if _external_3d_world != null:
			_external_3d_world.frame_tactical_plan(plan, plan.destination)
		if _field_walk_active():
			_focus_walk_field()
		else:
			call_deferred("_focus_first_radial_button")
		return
	var clicked_action := Combat.command_definition(_selection_state(), _selected_action)
	if _self_area(clicked_action):
		if cell == _pending_cell:
			_confirm_action()
		return
	var clicked_unit := unit_id if not unit_id.is_empty() else Grid.action_occupant_id(_state, _selected_action, cell)
	if Combat.aims_at_cells(clicked_action) and (unit_id.is_empty() or clicked_unit not in _action_target_ids(_selected_action)) and cell in _action_target_cells(_selected_action):
		_selected_target = ""
		_selected_target_cell = cell
		_radial_targeting = false
		_refresh()
		if bool(_current_preview.get("ok", false)):
			_confirm_action()
		return
	if (
		str(Combat.command_definition(_selection_state(), _selected_action).get("effect", "")) == "lift_throw"
		and _lift_choice == "throw"
		and not _selected_target.is_empty()
		and cell in Grid.approach_secondary_cells(
			_state, _selected_action, _selected_target, _pending_cell
		)
	):
		_selected_secondary_cell = cell
		_radial_targeting = false
		_refresh()
		if bool(_current_preview.get("ok", false)):
			_confirm_action()
		return
	var occupant := clicked_unit
	if not occupant.is_empty():
		_on_grid_cell_hovered(cell, occupant)
		_select_target(occupant)


func _cancel_radial_targeting() -> void:
	if not _radial_targeting and _lifted_target_id.is_empty():
		return
	if (
		_radial_targeting
		and not _lifted_target_id.is_empty()
		and _lift_choice == "throw"
	):
		_lift_choice = ""
		_selected_secondary_cell = Combat.INVALID_CELL
		_hover_cell = Combat.INVALID_CELL
		_radial_targeting = false
		_lift_menu_ready = true
		_refresh()
		call_deferred("_focus_first_radial_button")
		return
	var restore_page := _selection_origin_page
	var restore_action := _selection_origin_action
	_move_mode = false
	_clear_selected_action_state()
	_browsed_command_id = restore_action
	_radial_page = restore_page if restore_page in ["root", "skill", "magic", "item", "compass", "interaction"] else "root"
	_refresh()
	if not _is_grid_mode() or _field_view_mode != "3d":
		call_deferred("_focus_action_list_command", restore_action)
	elif _field_walk_active():
		_focus_walk_field()
	elif _radial_page == "root":
		call_deferred("_focus_radial_command", restore_action)
	else:
		call_deferred("_focus_drawer_command", restore_action)


func _advance_enemy_turns() -> void:
	if _deployment_active:
		return
	for _safety in 12:
		if Combat.outcome(_state) != "active":
			return
		var actor := Combat.unit_definition(_state, Combat.current_unit_id(_state))
		var command := Grid.automatic_command(_state) if _is_grid_mode() else Combat.automatic_command(_state)
		if command.is_empty() and str(actor.get("team", "")) != "enemy":
			return
		# Keep the reasoning in the standalone lab journal.
		var explain := in_place_context.is_empty() and (_authored_encounter == null or _library_test)
		if command.is_empty():
			command = Grid.enemy_command(_state, explain) if _is_grid_mode() else Combat.enemy_command(_state, [], Callable(), explain)
		if not bool(command.get("ok", false)):
			return
		var committed := Combat.commit(_state, command)
		if int(committed.get("turn", 0)) == int(_state.get("turn", 0)):
			return
		if explain:
			_last_enemy_decision = _describe_enemy_decision(actor, command.get("aiDecision", {}))
		if _compass_visible() and not _has_control_presentation(command) and not command.get("statusFeedback", []).is_empty():
			_compass.notify(_combat_feedback(command, false))
		_queue_world_animation(_state, command, committed)
		_state = committed
	if not _is_grid_mode() or not is_instance_valid(_external_3d_world):
		call_deferred("_continue_automatic_turns")


func _continue_automatic_turns() -> void:
	if _transition_in_progress or _deployment_active or entry_transition_active:
		return
	_advance_enemy_turns()
	_refresh()


func _combat_feedback(resolved: Dictionary, include_reaction: bool) -> String:
	var labels := PackedStringArray(resolved.get("statusFeedback", []))
	var reaction := str(resolved.get("reaction", ""))
	if include_reaction and not reaction.is_empty():
		labels.insert(0, reaction)
	if labels.is_empty():
		for changes in resolved.get("setStatuses", {}).values():
			for status in changes:
				var display := Combat.status_name(str(status))
				if display not in labels:
					labels.append(display)
	return " · ".join(labels)


func _describe_enemy_decision(actor: Dictionary, decision: Dictionary) -> String:
	var name_ru := str(actor.get("name", actor.get("id", "")))
	match str(decision.get("reason", "")):
		"charge": return str(decision.get("summary", ""))
		"wait": return "%s пропускает ход: нет доступного действия или пути к цели." % name_ru
		"low_hp": return "%s защищается при низком HP." % name_ru
		"pursuit":
			var target := Combat.unit_definition(_state, str(decision.get("targetId", "")))
			return "%s сближается с целью «%s»: с текущей позиции атаковать не удаётся." % [name_ru, target.get("name", "")]
		"action":
			var targets := {"lowest_hp": "раненая цель", "highest_hp": "цель с большим HP", "nearest": "ближняя цель", "farthest": "дальняя цель", "isolated": "цель вдали от союзников"}
			var actions := {"unit_order": "порядок приёмов", "highest_power": "сила приёма", "fastest": "скорость приёма"}
			var lines: Array[String] = ["%s · %s · %s" % [
				name_ru, targets.get(decision.targetPriority, "выбор цели"), actions.get(decision.actionPriority, "выбор приёма"),
			]]
			for option: Dictionary in decision.alternatives:
				var action := Combat.command_definition(_state, str(option.actionId))
				var target := Combat.unit_definition(_state, str(option.targetId))
				var cell: Vector2i = option.targetCell
				var label := str(target.get("name", option.targetId))
				if cell != Combat.INVALID_CELL: label = "клетка %d,%d" % [cell.x + 1, cell.y + 1]
				var chosen := "Выбран" if lines.size() == 1 else "Вариант"
				var score := "%d баллов" % option.score
				if option.movementCost > 0:
					var destination: Vector2i = option.destination
					score += ", движение: %d, до клетки %d,%d" % [option.movementCost, destination.x + 1, destination.y + 1]
				if option.reactionPreferred: score += ", стихийная реакция"
				if option.friendlyRisk > 0: score += ", риск для своих: %d" % option.friendlyRisk
				if decision.get("allyChainAvailable", false):
					score += ", мешает цепи союзника" if option.get("blocksAllyChain", false) else ", оставляет место для цепи союзника"
				if decision.get("allyChargeAvailable", false):
					score += ", перекрывает рывок союзника" if option.get("blocksAllyCharge", false) else ", оставляет полосу союзнику"
				if option.distance > 0: score += ", дистанция: %d" % option.distance
				if option.get("roleScore", 0) != 0: score += ", вклад роли: %+d" % option.roleScore
				if option.get("barrierDetour", 0) > 0: score += ", обход: +%d шагов" % option.barrierDetour
				lines.append("%s · %s → %s (%s)" % [chosen, action.get("name", option.actionId), label, score])
			return "\n".join(lines)
	return ""


func _queue_world_animation(before_state: Dictionary, resolved: Dictionary, after_state: Dictionary) -> void:
	if (
		_external_3d_world != null
		and _is_grid_mode()
		and _field_view_mode == "3d"
		and _external_3d_world.has_method("queue_action_animation")
	):
		var notice := ""
		var control := ""
		if _compass_visible():
			control = _control_presentation(before_state, resolved, after_state)
		if _compass_visible() and not resolved.get("releaseAuthored", false) and not resolved.get("blockedRelease", false):
			var ending := Combat.turn_end_preview(before_state, resolved)
			var actor := Combat.unit_definition(before_state, str(resolved.get("actorId", "")))
			notice = Combat.turn_end_description(actor, ending)
		var counter: Dictionary = resolved.get("counter", {})
		var main := resolved if control.is_empty() else resolved.merged({"compassControl": control}, true)
		if counter.is_empty():
			var visual := main if notice.is_empty() else main.merged({"compassFireTicks": notice}, true)
			_external_3d_world.call("queue_action_animation", before_state, visual, after_state)
		else:
			var intermediate := Combat.response_state(before_state, resolved)
			var visual := counter if notice.is_empty() else counter.merged({"compassFireTicks": notice}, true)
			_external_3d_world.call("queue_action_animation", before_state, main, intermediate)
			_external_3d_world.call("queue_action_animation", intermediate, visual, after_state)


func _has_control_presentation(resolved: Dictionary) -> bool:
	return resolved.has("automaticControl") or resolved.get("blockedRelease", false)


func _control_presentation(before_state: Dictionary, resolved: Dictionary, after_state: Dictionary) -> String:
	var lines := PackedStringArray()
	var id := str(resolved.get("actorId", ""))
	if _has_control_presentation(resolved):
		var unit := Combat.unit_definition(after_state, id)
		var actor := Combat.unit_definition(before_state, id)
		var status := Combat.status_name(str(resolved.get("controlStatus", "")))
		var action := Combat.command_definition(before_state, str(resolved.get("actionId", "")))
		if resolved.get("blockedRelease", false):
			var feedback: Array = resolved.get("statusFeedback", [])
			lines.append(str(feedback.front()) if not feedback.is_empty() else "Подготовка прервана.")
		elif resolved.get("automaticControl") == "skip":
			lines.append("%s пропускает действие · %s." % [actor.name, status])
		elif action.is_empty():
			lines.append("%s выжидает · %s · нет допустимой атаки." % [actor.name, status])
		else:
			var target := Combat.unit_definition(before_state, str(resolved.get("targetId", "")))
			lines.append("%s · %s: %s → %s" % [status, actor.name, action.name, target.get("name", "")])
		if int(unit.get("hp", 0)) > 0:
			var next_at := float(unit.get("nextAt", 0.0))
			var current_at := float(Combat.unit_definition(before_state, id).get("nextAt", 0.0))
			if next_at > current_at:
				lines.append("%s · следующий ход через %d времени" % [unit.name, roundi(next_at - current_at)])
	for pending_id: String in before_state.get("charges", {}):
		if (pending_id == id and resolved.get("releaseCharge", false)) or after_state.get("charges", {}).has(pending_id):
			continue
		var unit := Combat.unit_definition(after_state, pending_id)
		var reason := Combat.StatusRules.preparation_interrupt(unit)
		if not reason.is_empty():
			lines.append("%s · подготовка прервана: %s" % [unit.name, Combat.status_name(reason)])
	return "\n".join(lines)


func _show_compass_fire_ticks(phase: StringName, resolved: Dictionary) -> void:
	if phase != &"impact" or not _compass_visible():
		return
	var lines := PackedStringArray(resolved.get("reactionFeedback", []))
	if resolved.has("compassControl"):
		lines.append(str(resolved.compassControl))
	if resolved.has("compassFireTicks"):
		lines.append(str(resolved.compassFireTicks))
	if not lines.is_empty():
		_compass.notify("\n".join(lines))


func _is_grid_mode() -> bool:
	return _encounter_mode in ["grid", "terrain", "vertical", "stress", "encounter"]


func _field_for_mode() -> EmberBattlefieldResource:
	match _encounter_mode:
		"terrain":
			return Grid.DEFAULT_E3_FIELD
		"vertical":
			return Grid.VERTICAL_10X8_FIELD
		"stress":
			return Grid.STRESS_16X12_FIELD
		_:
			return Grid.DEFAULT_E2_FIELD


func _return_from_encounter() -> void:
	if _library_test:
		_quit_game()
		return
	if _authored_encounter == null or _transition_in_progress:
		return
	var outcome := Combat.outcome(_state)
	if outcome != "victory" or _action_presenting():
		return
	get_tree().paused = false
	_transition_in_progress = true
	_set_result_buttons_disabled(true)
	var present := _continuous_victory()
	if present.is_valid():
		await present.call()
	else:
		await _fade_out()
	var progress := get_node_or_null("/root/EmberExploreProgress") as EmberExploreState
	var error := EmberCombatTransition.finish(get_tree(), outcome, progress, _state)
	if error != OK:
		_transition_in_progress = false
		_outcome_label.text = "Не удалось вернуться в исходную локацию"
		_result_body.text = "Возврат не выполнен (код %d). Результат не будет выдан повторно; проверьте исходную сцену." % error
		_set_result_buttons_disabled(false)
		if present.is_valid():
			in_place_context.erase("continuousVictory")
			modulate.a = 1.0
			_refresh_result_overlay()
			_result_body.text = "Возврат не выполнен (код %d)." % error
		else:
			_fade_in()


func _retry_encounter() -> void:
	if _transition_in_progress:
		return
	_defeat_load_open = false
	_reset_lab(false, true)


func _open_defeat_load_choices() -> void:
	if _library_test: return
	var restart: Callable = in_place_context.get("restartBattleSession", Callable())
	if restart.is_valid() and not _transition_in_progress and Combat.outcome(_state) == "defeat":
		restart.call_deferred()
		return
	if (
		_transition_in_progress
		or _authored_encounter == null
		or Combat.outcome(_state) != "defeat"
	):
		return
	_defeat_load_open = true
	_result_load_feedback.text = ""
	_refresh_result_overlay()


func _close_defeat_load_choices() -> void:
	if _transition_in_progress or not _defeat_load_open:
		return
	_defeat_load_open = false
	_refresh_result_overlay()


func _refresh_defeat_load_choices() -> void:
	if _library_test: return
	if _result_load_buttons.size() != EmberExploreState.MANUAL_SLOT_COUNT + 1:
		return
	var progress := get_node_or_null("/root/EmberExploreProgress") as EmberExploreState
	for slot in EmberExploreState.MANUAL_SLOT_COUNT:
		var metadata := progress.slot_metadata(slot) if progress != null else {}
		var button := _result_load_buttons[slot]
		button.text = _save_choice_text("Слот %d" % (slot + 1), metadata)
		button.disabled = _transition_in_progress or not bool(metadata.get("exists", false))
	var autosave_metadata := progress.autosave_metadata() if progress != null else {}
	var autosave_button := _result_load_buttons[EmberExploreState.MANUAL_SLOT_COUNT]
	autosave_button.text = _save_choice_text("Автосейв", autosave_metadata)
	autosave_button.disabled = (
		_transition_in_progress or not bool(autosave_metadata.get("exists", false))
	)


func _save_choice_text(title: String, metadata: Dictionary) -> String:
	if not bool(metadata.get("exists", false)):
		return "%s · пусто" % title
	var saved_at := str(metadata.get("savedAtText", "")).replace("T", " ")
	if saved_at.length() > 16:
		saved_at = saved_at.left(16)
	var migration := " · будет обновлён с v1" if bool(metadata.get("migrationPending", false)) else ""
	return "%s · %s · герои %d/%d · %s%s" % [
		title,
		str(metadata.get("mapId", "локация")),
		int(metadata.get("aliveCount", 0)),
		int(metadata.get("partyCount", 0)),
		saved_at,
		migration,
	]


func _focus_first_defeat_save() -> void:
	for button in _result_load_buttons:
		if button.visible and not button.disabled:
			button.grab_focus()
			return
	_result_load_back.grab_focus()


func _load_defeat_save(save_kind: String, slot: int) -> void:
	if _library_test: return
	if (
		_transition_in_progress
		or _authored_encounter == null
		or Combat.outcome(_state) != "defeat"
	):
		return
	var progress := get_node_or_null("/root/EmberExploreProgress") as EmberExploreState
	if progress == null:
		_result_load_feedback.text = "Хранилище сохранений недоступно."
		return
	_transition_in_progress = true
	_set_result_buttons_disabled(true)
	await _fade_out()
	var error := EmberCombatTransition.load_save(
		get_tree(), progress, save_kind, slot
	)
	if error == OK:
		return
	_transition_in_progress = false
	_result_load_feedback.text = (
		"Сохранение не найдено."
		if error == ERR_FILE_NOT_FOUND
		else "Не удалось загрузить сохранение (код %d)." % error
	)
	_set_result_buttons_disabled(false)
	await _fade_in()
	_focus_first_defeat_save()


func _open_pause_menu() -> void:
	if _pause_overlay == null or _pause_overlay.visible or _transition_in_progress:
		return
	var focus := get_viewport().gui_get_focus_owner()
	_pause_focus = weakref(focus) if focus != null else null
	_pause_overlay.visible = true
	get_tree().paused = true
	_pause_resume.call_deferred("grab_focus")


func _close_pause_menu() -> void:
	if _pause_overlay == null:
		return
	_pause_overlay.visible = false
	get_tree().paused = false
	var focus := _pause_focus.get_ref() as Control if _pause_focus != null else null
	_pause_focus = null
	if is_instance_valid(focus) and focus.is_visible_in_tree() and not focus.is_queued_for_deletion():
		focus.grab_focus()
	elif _field_walk_active():
		_focus_walk_field()
	elif not _radial_targeting and _radial_page == "root":
		_focus_first_radial_button.call_deferred()
	elif not _radial_targeting:
		_focus_first_command_button.call_deferred()


func _restart_from_pause() -> void:
	if not _test_run().is_empty():
		if _action_presenting() or entry_transition_active:
			return
		_close_pause_menu()
		_retry_encounter()
		return
	_close_pause_menu()
	_reset_lab()


func _quit_game() -> void:
	get_tree().paused = false
	get_tree().quit()


func _push_console_message(message: String) -> void:
	_console_messages.append(message)
	if _console_messages.size() > 16:
		_console_messages.pop_front()


func _test_run_diagnostics(test_run: Dictionary) -> String:
	return "Сид %d · план v%d · этап %d/%d\n%s · сид встречи %d" % [
		test_run.seed, test_run.layout, test_run.stage, test_run.stages, test_run.room, test_run.battleSeed]


func _restore_test_combat_vitals() -> void:
	if _test_run().is_empty() or _deployment_active or entry_transition_active or _action_presenting() or Combat.outcome(_state) != "active":
		return
	_close_pause_menu()
	var ids := _console_target_ids("heroes")
	for id in ids:
		var unit: Dictionary = _state.units[id]
		unit["hp"] = int(unit.maxHp)
		unit["mp"] = int(unit.maxMp)
	_finish_console_mutation("HP и MP восстановлены у бойцов: %d." % ids.size())


func _console_target_ids(selector: String) -> Array[String]:
	var normalized := selector.strip_edges().to_lower()
	var units := _state.get("units", {}) as Dictionary
	var result: Array[String] = []
	if units.has(normalized):
		result.append(normalized)
		return result
	var wanted_team := ""
	if normalized in ["heroes", "hero", "allies", "герои", "союзники"]:
		wanted_team = "hero"
	elif normalized in ["enemies", "enemy", "враги"]:
		wanted_team = "enemy"
	elif normalized not in ["all", "все"]:
		return result
	for raw_id in units:
		var unit_id := str(raw_id)
		var unit := units[unit_id] as Dictionary
		if wanted_team.is_empty() or str(unit.get("team", "")) == wanted_team:
			result.append(unit_id)
	return result


func _console_set_hp(selector: String, amount: int, add: bool) -> int:
	var ids := _console_target_ids(selector)
	var units := _state.get("units", {}) as Dictionary
	for unit_id in ids:
		var unit := units[unit_id] as Dictionary
		var next_hp := int(unit.get("hp", 0)) + amount if add else amount
		unit["hp"] = clampi(next_hp, 0, int(unit.get("maxHp", next_hp)))
		units[unit_id] = unit
	_state["units"] = units
	return ids.size()


func _console_add_status(selector: String, status_id: String, duration: int) -> int:
	var ids := _console_target_ids(selector)
	var units := _state.get("units", {}) as Dictionary
	for unit_id in ids:
		var unit := units[unit_id] as Dictionary
		var resolved := {"ok": true}
		Combat.StatusRules.set_status(resolved, str(unit_id), status_id, duration, unit.get("statuses", {}))
		if not resolved.get("ok", false): continue
		Combat._apply_unit_effects(unit, resolved)
		units[unit_id] = unit
	_state["units"] = units
	return ids.size()


func _finish_console_mutation(message: String) -> void:
	_clear_selected_action_state()
	_browsed_command_id = ""
	_selection_origin_page = "root"
	_selection_origin_action = ""
	_pending_actor_id = ""
	_manual_move_selected = false
	_pending_cell = Vector2i(-1, -1)
	_move_mode = false
	_push_console_message(message)
	_refresh()


func _submit_console_command(raw_command: String) -> void:
	var command := raw_command.strip_edges()
	if _console_input != null:
		_console_input.clear()
	if command.is_empty():
		return
	var parts := command.split(" ", false)
	var verb := str(parts[0]).to_lower()
	_push_console_message("> %s" % command)
	if verb in ["help", "помощь"]:
		_push_console_message("help · units · kill <id|heroes|enemies> · heal <цель> [HP]")
		_push_console_message("add hp <цель> <HP> · add status <цель> <status> [ходы]")
		_push_console_message("victory · defeat · turn <id> · reset · clear")
		if not _test_run().is_empty():
			_push_console_message("run — сид и этап · refill — HP и MP героев")
		_refresh_log()
		return
	if verb == "run" and not _test_run().is_empty():
		_push_console_message(_test_run_diagnostics(_test_run()))
		_refresh_log()
		return
	if verb == "refill" and not _test_run().is_empty():
		_restore_test_combat_vitals()
		return
	if verb in ["clear", "очистить"]:
		_console_messages.clear()
		_refresh_log()
		return
	if verb in ["reset", "сброс"]:
		_reset_lab()
		_push_console_message("Бой восстановлен из исходных данных.")
		_refresh_log()
		return
	if verb in ["units", "бойцы"]:
		var rows: Array[String] = []
		for raw_id in (_state.get("units", {}) as Dictionary):
			var unit_id := str(raw_id)
			var unit := Combat.unit_definition(_state, unit_id)
			rows.append("%s=%s %d/%d" % [unit_id, str(unit.get("name", unit_id)), int(unit.get("hp", 0)), int(unit.get("maxHp", 0))])
		_push_console_message(" · ".join(rows))
		_refresh_log()
		return
	if verb in ["victory", "победа"]:
		var victory_count := _console_set_hp("enemies", 0, false)
		_finish_console_mutation("Победа: выведено из боя врагов — %d." % victory_count)
		return
	if verb in ["defeat", "поражение"]:
		var defeat_count := _console_set_hp("heroes", 0, false)
		_finish_console_mutation("Поражение: выведено из боя героев — %d." % defeat_count)
		return
	if verb in ["kill", "убить"]:
		var kill_selector := str(parts[1]) if parts.size() > 1 else "enemies"
		var kill_count := _console_set_hp(kill_selector, 0, false)
		if kill_count == 0:
			_push_console_message("Цель не найдена: %s" % kill_selector)
			_refresh_log()
		else:
			_finish_console_mutation("Выведено из боя: %d." % kill_count)
		return
	if verb in ["heal", "лечить"]:
		var heal_selector := str(parts[1]) if parts.size() > 1 else "heroes"
		var heal_ids := _console_target_ids(heal_selector)
		if heal_ids.is_empty():
			_push_console_message("Цель не найдена: %s" % heal_selector)
			_refresh_log()
			return
		if parts.size() > 2 and str(parts[2]).is_valid_int():
			_console_set_hp(heal_selector, int(parts[2]), true)
		else:
			var units := _state.get("units", {}) as Dictionary
			for unit_id in heal_ids:
				var unit := units[unit_id] as Dictionary
				unit["hp"] = int(unit.get("maxHp", 1))
				units[unit_id] = unit
			_state["units"] = units
		_finish_console_mutation("Восстановлено бойцов: %d." % heal_ids.size())
		return
	if verb in ["add", "добавить"] and parts.size() >= 4:
		var kind := str(parts[1]).to_lower()
		var selector := str(parts[2])
		if kind == "hp" and str(parts[3]).is_valid_int():
			var hp_count := _console_set_hp(selector, int(parts[3]), true)
			if hp_count > 0:
				_finish_console_mutation("HP изменено у бойцов: %d." % hp_count)
			else:
				_push_console_message("Цель не найдена: %s" % selector)
				_refresh_log()
			return
		if kind == "status":
			var duration := int(parts[4]) if parts.size() > 4 and str(parts[4]).is_valid_int() else 2
			var status_count := _console_add_status(selector, str(parts[3]).to_lower(), duration)
			if status_count > 0:
				_finish_console_mutation("Статус добавлен бойцам: %d." % status_count)
			else:
				_push_console_message("Цель не найдена: %s" % selector)
				_refresh_log()
			return
	if verb == "turn" and parts.size() > 1:
		var turn_ids := _console_target_ids(str(parts[1]))
		if turn_ids.size() == 1 and int(Combat.unit_definition(_state, turn_ids[0]).get("hp", 0)) > 0:
			var units := _state.get("units", {}) as Dictionary
			var unit := units[turn_ids[0]] as Dictionary
			unit["nextAt"] = -1.0
			units[turn_ids[0]] = unit
			_state["units"] = units
			_finish_console_mutation("Следующий ход: %s." % turn_ids[0])
			return
	_push_console_message("Неизвестная команда или аргументы. Введите help.")
	_refresh_log()


func _set_result_buttons_disabled(disabled: bool) -> void:
	_result_continue.disabled = disabled
	_result_retry.disabled = disabled
	_result_load.disabled = disabled
	for button in _result_load_buttons:
		button.disabled = disabled
	if _result_load_back != null:
		_result_load_back.disabled = disabled
	if not disabled and _defeat_load_open:
		_refresh_defeat_load_choices()


func _fade_in() -> void:
	if _fade_overlay == null:
		return
	_fade_overlay.visible = true
	_fade_overlay.color.a = 1.0
	var tween := create_tween()
	tween.tween_property(_fade_overlay, "color:a", 0.0, 0.22)
	await tween.finished
	_fade_overlay.visible = false


func _fade_out() -> void:
	if _fade_overlay == null:
		return
	_fade_overlay.visible = true
	_fade_overlay.color.a = 0.0
	var tween := create_tween()
	tween.tween_property(_fade_overlay, "color:a", 1.0, 0.22)
	await tween.finished


func _select_mode_metadata(value: String) -> void:
	for index in _mode_picker.item_count:
		if str(_mode_picker.get_item_metadata(index)) == value:
			_mode_picker.select(index)
			return


func _input(event: InputEvent) -> void:
	if _transition_in_progress and _continuous_victory().is_valid():
		get_viewport().set_input_as_handled()
		return
	if _compass_visible():
		_update_compass_device(event)
	if _handle_tactical_camera_input(event):
		get_viewport().set_input_as_handled()
		return
	if _handle_field_walk_input(event):
		get_viewport().set_input_as_handled()
		return
	if _compass_visible():
		if _handle_compass_direct_input(event):
			get_viewport().set_input_as_handled()
			return
	if (_hud_trial_picker != null or _compass_visible()) and _console_input.has_focus() and _cancel_input(event):
		_release_console_focus()
		get_viewport().set_input_as_handled()
		return
	if not _action_presenting():
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.keycode == KEY_ESCAPE):
		return
	if event is InputEventKey or event is InputEventJoypadButton or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		get_viewport().set_input_as_handled()


func _tactical_camera_available() -> bool:
	return is_instance_valid(_external_3d_world) and _is_grid_mode() and _field_view_mode == "3d" \
		and not entry_transition_active and not _transition_in_progress and not _defeat_load_open \
		and (_pause_overlay == null or not _pause_overlay.visible) \
		and (_console_input == null or not _console_input.has_focus()) and Combat.outcome(_state) == "active"


func _focus_tactical_target() -> void:
	var id := _selected_target
	if id.is_empty() or not _radial_targeting:
		id = _compass_inspected if not _compass_inspected.is_empty() else _hovered_unit_id
	if not id.is_empty():
		_external_3d_world.focus_battle_unit(id)


func _handle_tactical_camera_input(event: InputEvent) -> bool:
	if not _tactical_camera_available():
		return false
	var rig := _external_3d_world.get_node_or_null("CameraRig") as OrbitCamera
	if rig == null or not rig.tactical:
		return false
	rig.set_tactical_input_enabled(true)
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed and rig.camera_modifier_active():
		match pad.button_index:
			JOY_BUTTON_A:
				_external_3d_world.follow_active_unit()
				return true
			JOY_BUTTON_X:
				_focus_tactical_target()
				return true
			JOY_BUTTON_Y:
				_show_camera_overview()
				return true
	if event.is_action_pressed(&"battle_camera_follow"):
		_external_3d_world.follow_active_unit()
		return true
	if event.is_action_pressed(&"battle_camera_target"):
		_focus_tactical_target()
		return true
	if event is InputEventMouse:
		# Field GUI owns drag starts and wheel, while a captured drag can cross the HUD.
		if not rig.mouse_drag_active():
			return false
		if event is InputEventMouseButton and event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			return false
	return _external_3d_world.handle_camera_input(event)


func _cell_input_direction(event: InputEvent) -> Vector2i:
	if event.is_action_pressed("ui_left"):
		return Vector2i.LEFT
	if event.is_action_pressed("ui_right"):
		return Vector2i.RIGHT
	if event.is_action_pressed("ui_up"):
		return Vector2i.UP
	if event.is_action_pressed("ui_down"):
		return Vector2i.DOWN
	return Vector2i.ZERO


func _frame_deliberate_aim(cell: Vector2i) -> void:
	if is_instance_valid(_external_3d_world):
		_external_3d_world.frame_tactical_plan(_action_plan, cell)


func _handle_field_walk_input(event: InputEvent) -> bool:
	if not _field_walk_active() or entry_transition_active or _pause_overlay.visible or _console_input.has_focus() or _action_presenting():
		return false
	var key := event as InputEventKey
	var pad := event as InputEventJoypadButton
	var commands := (key != null and key.pressed and not key.echo and key.keycode == KEY_TAB) \
		or (pad != null and pad.pressed and pad.button_index == JOY_BUTTON_RIGHT_SHOULDER)
	if commands and _radial_menu.visible:
		if _radial_has_focus():
			_focus_walk_field()
		else:
			_focus_first_radial_button()
		_refresh_compass_context()
		return true
	if _cancel_input(event):
		if _radial_has_focus():
			_focus_walk_field()
			_refresh_compass_context()
			return true
		if _manual_move_selected:
			_cancel_pending_move()
			return true
		return pad != null # Start owns pause on the gamepad.
	if _radial_has_focus():
		return false
	var direction := _cell_input_direction(event)
	if direction != Vector2i.ZERO:
		var cursor := _hover_cell if Grid.is_inside(_state, _hover_cell) else _pending_cell
		if Grid.is_inside(_state, cursor + direction):
			_on_grid_cell_hovered(cursor + direction)
			_frame_deliberate_aim(cursor + direction)
		return true
	if event.is_action_pressed("ui_accept"):
		if Grid.is_inside(_state, _hover_cell):
			_on_grid_cell_chosen(_hover_cell, "")
		return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if entry_transition_active: return
	var cancel_requested := _cancel_input(event)
	if _action_presenting() and not cancel_requested:
		return
	if _deployment_active:
		if cancel_requested:
			if _deployment_editing and _deployment_selecting_cell:
				_return_deployment_focus()
			get_viewport().set_input_as_handled()
			return
		if _deployment_editing and _deployment_selecting_cell:
			var deployment_direction := _cell_input_direction(event)
			if deployment_direction != Vector2i.ZERO:
				var cursor := _hover_cell
				if not Grid.is_inside(_state, cursor):
					cursor = _deployment_placement.get(
						_deployment_selected_hero_id, Vector2i.ZERO
					)
				if Grid.is_inside(_state, cursor + deployment_direction):
					_on_grid_cell_hovered(cursor + deployment_direction)
				get_viewport().set_input_as_handled()
				return
			if event.is_action_pressed("ui_accept") and Grid.is_inside(_state, _hover_cell):
				_place_selected_hero(_hover_cell)
				get_viewport().set_input_as_handled()
				return
		if _deployment_editing and event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_R:
				_reset_deployment()
			get_viewport().set_input_as_handled()
		return
	if cancel_requested:
		if _pause_overlay != null and _pause_overlay.visible:
			_close_pause_menu()
		elif _defeat_load_open:
			_close_defeat_load_choices()
		elif _console_input != null and get_viewport().gui_get_focus_owner() == _console_input:
			_release_console_focus()
		elif Combat.outcome(_state) == "active" and (
			_radial_targeting or not _lifted_target_id.is_empty()
		):
			_cancel_radial_targeting()
		elif Combat.outcome(_state) == "active" and _radial_page != "root":
			_open_radial_page("root")
		elif Combat.outcome(_state) == "active":
			_open_pause_menu()
		get_viewport().set_input_as_handled()
		return
	if _radial_targeting:
		if event.is_action_pressed("ui_accept") and _self_area(Combat.command_definition(_state, _selected_action)):
			_confirm_action()
			get_viewport().set_input_as_handled()
			return
		var direction := _cell_input_direction(event)
		if direction != Vector2i.ZERO:
			var cursor := _hover_cell if Grid.is_inside(_state, _hover_cell) else (Combat.unit_definition(_state, Combat.current_unit_id(_state)).get("cell", Vector2i.ZERO) as Vector2i)
			if Grid.is_inside(_state, cursor + direction):
				_on_grid_cell_hovered(cursor + direction)
				_frame_deliberate_aim(cursor + direction)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_accept") and Grid.is_inside(_state, _hover_cell):
			_on_grid_cell_chosen(_hover_cell, Grid.action_occupant_id(_state, _selected_action, _hover_cell))
			get_viewport().set_input_as_handled()
			return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if _pause_overlay != null and _pause_overlay.visible:
		return
	if _console_input != null and get_viewport().gui_get_focus_owner() == _console_input:
		return
	if (
		_console_input != null
		and (event.keycode == KEY_QUOTELEFT or event.physical_keycode == KEY_QUOTELEFT or event.unicode == 96)
	):
		if _compass_visible():
			_compass_console_open = true
			_console_panel.show()
		_console_input.grab_focus()
		get_viewport().set_input_as_handled()
		return
	var outcome := Combat.outcome(_state)
	if outcome != "active":
		if (
			event.keycode == KEY_R
			and not _defeat_load_open
			and (outcome == "defeat" or _authored_encounter == null or _library_test)
		):
			_retry_encounter()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ENTER and (outcome == "victory" or _library_test) and _authored_encounter != null:
			_return_from_encounter()
			get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_R:
		_reset_lab()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_M:
		_toggle_move_mode()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_G:
		var actor := Combat.unit_definition(_state, Combat.current_unit_id(_state))
		var guard_id := (
			Combat.HELD_GUARD_COMMAND
			if not Combat.held_target_id(_state, Combat.current_unit_id(_state)).is_empty()
			else "defend"
		)
		if guard_id in Combat.command_ids_for_current_actor(_state, false):
			_select_action(guard_id)
			get_viewport().set_input_as_handled()
		return
	if event.keycode >= KEY_1 and event.keycode <= KEY_9:
		var handled := false
		if _is_grid_mode() and _field_view_mode == "3d":
			handled = _activate_radial_number(int(event.keycode - KEY_0))
		else:
			var index := int(event.keycode - KEY_1)
			var actions := Combat.command_ids_for_current_actor(_state)
			if index < actions.size():
				_select_action(str(actions[index]))
				handled = true
		if handled:
			get_viewport().set_input_as_handled()


func _cancel_input(event: InputEvent) -> bool:
	return event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE)


func _release_console_focus() -> void:
	_console_input.release_focus()
	if _compass_visible():
		_compass_console_open = false
		_console_panel.hide()
	if (_hud_trial_picker == null and not _compass_visible()) or _radial_targeting:
		return
	if _field_walk_active():
		_focus_walk_field()
	elif _radial_page == "root":
		_focus_first_radial_button.call_deferred()
	else:
		_focus_first_command_button.call_deferred()


func _status_text(unit: Dictionary) -> String:
	var names: Array[String] = []
	for raw_id in unit.get("statuses", {}):
		var raw: Variant = unit.get("statuses", {})[raw_id]
		var duration := Combat.StatusRules.remaining(raw)
		if duration > 0:
			names.append("%s %s" % [Combat.status_name(str(raw_id)), Combat.StatusRules.timer_text(raw)])
	return ", ".join(names)


func _element_color(element: String) -> Color:
	return {
		"water": Color("6ed8ff"),
		"cold": Color("a9eeff"),
		"lightning": Color("ffe56b"),
		"fire": Color("ff9a66"),
		"air": Color("a6e8bc"),
		"earth": Color("b9935a"),
		"support": Color("c3b6ff"),
		"duo": Color("f7a6de"),
	}.get(element, COLOR_TEXT)


func _action_color(action: Dictionary) -> Color:
	return action.get("uiColor", _element_color(str(action.get("element", ""))))


func _command_icon(command: Dictionary) -> Texture2D:
	if command.get("techniqueTransform") == "invert_heal":
		return preload("res://assets/ui/compass/command_icons/attack.svg")
	var icon := command.get("icon", null) as Texture2D
	if icon != null:
		return icon
	var icon_id := str(command.get("iconId", ""))
	return ItemVisuals.icon_texture(icon_id, 36) if not icon_id.is_empty() else null


func _unit_color(unit: Dictionary) -> Color:
	return unit.get(
		"battleColor",
		COLOR_HERO if str(unit.get("team", "")) == "hero" else COLOR_ENEMY,
	)


func _panel_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.content_margin_left = 8.0
	style.content_margin_top = 8.0
	style.content_margin_right = 8.0
	style.content_margin_bottom = 8.0
	return style


func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

func _compass_entries(_actor: Dictionary) -> Array[Dictionary]:
	var state := _selection_state()
	var commands := Combat.command_ids_for_current_actor(state, false)
	var attack := ""
	var guard := ""
	var skills := false
	var extras: Array[Dictionary] = []
	var interactions := false
	for command_id in commands:
		var action := Combat.command_definition(state, command_id)
		var group := str(action.get("menuGroup", "basic"))
		if _interaction_command(command_id):
			interactions = true
		elif action.get("effect") == "defend" or command_id == Combat.HELD_GUARD_COMMAND:
			guard = command_id
		elif group in ["skill", "magic"]:
			skills = true
		elif attack.is_empty():
			attack = command_id
		else:
			extras.append(_radial_action_entry(command_id, str(extras.size() + 4)))
	var has_items := not Combat.combat_item_ids(state).is_empty() and Combat.held_target_id(state, Combat.current_unit_id(state)).is_empty()
	var entries: Array[Dictionary] = [
		{"id": "__skills", "label": "Умения", "shortcut": "2", "petal": "skills", "slot": 0, "pad": JOY_BUTTON_Y,
			"reason": "" if skills else "Нет доступных умений"},
		{"id": attack if not attack.is_empty() else "__no_attack", "label": "Атака", "shortcut": "1", "petal": "attack", "slot": 1, "pad": -1,
			"reason": "" if not attack.is_empty() else "Обычная атака недоступна в этом состоянии"},
		{"id": guard if not guard.is_empty() else "__no_guard", "label": "Защита", "shortcut": "G", "petal": "guard", "slot": 2, "pad": -1,
			"reason": "" if not guard.is_empty() else "Защита недоступна в этом состоянии"},
		{"id": "__items", "label": "Предметы", "shortcut": "3", "petal": "items", "slot": 3, "pad": JOY_BUTTON_X,
			"reason": "" if has_items else "Нельзя использовать предметы в этом состоянии" if not Combat.held_target_id(state, Combat.current_unit_id(state)).is_empty() else "В сумке нет боевых расходников"},
	]
	entries.append_array(extras)
	if interactions:
		entries.append({"id": "__interaction", "label": "Взаимодействовать", "shortcut": str(extras.size() + 4),
			"help": "Действия с объектами на поле."})
	return entries


func _style_compass_button(button: Control) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, Compass.button_style(state))
	for property in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(property, Compass.CREAM)


func _compass_entry_reason(entry: Dictionary) -> String:
	var id := str(entry.id)
	var reason := str(entry.get("reason", ""))
	if reason.is_empty() and not id.begins_with("__") and not _can_open_action_targeting(id):
		reason = _command_availability_copy(id, _selection_state())
	return reason


func _activate_compass_entry(entry: Dictionary) -> void:
	if _action_presenting() or entry_transition_active:
		return
	var reason := _compass_entry_reason(entry)
	if not reason.is_empty():
		_compass.notify(reason)
		return
	if entry.has("slot") and _radial_menu.visible and _compass_art() == Compass.Art.REFINED:
		# A command can replace its button immediately with a drawer or the field aim.
		for child in _radial_menu.get_children():
			if child is Compass.Petal and child.joined and child.direction == int(entry.slot):
				_compass_command_feedback.play(child)
				break
	_activate_radial_entry(entry)


func _build_compass_entry(entry: Dictionary) -> void:
	var id := str(entry.id)
	var button: Button
	if entry.has("petal"):
		var petal := Compass.Petal.new()
		petal.art = _compass_art()
		petal.joined = petal.art == Compass.Art.REFINED
		if petal.joined:
			petal.skin = _compass.painted_texture("command-glaze.png")
		elif petal.art >= Compass.Art.POLISHED:
			petal.skin = _compass.painted_texture("petal-polished.png")
		petal.direction = int(entry.slot)
		petal.tint = [Compass.GOLD, Compass.CORAL, Color("b9d1c0"), Compass.BLUE][int(entry.slot)]
		petal.badge = _compass_command_badge(int(entry.pad), str(entry.shortcut))
		petal.size = petal.command_bounds().size if petal.joined else Vector2(124, 96)
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			petal.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		button = petal
		button.set_meta("compass_pad", entry.pad)
		button.set_meta("compass_key", entry.shortcut)
		button.set_meta("compass_slot", entry.slot)
		var graphic := TextureRect.new()
		graphic.position = Vector2(47, 13) if _compass_art() != Compass.Art.ORIGINAL else Vector2(50, 16)
		graphic.size = Vector2(30, 30) if _compass_art() != Compass.Art.ORIGINAL else Vector2(24, 24)
		if petal.joined:
			graphic.size = Vector2(23, 23)
			graphic.position = petal.command_content_center() - Vector2(11.5, 29)
		graphic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		graphic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if petal.joined:
			graphic.texture = _compass.command_icon(str(entry.petal))
		else:
			graphic.texture = _compass.icon(str(entry.petal) + ("_etched" if petal.art >= Compass.Art.POLISHED else ""))
		petal.add_child(graphic)
		var label := Label.new()
		label.position = Vector2(0, 40)
		label.size.x = 124
		if petal.joined:
			label.size.x = petal.size.x
			label.position = petal.command_content_center() - Vector2(label.size.x * 0.5, 8)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.text = str(entry.label)
		label.add_theme_font_override("font", _compass.title_font())
		label.add_theme_font_size_override("font_size", 16 if petal.joined or petal.art == Compass.Art.ORIGINAL else 17)
		label.add_theme_color_override("font_color", Compass.CREAM)
		petal.add_child(label)
	else:
		button = Button.new()
		button.text = "%s · %s" % [entry.shortcut, str(entry.label).replace("\n", " ")]
		button.size = Vector2(258, 37)
		_style_compass_button(button)
	button.name = "CombatRadial_%s" % id.trim_prefix("__").replace(":", "_")
	button.set_meta("combat_command_id", id)
	button.tooltip_text = _compass_entry_reason(entry)
	button.disabled = not button.tooltip_text.is_empty()
	if button.disabled:
		for child in button.get_children():
			child.modulate.a = 0.84 if button is Compass.Petal and button.joined else 0.62
	elif not id.begins_with("__"):
		button.tooltip_text = _compass_ability_summary(Combat.command_definition(_selection_state(), id))
	elif entry.has("help"):
		button.tooltip_text = str(entry.help)
	button.pressed.connect(_activate_compass_entry.bind(entry))
	button.mouse_entered.connect(_browse_radial_entry.bind(entry))
	button.focus_entered.connect(_browse_radial_entry.bind(entry))
	_radial_menu.add_child(button)


func _position_compass_commands() -> void:
	var screen := get_viewport_rect().size
	var art := _compass_art()
	var scale_factor := 0.91 if art == Compass.Art.REFINED else 0.88 if art == Compass.Art.AIRY else 1.0
	var y := maxf(121.0, screen.y * 0.26) if art == Compass.Art.ORIGINAL else screen.y - 248.0 * scale_factor - 94
	_radial_menu.position = Vector2(screen.x - 272.0 * scale_factor - 28, y)
	_radial_menu.scale = Vector2.ONE * scale_factor
	var center := Vector2(136, 116)
	_compass_rose.linked = art == Compass.Art.REFINED
	_compass_rose.texture = null if _compass_rose.linked else _compass.painted_texture("rose-polished.png") if art == Compass.Art.POLISHED else _compass.icon("rose" if art == Compass.Art.ORIGINAL else "rose_art")
	_compass_rose.size = Vector2.ONE * (48 if _compass_rose.linked else 58 if art == Compass.Art.POLISHED else 38)
	_compass_rose.position = center - _compass_rose.size * 0.5
	_radial_menu.move_child(_compass_rose, -1)
	const PETAL_OFFSETS := [Vector2(74, 0), Vector2(153, 69), Vector2(74, 138), Vector2(-5, 69)]
	var extra := 0
	for child in _radial_menu.get_children():
		if not child is Button or child == _radial_confirm:
			continue
		if child.has_meta("compass_slot"):
			child.position = center + child.command_bounds().position if child is Compass.Petal and child.joined else PETAL_OFFSETS[int(child.get_meta("compass_slot"))]
		elif str(child.get_meta("combat_command_id", "")) == "__interaction":
			child.position = Vector2(6, -45)
		else:
			child.position = Vector2(6, (244 if not _lift_finish_menu_active() else 0) + extra * 41)
			extra += 1
	var drawer_height := clampf(screen.y * 0.32, 174, 241)
	var drawer_width := 344.0
	_command_drawer.position = Vector2(screen.x - drawer_width - 24.0, maxf(104.0, screen.y * 0.16))
	_command_drawer.size = Vector2(drawer_width, drawer_height)
	_compass.drawer_detail_top = _command_drawer.position.y + _command_drawer.size.y + 10 if _command_drawer.visible else -1.0
	_compass.fit()


func _compass_glyph(index: int, keyboard: String) -> String:
	if _compass_device == "keyboard":
		return keyboard
	if _compass_device == "playstation":
		return {JOY_BUTTON_A: "×", JOY_BUTTON_B: "○", JOY_BUTTON_X: "□", JOY_BUTTON_Y: "△",
			JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1"}.get(index, keyboard)
	return {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
		JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB"}.get(index, keyboard)


func _compass_cancel_glyph() -> String:
	return _compass_glyph(JOY_BUTTON_B, "Esc")


func _compass_command_badge(index: int, keyboard: String) -> String:
	return "" if index < 0 and _compass_device != "keyboard" else _compass_glyph(index, keyboard)


func _compass_drawer_back() -> String:
	return "Назад" if _compass_art() >= Compass.Art.POLISHED else "Назад · " + _compass_cancel_glyph()


func _update_compass_device(event: InputEvent) -> void:
	var device := _compass_device
	if event is InputEventJoypadButton and event.pressed or event is InputEventJoypadMotion and absf(event.axis_value) > 0.55:
		if event.device != _compass_last_joy or device == "keyboard":
			var pad := Input.get_joy_name(event.device).to_lower()
			device = "playstation" if ("sony" in pad or "playstation" in pad or "dualshock" in pad or "dualsense" in pad or "ps4" in pad or "ps5" in pad) else "xbox"
			_compass_last_joy = event.device
	elif (event is InputEventKey and event.pressed) or (event is InputEventMouseButton and event.pressed):
		device = "keyboard"
	if device == _compass_device:
		return
	_compass_device = device
	for child in _radial_menu.get_children():
		if child is Compass.Petal:
			child.badge = _compass_command_badge(int(child.get_meta("compass_pad")), str(child.get_meta("compass_key")))
			child.queue_redraw()
	_command_drawer_close.text = _compass_drawer_back()
	_refresh_compass_context()


func _handle_compass_direct_input(event: InputEvent) -> bool:
	if entry_transition_active or _deployment_active or _action_presenting() or _console_input.has_focus() or Combat.outcome(_state) != "active":
		return false
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		if _pause_overlay.visible:
			_close_pause_menu()
		else:
			_open_pause_menu()
		return true
	if _pause_overlay.visible:
		return false
	var actor := Combat.unit_definition(_state, Combat.current_unit_id(_state))
	if actor.get("team") != "hero":
		return false
	var detail_key: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I
	var detail_pad: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_X and (_radial_targeting or _radial_page != "root")
	if detail_key or detail_pad:
		_toggle_compass_details()
		return true
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB and _radial_targeting and _targets_unit():
		_cycle_compass_target(-1 if event.shift_pressed else 1)
		return true
	if not event is InputEventJoypadButton or not event.pressed:
		return false
	if event.button_index == JOY_BUTTON_LEFT_SHOULDER and _targets_unit():
		_cycle_compass_target(1)
		return true
	if event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
		_toggle_move_mode()
		return true
	if _radial_targeting or _radial_page != "root" or not _lifted_target_id.is_empty() or not _radial_menu.visible:
		return false
	var focus := get_viewport().gui_get_focus_owner()
	if event.button_index == JOY_BUTTON_A and focus != null and not _radial_menu.is_ancestor_of(focus):
		return false
	for entry in _compass_entries(actor):
		if entry.get("pad", -1) == event.button_index:
			_activate_compass_entry(entry)
			return true
	return false


func _toggle_compass_details() -> void:
	_compass_details = not _compass_details
	_refresh_compass_context()
	_refresh_compass_inspector()


func _cycle_compass_target(step: int) -> void:
	var eligible := _action_target_ids(_selected_action)
	if eligible.is_empty():
		return
	var index := eligible.find(_selected_target)
	index = (0 if step > 0 else eligible.size() - 1) if index < 0 else posmod(index + step, eligible.size())
	_compass_unit_browsed(eligible[index])
	_frame_deliberate_aim(Combat.unit_definition(_state, eligible[index]).get("cell", Combat.INVALID_CELL))


func _compass_unit_browsed(id: String) -> void:
	_compass_inspected = id
	_refresh_compass_inspector()
	if _targets_unit() and id in _action_target_ids(_selected_action):
		_timeline_target(id, false)


func _compass_unit_activated(id: String) -> void:
	if _action_presenting() or entry_transition_active:
		return
	_compass_unit_browsed(id)
	if _targets_unit() and id in _action_target_ids(_selected_action):
		_timeline_target(id, true)
	else:
		_frame_deliberate_aim(Combat.unit_definition(_state, id).get("cell", Combat.INVALID_CELL))
		_compass.select_party(_selected_target if _targets_unit() else "")


func _compass_unit_departed(id: String) -> void:
	if _compass_inspected == id:
		_compass_inspected = ""
		_refresh_compass_inspector()


func _compass_status_glyphs(unit: Dictionary) -> PackedStringArray:
	var glyphs := PackedStringArray()
	for id in unit.get("statuses", {}):
		if Combat.StatusRules.remaining(unit.statuses[id]) > 0:
			var status := Combat.status_definition(str(id))
			glyphs.append(("%s%s" % ["+" if status.get("kind") == "buff" else "−", status.get("icon", "◇")]))
	return glyphs


func _compass_unit(id: String) -> Dictionary:
	var unit := Combat.unit_definition(_state, id).duplicate()
	unit["id"] = id
	unit["displayName"] = unit.get("name", id)
	if unit.get("team") == "enemy":
		var same_name := PackedStringArray()
		for other in _state.units:
			if _state.units[other].get("team") == "enemy" and _state.units[other].get("name") == unit.get("name"):
				same_name.append(str(other))
		if same_name.size() > 1:
			var ordinal := same_name.find(id) + 1
			unit["ordinal"] = ordinal
			unit["displayName"] += " · №" + str(ordinal)
	return unit


func _refresh_compass() -> void:
	if _compass == null:
		return
	if _external_3d_world != null and _uses_field_dock():
		_external_3d_world.set_storybook_art(_compass_art() if _compass_visible() else Compass.Art.ORIGINAL)
	_compass.visible = _compass_visible() and not _deployment_active and Combat.outcome(_state) == "active"
	if not _compass.visible:
		return
	var active := Combat.current_unit_id(_state)
	var active_name := str(_compass_unit(active).get("displayName", ""))
	var warning := _charge_warning.text if _charge_warning.visible else ""
	var field_rule := _authored_encounter.intro_text if _authored_encounter != null else ""
	_compass.present_turn(_authored_encounter.display_name if _authored_encounter != null else _title_label.text, active_name, warning, field_rule)
	var party: Array[Dictionary] = []
	var ids: Array[String] = _active_hero_ids_snapshot.duplicate()
	for raw_id in _state.get("units", {}):
		if _state.units[raw_id].get("team") == "hero" and str(raw_id) not in ids:
			ids.append(str(raw_id))
	for id in ids:
		var unit := _compass_unit(id)
		if unit.get("team") != "hero":
			continue
		unit["statusGlyphs"] = _compass_status_glyphs(unit)
		unit["statusDetail"] = _status_icon_text(unit)
		party.append(unit)
	_compass.present_party(party, active, _action_target_ids(_selected_action) if _targets_unit() else [], _selected_target)
	_refresh_compass_queue(active)
	_refresh_compass_context()
	_refresh_compass_inspector()


func _refresh_compass_queue(active: String) -> void:
	var entries: Array[Dictionary] = []
	var pending: Dictionary = _state.get("charges", {}).duplicate()
	var action := _planned_timeline_action() if _radial_targeting else ""
	var forecast: bool = not action.is_empty() and _state.units.has(active)
	var timeline := Combat.timeline(_state, 7 if forecast else 8, action if forecast else "",
		_action_plan.get("waitingInitiative", {}) if forecast else {}, _action_plan.get("timing", {}) if forecast else {})
	if forecast:
		timeline.push_front({"unitId": active, "at": _state.units[active].get("nextAt", 0)})
	for turn in timeline:
		var id := str(turn.unitId)
		var unit := _compass_unit(id)
		var threat: Dictionary = pending.get(id, {})
		pending.erase(id)
		entries.append({"id": id, "name": unit.displayName, "team": unit.team, "templateId": unit.get("templateId", id),
			"at": turn.at, "ordinal": unit.get("ordinal", 0), "prepared": str(turn.get("preparedName", threat.get("name", "")))})
	_compass.present_queue(entries, forecast)


func _refresh_compass_inspector() -> void:
	if not _compass_visible() or not _compass.visible:
		return
	var id := _compass_inspected if not _compass_inspected.is_empty() else _hovered_unit_id
	if id.is_empty() and _radial_targeting:
		id = _selected_target
	if id.is_empty():
		_compass.inspect({}, "")
		return
	var unit := _compass_unit(id)
	if not unit.has("team"):
		_compass.inspect({}, "")
		return
	var lines := PackedStringArray(["HP %d / %d    MP %d / %d" % [unit.get("hp", 0), unit.get("maxHp", 0), unit.get("mp", 0), unit.get("maxMp", 0)]])
	var status := _status_icon_text(unit)
	if not status.is_empty():
		lines.append("Состояния · " + status)
	for row in Combat.ReactionRules.sources(unit):
		match row.kind:
			"barrier": lines.append("%s · осталось %d HP" % [Combat.status_name(row.statusId), row.remaining])
			"cover":
				var protected := Combat.unit_definition(_state, str(row.get("protectedId", "")))
				lines.append("Перехват · защищён: %s · зарядов %d" % [protected.get("name", "—"), row.remaining])
			"counter": lines.append("Ответ · дальность %d · зарядов %d" % [row.range, row.remaining])
	for row in Combat.ReactionRules.cover_sources(_state, unit):
		var defender := Combat.unit_definition(_state, str(row.ownerId))
		lines.append("Прикрывает %s · зарядов %d" % [defender.get("name", "—"), row.remaining])
	if unit.get("team") == "enemy":
		var known := Combat.observed_resistances(_state, "hero", id, "damage")
		var rows := {"Слабости": [], "Сопротивления": [], "Иммунитеты": []}
		for element in known:
			var value := int(known[element])
			if value == 0:
				continue
			var category := "Иммунитеты" if value >= 100 else ("Слабости" if value < 0 else "Сопротивления")
			rows[category].append(_damage_element_name(str(element)))
		for heading: String in rows:
			if not rows[heading].is_empty():
				lines.append("%s · %s" % [heading, ", ".join(PackedStringArray(rows[heading]))])
		if known.is_empty() and _compass_details:
			lines.append("Стихийная защита пока не раскрыта")
		var prepared: Dictionary = _state.get("charges", {}).get(id, {})
		if not prepared.is_empty():
			lines.append("Угроза · " + str(prepared.get("name", "")))
	var perceived := Combat.perceived_status_target(_state, "hero", unit)
	lines.append_array(_status_resistance_labels(perceived.get("statusResistances", {})))
	if _compass_details:
		lines.append_array(_status_details(unit))
	_compass.inspect(unit, "\n".join(lines))


func _damage_element_name(element: String) -> String:
	var names := {"physical": "Без стихии", "fire": "Огонь", "water": "Вода", "cold": "Холод", "lightning": "Молния", "air": "Воздух", "earth": "Земля", "duo": "Парное воздействие"}
	return str(names.get(element, ""))



func _status_details(unit: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	if unit.get("controlRelief", false):
		lines.append("Передышка · жёсткий контроль не действует до нормального действия.")
	for id in unit.get("statuses", {}):
		var definition := Combat.status_definition(str(id))
		var removal := "Рассеивание" if definition.get("kind") == "buff" else "Очищение"
		var remaining: Variant = unit.statuses[id]
		var duration := Combat.StatusRules.timer_text(remaining)
		if not remaining is Array:
			duration += " х."
		lines.append("%s · %s · %s · %s" % [definition.get("name", id), duration, definition.get("description", ""), removal])
	return lines


func _attack_traits(action: Dictionary) -> String:
	var parts := PackedStringArray()
	if int(action.get("power", 0)) > 0:
		var physical: bool = action.get("attackChannel") == "physical" or (action.get("attackChannel", "legacy") == "legacy" and action.get("element") == "physical")
		parts.append("Физический" if physical else "Магический")
		var element := _damage_element_name(str(action.get("element", "physical")))
		if not element.is_empty():
			parts.append(element)
	if action.get("requiresCasting", false):
		parts.append("Произнесение")
	return " · ".join(parts)


func _compass_ability_summary(action: Dictionary) -> String:
	var target := str(action.get("target", ""))
	var label: String = {"enemy": "противник", "ally": "союзник", "self": "на себя", "cell": "клетка"}.get(target, "цель на поле")
	var line := "%s · дальность %d" % [label.capitalize(), int(action.get("range", 0))]
	var area := str(action.get("areaShape", ""))
	if area in ["radius", "line", "cone", "cross"]:
		var shape: String = {"radius": "область", "line": "линия", "cone": "конус", "cross": "крест"}.get(area)
		line += " · " + shape
	var traits := _attack_traits(action)
	var sources: Array = action.get("techniqueSources", [])
	if not sources.is_empty():
		line += "\n" + ", ".join(PackedStringArray(sources))
	var hint := str(action.get("hint", "")).strip_edges()
	var rows := PackedStringArray()
	if not hint.is_empty():
		rows.append(hint)
	rows.append(line)
	if not traits.is_empty():
		rows.append(traits)
	return "\n".join(rows)


func _refresh_compass_context() -> void:
	if not _compass_visible() or not _compass.visible:
		return
	var actor := Combat.unit_definition(_state, Combat.current_unit_id(_state))
	var user_turn: bool = actor.get("team") == "hero" and not _action_presenting() and not entry_transition_active
	var field_walk := _field_walk_active()
	var walking := _moving_on_field()
	var key := _compass_glyph(JOY_BUTTON_RIGHT_SHOULDER, "M")
	var title := ""
	var plan := ""
	var detail := ""
	var reaction := ""
	var invalid := false
	var action_icon: Texture2D
	var remaining := Combat.StatusRules.movement_budget(actor)
	var nominal := Combat.StatusRules.movement_points(Combat.StatusRules.stat(actor, "moveRange"))
	var blocked := maxi(0, nominal - remaining)
	var planned_cost := 0
	var move_restriction := Combat.StatusRules.movement_block_reason(actor)
	if _manual_move_selected:
		var field: Dictionary = _plan_context("__move").movementField
		planned_cost = int(field.costs.get(_pending_cell, 0))
		remaining = maxi(0, remaining - planned_cost)
		plan = "План · %s → %s\nВступит в силу вместе с действием." % [Grid.cell_label(actor.cell), Grid.cell_label(_pending_cell)]
	if walking:
		title = "Ходьба"
		if not move_restriction.is_empty():
			detail = move_restriction
		if Grid.is_inside(_state, _hover_cell):
			invalid = not _action_plan.get("ok", false)
			detail = str(_action_plan.get("reason", "")) if invalid else "Остановка · " + Grid.cell_label(_action_plan.destination)
			if not invalid:
				planned_cost = int(_action_plan.get("movementCost", planned_cost))
	elif _lift_finish_menu_active():
		title = "Подъём запланирован"
		detail = "Выбери, чем закончить действие."
	else:
		var id := _selected_action if not _selected_action.is_empty() else _browsed_command_id
		if not id.is_empty() and not id.begins_with("__"):
			var action := Combat.command_definition(_selection_state(), id)
			title = str(_radial_action_entry(id, "").label)
			action_icon = _command_icon(action)
			if action_icon == null:
				action_icon = _compass.icon("skills" if action.get("menuGroup") in ["skill", "magic"] else "guard" if action.get("effect") == "defend" else "attack")
			detail = _compass_ability_summary(action)
			var reason := _command_availability_copy(id, _selection_state()) if not _can_open_action_targeting(id) else ""
			if _radial_targeting and (Grid.is_inside(_state, _hover_cell) or _self_area(action)):
				if not _action_plan.get("ok", false):
					reason = str(_action_plan.get("reason", "Цель недоступна"))
				elif _action_plan.get("fallbackDefend", false):
					detail = "Цель вне досягаемости. Подход закончится Защитой."
				else:
					var application: Vector2i = _action_plan.get("applicationCell", Combat.INVALID_CELL)
					var target_name := str(Combat.unit_definition(_state, _selected_target).get("name", ""))
					var labels: PackedStringArray = _action_plan.get("elementalIntent", {}).get("labels", PackedStringArray())
					detail = "Цель · " + (target_name if not target_name.is_empty() else Grid.cell_label(application))
					var traits := _attack_traits(action)
					if not traits.is_empty():
						detail += "\n" + traits
					if Combat.action_moves_actor(action):
						var kind := str(_current_preview.get("actorRelocationKind", "jump"))
						var travel: String = {"jump": "Прыжок", "dash": "Рывок", "teleport": "Телепортация"}.get(kind, "Перемещение")
						detail = "%s · %s → %s" % [travel, Grid.cell_label(_current_preview.get("approachAttackPosition", actor.cell)), Grid.cell_label(_action_plan.destination)]
					if not _manual_move_selected and int(_action_plan.get("movementCost", 0)) > 0:
						detail += "\nПодход · %d MOV" % int(_action_plan.movementCost)
					if not labels.is_empty():
						if _compass_art() == Compass.Art.REFINED:
							reaction = "Реакция · " + " · ".join(labels)
						else:
							detail += "\n" + " · ".join(labels)
					var statuses: PackedStringArray = _action_plan.get("statusIntent", PackedStringArray())
					if not statuses.is_empty():
						detail += "\nПри срабатывании · " + " / ".join(statuses)
					var protection: PackedStringArray = _action_plan.get("defenseIntent", PackedStringArray())
					if not protection.is_empty():
						detail += "\n" + "\n".join(protection)
					for waiting_id in _action_plan.get("conditionalInitiative", {}):
						var unit := Combat.unit_definition(_state, str(waiting_id))
						var estimated: Dictionary = _action_plan.conditionalInitiative[waiting_id]
						var now := float(actor.get("nextAt", 0.0))
						detail += "\nЕсли эффект пройдёт · %s %.0f → %.0f" % [unit.name, float(unit.nextAt) - now, float(estimated.at) - now]
			if _compass_details or _command_drawer.visible:
				var conditions := str(action.get("requirements", ""))
				if not conditions.is_empty():
					detail += "\n" + conditions
				var planned := _planned_timeline_action() if _radial_targeting else id
				var timing: Dictionary = _action_plan.get("timing", {}) if _radial_targeting else {}
				if timing.is_empty():
					timing = Combat.action_initiative(_state, planned)
				if not timing.is_empty():
					detail += "\nВосстановление · %.0f" % timing.recovery
					if float(timing.preparation) > 0.0:
						detail += "\nВыпуск через %.0f · следующий ход через %.0f*" % [timing.preparation, float(timing.preparation) + float(timing.recovery)]
					if float(timing.partner) > 0.0:
						detail += " · Напарник +%.0f" % timing.partner
					var modifiers := _timing_sources(timing)
					if not modifiers.is_empty():
						detail += "\n" + modifiers
					if float(timing.preparation) > 0.0:
						detail += "\n* При текущих поправках."
					for waiting_id in _action_plan.get("waitingInitiative", {}):
						var waiting := Combat.unit_definition(_state, str(waiting_id))
						var revised: Dictionary = _action_plan.waitingInitiative[waiting_id]
						var now := float(actor.get("nextAt", 0.0))
						detail += "\n%s · ход через %.0f → %.0f" % [waiting.name, float(waiting.nextAt) - now, float(revised.at) - now]
			if not reason.is_empty():
				detail = reason + ("\n" + detail if _compass_details else "")
				invalid = true
	var prompt := ""
	if user_turn and field_walk:
		prompt = "Tab  Команды · ЛКМ / Enter  Клетка" if _compass_device == "keyboard" else key + "  Команды · ✚ / " + _compass_glyph(JOY_BUTTON_A, "Enter") + "  Клетка"
	elif user_turn and (_radial_targeting or _radial_page != "root"):
		prompt = _compass_cancel_glyph() + "  Назад"
		if _radial_targeting:
			prompt = _compass_glyph(JOY_BUTTON_A, "ЛКМ") + "  Подтвердить  ·  " + prompt
		if not walking and not title.is_empty():
			prompt = _compass_glyph(JOY_BUTTON_X, "I") + "  Детали  ·  " + prompt
		if _targets_unit():
			prompt = _compass_glyph(JOY_BUTTON_LEFT_SHOULDER, "Tab") + "  Цель  ·  " + prompt
	_compass.select_party(_selected_target if _targets_unit() else "")
	var legend := _compass_legend(user_turn, action_icon != null)
	var move_caption := "%s · Шаг" % key if _compass_art() != Compass.Art.ORIGINAL else "%s · %d MOV" % [key, remaining]
	if not _manual_move_selected and _radial_targeting and _action_plan.get("ok", false):
		planned_cost = int(_action_plan.get("movementCost", planned_cost))
	_compass.present_context(title, action_icon, plan, detail, invalid, {"move": move_caption,
		"points": Vector3i(nominal, planned_cost, blocked), "showMoveBudget": user_turn,
		"canMove": user_turn and not walking and move_restriction.is_empty() and _lifted_target_id.is_empty() and Combat.held_target_id(_state, Combat.current_unit_id(_state)).is_empty(),
		"canUnstage": user_turn and _manual_move_selected and _lifted_target_id.is_empty(),
		"unstage": _compass_cancel_glyph() + "  ·  Снять план" if field_walk and not _radial_has_focus() else "Снять план",
		"prompt": prompt, "legend": legend, "reaction": reaction,
		"commandTop": _radial_menu.position.y if _radial_menu.visible and not _lift_finish_menu_active() else INF})


func _timing_sources(timing: Dictionary) -> String:
	var lines := PackedStringArray()
	var labels: Dictionary = preload("res://scripts/prototypes/ember_combat_time_modifiers.gd").PARAMETERS
	for group in ["sources", "partnerSources"]:
		for row: Dictionary in timing.get(group, []):
			var values := PackedStringArray()
			if int(row.get("flat", 0)) != 0:
				values.append("%+d" % int(row.flat))
			if int(row.get("percent", 0)) != 0:
				values.append("%+d%%" % int(row.percent))
			if not values.is_empty():
				var prefix := "Напарник · " if group == "partnerSources" else ""
				lines.append("%s%s · %s %s" % [prefix, row.get("sourceName", ""), labels[row.parameter], " ".join(values)])
	return "\n".join(lines)


func _compass_legend(user_turn: bool, has_details: bool) -> Array:
	var entries: Array = []
	var polished := _compass_art() >= Compass.Art.POLISHED
	var legal_preview := bool(_action_plan.get("ok", false))
	var field_walk := _field_walk_active()
	var keyboard := _compass_device == "keyboard"
	var select_key := _compass_glyph(JOY_BUTTON_A, "ЛКМ")
	if user_turn and field_walk:
		if _radial_has_focus():
			entries.append([_compass_glyph(JOY_BUTTON_A, "Enter"), "Команда", "active"])
			entries.append([_compass_cancel_glyph(), "К полю"])
		else:
			entries.append(["ЛКМ / Enter" if keyboard else "✚ / " + select_key, "Клетка",
				"active" if legal_preview else "blocked" if Grid.is_inside(_state, _hover_cell) else "normal"])
			entries.append([_compass_glyph(JOY_BUTTON_RIGHT_SHOULDER, "Tab"), "Команды", "active"])
			if keyboard and not _manual_move_selected:
				entries.append(["Esc", "Пауза"])
		if keyboard:
			entries.append(["ПКМ / СКМ", "Камера"])
		else:
			entries.append(["R / L3", "Камера"])
			entries.append(["Options" if _compass_device == "playstation" else "Menu", "Пауза"])
		return entries
	if user_turn:
		if polished and _radial_targeting:
			entries.append(["Стрелки" if _compass_device == "keyboard" else "✚", "Клетка"])
		if _targets_unit():
			entries.append([_compass_glyph(JOY_BUTTON_LEFT_SHOULDER, "Tab"), "Цель", "active"])
		if _radial_targeting:
			if polished and _compass_device == "keyboard":
				select_key = "ЛКМ / Enter"
			entries.append([select_key, "Запланировать" if polished and _move_mode else "Подтвердить", "active" if legal_preview else "blocked"])
		elif _radial_page != "root":
			entries.append([select_key, "Выбрать", "active"])
		if has_details and not _move_mode:
			entries.append([_compass_glyph(JOY_BUTTON_X, "I"), "Детали"])
		if _radial_targeting or _radial_page != "root":
			entries.append([_compass_cancel_glyph(), "Назад"])
		elif _lift_finish_menu_active():
			entries.append(["1–3" if _compass_device == "keyboard" else "✚", "Завершить подъём"])
	if _compass_device != "keyboard" or not (_radial_targeting or _radial_page != "root"):
		entries.append(["Esc" if _compass_device == "keyboard" else "Options" if _compass_device == "playstation" else "Menu", "Пауза"])
	if polished and _compass_device == "keyboard" and not _radial_targeting and _radial_page == "root":
		entries.append(["ПКМ / СКМ", "Камера"])
	return entries
