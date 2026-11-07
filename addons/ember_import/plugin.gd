@tool
extends EditorPlugin

const TerrainCacheExport = preload("res://addons/ember_import/ember_terrain_cache_export.gd")
var _terrain_cache_export: EditorExportPlugin

const EmberToolsDock = preload("res://addons/ember_import/ember_tools_dock.gd")
const EmberVoxelObjectLibrary = preload("res://addons/ember_import/ember_voxel_object_library_panel.gd")
const EditorPreparation = preload("res://addons/ember_import/ember_editor_preparation.gd")
var _editor_preparation
const ObjectBrush = preload("res://addons/ember_import/ember_voxel_object_brush.gd")
const DetailBrush = preload("res://addons/ember_import/ember_detail_brush.gd")
var _detail_brush: Node
var _object_brush: Node
var _object_brush_button: Button
const EmberVoxelPropGizmo = preload("res://addons/ember_import/ember_voxel_prop_gizmo.gd")
const EmberStandaloneTriggerGizmo = preload("res://addons/ember_import/ember_standalone_trigger_gizmo.gd")
const EmberObjectInspector = preload("res://addons/ember_import/ember_object_inspector_plugin.gd")
const EmberCameraRigInspector = preload("res://addons/ember_import/ember_camera_rig_inspector_plugin.gd")
const EmberBattlefieldInspector = preload("res://addons/ember_import/ember_battlefield_inspector_plugin.gd")
const EmberVoxelSurfaceInspector = preload("res://addons/ember_import/ember_voxel_surface_inspector_plugin.gd")
const EmberVoxelSurfaceInspectorPanel = preload("res://addons/ember_import/ember_voxel_surface_inspector_panel.gd")
const EmberBattlefieldTileLibraryInspector = preload("res://addons/ember_import/ember_battlefield_tile_library_inspector_plugin.gd")
const EmberEncounterInspector = preload("res://addons/ember_import/ember_encounter_inspector_plugin.gd")
const EmberBattlefieldActions = preload("res://addons/ember_import/ember_battlefield_editor_actions.gd")
const EmberBattlefieldPainter = preload("res://addons/ember_import/ember_battlefield_3d_painter.gd")
const EmberWorldSurfaceSelectorScript = preload("res://addons/ember_import/ember_world_surface_selector.gd")
const WorldEditor = preload("res://addons/ember_import/ember_world_editor.gd")
const WaterPreviewDebugger = preload("res://addons/ember_import/ember_water_preview_debugger.gd")
var _water_preview_debugger: EditorDebuggerPlugin
var _world_editor: Node
var _world_editor_toolbar: Control
var _world_editor_sidebar: Control
var _world_editor_dock: EditorDock
var _world_editor_dock_added := false
const EmberVoxelSculptModel = preload("res://addons/ember_import/ember_voxel_sculpt_model.gd")
const EmberInspectorActions = preload("res://addons/ember_import/ember_object_inspector_actions.gd")
const EmberGraphWorkspace = preload("res://addons/ember_import/ember_graph_workspace.gd")
var _mechanism_workspace: Window
var _mechanism_world_wires: HBoxContainer
var _mechanism_inspector: VBoxContainer
var _mechanism_dock: EditorDock
var _mechanism_dock_added := false
var _story_authoring_dialog: ConfirmationDialog
const COMBAT_LAB_SCENE := "res://scenes/combat_lab.tscn"
const COMBAT_ARENA_E2_SCENE := "res://scenes/combat/arenas/colored_crossing.tscn"
const COMBAT_ARENA_E3_SCENE := "res://scenes/combat/arenas/thaw_keeper.tscn"
const SURFACE_MAIN_SCREEN := "Surface Canvas"
const SURFACE_WORKSPACE_NODE := "EmberSurfaceCanvasWorkspace"
var _voxel_object_toolbar: HBoxContainer
const GRAPH_LAYOUT_SECTION := "EmberGraph"
const GRAPH_LAYOUT_WORKSPACE := "workspace_layout"

var _dock: VBoxContainer
var _object_library
var _generation_panel
var _generation_initialization_pending := false
var _generation_next_recipe: Resource
var _voxel_gizmo: EditorNode3DGizmoPlugin
var _trigger_gizmo: EditorNode3DGizmoPlugin
var _walk_surface_gizmo: EditorNode3DGizmoPlugin
var _walk_surface_panel: Control
var _object_inspector: EditorInspectorPlugin
var _camera_rig_inspector: EditorInspectorPlugin
var _battlefield_inspector: EditorInspectorPlugin
var _voxel_surface_inspector: EditorInspectorPlugin
var _battlefield_tile_library_inspector: EditorInspectorPlugin
var _encounter_inspector: EditorInspectorPlugin
var _battlefield_paint_actions: EmberBattlefieldEditorActions
var _battlefield_painter: EmberBattlefield3DPainter
var _battlefield_toolbar: Control
var _world_surface_selector: RefCounted
var _world_surface_toolbar: Control
var _interact_actions: EmberObjectInspectorActions
var _graph_workspace: EmberGraphWorkspace
var _last_selected_voxel: EmberVoxelProp
var _last_duplicate_step := Vector3.ZERO
var _last_selected_trigger: EmberInteract
var _compact_map_panel: VBoxContainer
var _placement_bottom_button: Button
var _shape_bottom_button: Button
var _duplicate_bottom_button: Button
var _split_bottom_button: Button
var _conversion_bottom_button: Button
var _material_pattern_bottom_button: Button
var _compact_extension_dialog: ConfirmationDialog


func _enter_tree() -> void:
	_terrain_cache_export = TerrainCacheExport.new()
	add_export_plugin(_terrain_cache_export)
	if DisplayServer.get_name() != "headless":
		_editor_preparation = EditorPreparation.new()
		_editor_preparation.theme = EditorInterface.get_editor_theme()
		EditorInterface.get_base_control().add_child(_editor_preparation)
	add_tool_menu_item("Ember: Новая voxel-форма…", _new_voxel_shape)
	add_tool_menu_item("Ember: Новая компактная карта…", _new_compact_map)
	add_tool_menu_item("Ember: Точная voxel-расстановка…", _place_voxel_selection)
	name = "EmberImportPlugin"
	_voxel_object_toolbar = HBoxContainer.new()
	var object_library := Button.new()
	object_library.text = "Объекты"
	object_library.tooltip_text = "Открыть нижнюю полку voxel-объектов."
	object_library.pressed.connect(_open_voxel_object_library)
	_voxel_object_toolbar.add_child(object_library)
	var create_shape := Button.new()
	create_shape.text = "+ Форма"
	create_shape.tooltip_text = "Создать новую простую voxel-форму и открыть её в Canvas."
	create_shape.pressed.connect(_new_voxel_shape)
	_voxel_object_toolbar.add_child(create_shape)
	var edit_object := Button.new()
	edit_object.name = "OpenSelectedCanvas"
	edit_object.text = "Редактировать в Canvas"
	edit_object.tooltip_text = "Один объект — лепить и красить; несколько — расположить и соединить в одном Canvas. Общий исходник не меняется."
	edit_object.pressed.connect(_open_selected_canvas)
	_voxel_object_toolbar.add_child(edit_object)
	var place_object := Button.new()
	place_object.text = "Точная расстановка…"
	place_object.tooltip_text = "Координаты и смещения в voxel, pivot, привязка и поворот выбранного объекта или сборки."
	place_object.pressed.connect(_place_voxel_selection)
	_voxel_object_toolbar.add_child(place_object)
	var more := MenuButton.new()
	more.text = "Ещё…"
	more.tooltip_text = "Преобразование простой формы и разрезание большого voxel-объекта."
	more.get_popup().add_item("Форму в voxel…",0)
	more.get_popup().add_item("Разрезать на секции…",1)
	more.get_popup().add_separator()
	more.get_popup().add_item("Собрать в группу",2)
	more.get_popup().add_item("Разгруппировать",3)
	more.get_popup().add_item("Дублировать со смещением…",4)
	more.get_popup().add_item("Повторить дублирование",5)
	more.get_popup().add_item("Склеить voxel-детали…",8)
	more.get_popup().add_item("Разобрать склейку…",9)
	more.get_popup().add_item("Обновить воксели сцены",10)
	more.get_popup().add_separator()
	more.get_popup().add_item("Поверхность прохода…",6)
	more.get_popup().add_check_item("Показать поверхности прохода",7)
	more.get_popup().set_item_checked(more.get_popup().get_item_index(7), true)
	more.get_popup().id_pressed.connect(func(id: int):
		if id == 0:
			_convert_voxel_form()
		elif id == 1:
			_split_voxel_object()
		elif id == 6:
			_walk_surface_selected()
		elif id in [8,9]:
			_open_selected_canvas(id == 9)
		elif id == 10:
			make_bottom_panel_item_visible(_dock)
			_dock.refresh_scene_voxels()
		elif id == 7:
			var index := more.get_popup().get_item_index(7)
			var enabled := not more.get_popup().is_item_checked(index)
			more.get_popup().set_item_checked(index, enabled)
			_walk_surface_gizmo.set("show_surfaces", enabled)
			var root := EditorInterface.get_edited_scene_root()
			if root != null:
				for node in root.find_children("*", "StaticBody3D", true, false):
					node.update_gizmos()
		else:
			_scene_assembly_command(id)
	)
	_voxel_object_toolbar.add_child(more)
	add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _voxel_object_toolbar)
	_object_brush = ObjectBrush.new()
	add_child(_object_brush)
	_detail_brush = DetailBrush.new()
	add_child(_detail_brush)
	_object_brush_button = Button.new()
	_object_brush_button.text = "Кисть объектов…"
	_object_brush_button.pressed.connect(_open_object_brush_settings)
	_voxel_object_toolbar.add_child(_object_brush_button)
	_object_brush.changed.connect(func() -> void:
		_object_brush_button.text = "Кисть: %s…" % _object_brush.model_id.trim_prefix("vox_").left(18) if _object_brush.active else "Кисть объектов…"
		_object_brush_button.tooltip_text = "Активна: %s · ЛКМ/мазок · Esc выключает" % _object_brush.model_id if _object_brush.active else "Выберите объект в библиотеке → Расставлять кистью"
		if is_instance_valid(_world_editor) and not _object_brush.active:
			_world_editor.close_object_brush_panel()
	)
	_object_brush.stroke_committed.connect(func(count: int) -> void:
		if is_instance_valid(_object_library):
			_object_library.show_status("Кисть: добавлено %d · Ctrl+Z отменяет весь мазок · максимум 256 за мазок." % count)
	)
	_configure_fullscreen_playtest()
	add_tool_menu_item("Ember: Open Combat Lab", _open_combat_lab)
	add_tool_menu_item("Ember: Open Combat Content", _open_combat_content)
	add_tool_menu_item("Ember: Игровые системы", _open_game_systems)
	add_tool_menu_item("Ember: Open Loot Library", _open_loot_library)
	add_tool_menu_item("Ember: Run Combat Lab", _run_combat_lab)
	add_tool_menu_item("Ember: Open Battle Arena · E2", _open_combat_arena_e2)
	add_tool_menu_item("Ember: Open Battle Arena · E3", _open_combat_arena_e3)
	_voxel_gizmo = EmberVoxelPropGizmo.new()
	add_node_3d_gizmo_plugin(_voxel_gizmo)
	_trigger_gizmo = EmberStandaloneTriggerGizmo.new()
	add_node_3d_gizmo_plugin(_trigger_gizmo)
	_walk_surface_gizmo = preload("res://addons/ember_import/ember_walk_surface_gizmo.gd").new()
	add_node_3d_gizmo_plugin(_walk_surface_gizmo)
	_dock = EmberToolsDock.new()
	_dock.voxel_undo = get_undo_redo()
	_dock.refresh_guard = _voxel_refresh_guard
	_dock.voxel_assets_refreshed.connect(func():
		if is_instance_valid(_object_library): _object_library.refresh()
	)
	# Keep this identity distinct from the legacy right-slot dock name "Ember".
	# Godot restores dock placement by Control.name from editor_layout.cfg.
	_dock.name = "EmberMigrationWorkflow"
	_dock.duplicate_requested.connect(_duplicate_voxel_prop)
	_dock.standalone_trigger_requested.connect(_create_standalone_trigger)
	_dock.voxel_library_requested.connect(_open_voxel_object_library)
	_dock.close_requested.connect(_close_migration_panel)
	add_control_to_bottom_panel(_dock, "Ember · Сервис")
	_object_library = EmberVoxelObjectLibrary.new()
	_object_library.defer_initial_refresh = is_instance_valid(_editor_preparation)
	_object_library.rebuild_library_requested.connect(func():
		make_bottom_panel_item_visible(_dock)
		_dock.rebuild_library_voxels()
	)
	_object_library.place_requested.connect(_create_voxel_prop)
	_object_library.brush_requested.connect(_activate_object_brush)
	_object_library.edit_requested.connect(_edit_voxel_library_template)
	_object_library.open_resource_requested.connect(_open_voxel_library_resource)
	_object_library.new_shape_requested.connect(_new_voxel_shape)
	_object_library.new_tree_requested.connect(_new_voxel_tree)
	_object_library.tree_variant_requested.connect(_new_voxel_tree_variant)
	_object_library.generate_similar_requested.connect(func(id: String):
		var recipe := preload("res://addons/ember_import/ember_voxel_tree_object_creation.gd").load_recipe(id)
		if recipe != null: _open_voxel_tree_dialog(recipe)
	)
	_object_library.close_requested.connect(_close_object_library)
	add_control_to_bottom_panel(_object_library, "Объекты")
	_interact_actions = EmberInspectorActions.new()
	_interact_actions.configure(get_undo_redo())
	_interact_actions.scene_binding_changed.connect(_on_scene_binding_changed)
	_interact_actions.voxel_model_changed.connect(_on_voxel_model_changed)
	_graph_workspace = EmberGraphWorkspace.new()
	_graph_workspace.name = "EmberGraphWorkspace"
	_graph_workspace.configure(get_editor_interface(), get_undo_redo())
	_graph_workspace.action_save_requested.connect(_save_action_script_from_graph)
	_graph_workspace.story_authoring_requested.connect(_open_story_authoring)
	_graph_workspace.pressure_gate_requested.connect(_create_pressure_gate)
	_graph_workspace.dialogue_save_requested.connect(_save_dialogue_from_graph)
	_graph_workspace.quest_save_requested.connect(_save_quest_from_graph)
	_graph_workspace.shop_save_requested.connect(_save_shop_from_editor)
	_graph_workspace.item_save_requested.connect(_save_item_from_editor)
	_graph_workspace.system_resource_requested.connect(_inspect_game_systems_resource)
	_graph_workspace.system_file_requested.connect(_show_game_systems_file)
	_graph_workspace.scene_node_requested.connect(_select_graph_scene_node)
	_graph_workspace.quest_event_bind_requested.connect(_bind_graph_quest_event)
	_graph_workspace.quest_conversation_bind_requested.connect(_bind_graph_quest_conversation)
	_graph_workspace.quest_conversation_create_requested.connect(_create_graph_quest_conversation)
	_graph_workspace.quest_object_placement_requested.connect(_create_graph_quest_object_placement)
	_graph_workspace.quest_reach_zone_requested.connect(_create_graph_quest_reach_zone)
	_graph_workspace.quest_event_unbind_requested.connect(_unbind_graph_quest_event)
	_graph_workspace.quest_event_remove_requested.connect(_remove_graph_quest_event)
	EditorInterface.get_editor_main_screen().add_child(_graph_workspace)
	_graph_workspace.set_scene_root(EditorInterface.get_edited_scene_root())
	_make_visible(false)
	_object_inspector = EmberObjectInspector.new()
	_object_inspector.configure(
		_rebuild_from_inspector,
		_save_interact_from_inspector,
		_remove_interact_from_inspector,
		_save_chain_from_inspector,
		_remove_chain_from_inspector,
		_save_standalone_from_inspector,
		_remove_standalone_from_inspector,
		_save_standalone_chain_from_inspector,
		_remove_standalone_chain_from_inspector,
		_save_standalone_bounds_from_inspector,
		_save_dialogue_from_inspector,
		_save_shop_from_editor,
		_save_item_from_editor,
		_save_quest_from_inspector,
	)
	add_inspector_plugin(_object_inspector)
	_object_inspector.canvas_callback = _voxel_canvas_action
	_camera_rig_inspector = EmberCameraRigInspector.new()
	_camera_rig_inspector.configure(get_editor_interface())
	add_inspector_plugin(_camera_rig_inspector)
	_battlefield_inspector = EmberBattlefieldInspector.new()
	_battlefield_inspector.configure(get_undo_redo())
	add_inspector_plugin(_battlefield_inspector)
	_voxel_surface_inspector = EmberVoxelSurfaceInspector.new()
	_voxel_surface_inspector.configure(get_editor_interface(), _open_surface_from_inspector)
	add_inspector_plugin(_voxel_surface_inspector)
	_battlefield_tile_library_inspector = EmberBattlefieldTileLibraryInspector.new()
	add_inspector_plugin(_battlefield_tile_library_inspector)
	_encounter_inspector = EmberEncounterInspector.new()
	_encounter_inspector.configure(get_editor_interface(), get_undo_redo())
	add_inspector_plugin(_encounter_inspector)
	_battlefield_paint_actions = EmberBattlefieldActions.new() as EmberBattlefieldEditorActions
	_battlefield_paint_actions.configure(get_undo_redo())
	_battlefield_painter = EmberBattlefieldPainter.new() as EmberBattlefield3DPainter
	_battlefield_painter.configure(self, get_editor_interface(), _battlefield_paint_actions)
	_battlefield_painter.surface_edit_requested.connect(_open_battlefield_surface)
	_battlefield_toolbar = _battlefield_painter.build_toolbar()
	add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _battlefield_toolbar)
	_world_surface_selector = EmberWorldSurfaceSelectorScript.new()
	_world_surface_selector.configure(self, get_editor_interface())
	_world_surface_selector.surface_edit_requested.connect(_open_world_surface)
	_world_surface_toolbar = _world_surface_selector.build_toolbar()
	add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _world_surface_toolbar)
	_world_editor = WorldEditor.new()
	add_child(_world_editor)
	_world_editor.configure(self,get_undo_redo())
	_water_preview_debugger = WaterPreviewDebugger.new()
	_water_preview_debugger.apply_settings = _apply_water_preview_settings
	add_debugger_plugin(_water_preview_debugger)
	_world_editor_toolbar = _world_editor.build_toolbar()
	var new_compact_map := Button.new()
	new_compact_map.text = "+ Карта"
	new_compact_map.icon = get_editor_interface().get_editor_theme().get_icon("Add","EditorIcons")
	new_compact_map.tooltip_text = "Создать отдельную карту с ровной компактной землёй."
	new_compact_map.pressed.connect(_new_compact_map)
	_world_editor_toolbar.add_child(new_compact_map)
	var extend_compact_map := Button.new()
	extend_compact_map.text = "+ Участок"
	extend_compact_map.icon = get_editor_interface().get_editor_theme().get_icon("Add", "EditorIcons")
	extend_compact_map.tooltip_text = "Выбрать новые участки прямо в 3D, затем настроить рельеф и воду. Щелчок — один участок, протягивание — несколько."
	extend_compact_map.pressed.connect(_extend_compact_map)
	_world_editor_toolbar.add_child(extend_compact_map)
	add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU,_world_editor_toolbar)
	_world_editor_sidebar = _world_editor.build_sidebar()
	add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_LEFT,_world_editor_sidebar)
	_world_editor_dock = EditorDock.new()
	_world_editor_dock.title = "Ember · Мир"
	_world_editor_dock.default_slot = EditorDock.DOCK_SLOT_RIGHT_UL
	_world_editor_dock.add_child(_world_editor.inspector_panel)
	_world_editor.active_changed.connect(_set_world_editor_dock_active)
	_material_pattern_bottom_button = add_control_to_bottom_panel(_world_editor.material_pattern_dialog, "Рисунок земли")
	_material_pattern_bottom_button.hide()
	_world_editor.material_pattern_dialog.hide()
	_world_editor._material_workspace.add_child(_world_editor.material_pattern_dialog.parameters_panel)
	_world_editor.placement_panel = preload("res://addons/ember_import/ember_voxel_placement_dialog.gd").new()
	_placement_bottom_button = add_control_to_bottom_panel(_world_editor.placement_panel, "Расстановка")
	_placement_bottom_button.hide(); _world_editor.placement_panel.hide()
	_world_editor._placement_workspace.add_child(_world_editor.placement_panel.parameters_panel)
	_world_editor.placement_panel.edit_closed.connect(_world_editor._close_placement_workspace)
	_world_editor.placement_panel.applied.connect(func(target: Node3D):
		var selection := EditorInterface.get_selection(); selection.clear(); selection.add_node(target)
	)
	_world_editor.shape_panel = preload("res://addons/ember_import/ember_voxel_shape_dialog.gd").new()
	_world_editor.shape_panel.use_dock_layout()
	_shape_bottom_button = add_control_to_bottom_panel(_world_editor.shape_panel, "Новая форма")
	_shape_bottom_button.hide(); _world_editor.shape_panel.hide()
	_world_editor._shape_workspace.add_child(_world_editor.shape_panel.parameters_panel)
	_world_editor.shape_panel.edit_closed.connect(_world_editor._close_shape_workspace)
	_world_editor.shape_panel.created.connect(func(prop: EmberVoxelProp): _voxel_canvas_action(prop, "selected"))
	_world_editor.duplicate_panel = preload("res://addons/ember_import/ember_voxel_duplicate_dialog.gd").new()
	_duplicate_bottom_button = add_control_to_bottom_panel(_world_editor.duplicate_panel,"Копии объектов")
	_duplicate_bottom_button.hide(); _world_editor.duplicate_panel.hide()
	_world_editor._duplicate_workspace.add_child(_world_editor.duplicate_panel.parameters_panel)
	_world_editor.duplicate_panel.edit_closed.connect(_world_editor._close_duplicate_workspace)
	_world_editor.duplicate_panel.created.connect(func(step: Vector3): _last_duplicate_step = step)
	_world_editor.split_panel = preload("res://addons/ember_import/ember_voxel_split_dialog.gd").new()
	_world_editor.split_panel.use_dock_layout()
	_split_bottom_button = add_control_to_bottom_panel(_world_editor.split_panel,"Секции объекта")
	_split_bottom_button.hide(); _world_editor.split_panel.hide()
	_world_editor._split_workspace.add_child(_world_editor.split_panel.parameters_panel)
	_world_editor.split_panel.can_commit = _voxel_canvas_is_clean
	_world_editor.split_panel.edit_closed.connect(_world_editor._close_split_workspace)
	_world_editor.conversion_panel = preload("res://addons/ember_import/ember_voxel_conversion_dialog.gd").new()
	_world_editor.conversion_panel.use_dock_layout()
	_conversion_bottom_button = add_control_to_bottom_panel(_world_editor.conversion_panel,"Форма в voxel")
	_conversion_bottom_button.hide(); _world_editor.conversion_panel.hide()
	_world_editor._conversion_workspace.add_child(_world_editor.conversion_panel.parameters_panel)
	_world_editor.conversion_panel.can_commit = _voxel_canvas_is_clean
	_world_editor.conversion_panel.edit_closed.connect(_world_editor._close_conversion_workspace)
	_world_editor.conversion_panel.created.connect(func(prop: EmberVoxelProp): _voxel_canvas_action(prop,"selected"))
	_world_editor.configure_panel_host()
	set_input_event_forwarding_always_enabled()
	set_force_draw_over_forwarding_enabled()
	_mechanism_world_wires = preload("res://addons/ember_import/ember_mechanism_world_wires.gd").new()
	_mechanism_world_wires.setup(_interact_actions, update_overlays, func(circuit, id):
		_create_pressure_gate()
		if is_instance_valid(_mechanism_inspector): _mechanism_inspector.focus_component(circuit, id)
	, func():
		var selected := EditorInterface.get_selection().get_selected_nodes()
		return selected[0] if selected.size() == 1 and selected[0] is Node3D else null
	)
	_mechanism_world_wires.use_inspector_mode()
	_mechanism_world_wires.editing_changed.connect(_set_mechanism_editing)
	EditorInterface.get_selection().selection_changed.connect(_refresh_mechanism_selection)
	add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _mechanism_world_wires)
	_mechanism_world_wires.set_scene(EditorInterface.get_edited_scene_root())
	print("[Ember Migration] v2.64.1 loaded: staged combat command selection")

	if not scene_changed.is_connected(_on_scene_changed):
		scene_changed.connect(_on_scene_changed)
	var selection := EditorInterface.get_selection()
	if selection and not selection.selection_changed.is_connected(_refresh_voxel_gizmos):
		selection.selection_changed.connect(_refresh_voxel_gizmos)
	_refresh_voxel_gizmos()
	if is_instance_valid(_editor_preparation):
		_editor_preparation.finished.connect(func(success: bool, elapsed_ms: int, failures: int):
			print("[Ember] Editor preparation: %s · %d ms · %d preview failures" % ["ready" if success else "continued", elapsed_ms, failures])
			_object_library._on_library_visibility_changed()
		)
		_editor_preparation.begin.call_deferred(_object_library, EditorInterface.get_resource_filesystem())


func _configure_fullscreen_playtest() -> void:
	# Godot cannot change window mode while the game is embedded in the editor.
	# Ember battles deliberately use fullscreen, so keep playtests in a normal
	# game process. Headless gates must never mutate a developer's editor prefs.
	if DisplayServer.get_name() == "headless":
		return
	var settings := EditorInterface.get_editor_settings()
	if int(settings.get_setting("run/window_placement/game_embed_mode")) != -1:
		settings.set_setting("run/window_placement/game_embed_mode", -1)


func _set_world_editor_dock_active(value: bool) -> void:
	value = value or (is_instance_valid(_world_editor) and _world_editor._panel_host.any_active())
	if not is_instance_valid(_world_editor_dock) or value == _world_editor_dock_added: return
	if value:
		add_dock(_world_editor_dock)
		_world_editor_dock.make_visible()
	else: remove_dock(_world_editor_dock)
	_world_editor_dock_added = value


func _apply_water_preview_settings(scene_path: String, node_path: NodePath, values: Dictionary, sun_values := {}) -> Dictionary:
	if not is_instance_valid(_world_editor) or not is_instance_valid(_world_editor.look_panel):
		return {"ok": false, "message": "Откройте исходную сцену воды в редакторе."}
	return _world_editor.look_panel.apply_runtime_water(scene_path, node_path, values, sun_values)


func _exit_tree() -> void:
	# Godot 4.8 legacy main-screen docks are detached but not disposed by
	# the adapter. The plugin still owns this automatically created wrapper.
	if has_meta("_dock"):
		var main_screen_dock := get_meta("_dock") as Node
		if is_instance_valid(main_screen_dock): main_screen_dock.queue_free()
	_clear_mechanism_inspector()
	var mechanism_selection := EditorInterface.get_selection()
	if mechanism_selection != null and mechanism_selection.selection_changed.is_connected(_refresh_mechanism_selection):
		mechanism_selection.selection_changed.disconnect(_refresh_mechanism_selection)
	if is_instance_valid(_mechanism_world_wires):
		remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _mechanism_world_wires)
		_mechanism_world_wires.queue_free()
	_mechanism_world_wires = null
	if is_instance_valid(_story_authoring_dialog):
		_story_authoring_dialog.queue_free()
	_story_authoring_dialog = null
	if is_instance_valid(_mechanism_workspace): _mechanism_workspace.queue_free()
	_mechanism_workspace = null
	if _terrain_cache_export != null:
		remove_export_plugin(_terrain_cache_export)
		_terrain_cache_export = null
	if _water_preview_debugger != null:
		remove_debugger_plugin(_water_preview_debugger)
		_water_preview_debugger = null
	if is_instance_valid(_world_editor): _world_editor._panel_host.release()
	if is_instance_valid(_compact_map_panel):
		_compact_map_panel.free()
	_compact_map_panel = null
	if is_instance_valid(_compact_extension_dialog):
		_compact_extension_dialog.free()
	_compact_extension_dialog = null
	if is_instance_valid(_world_editor) and is_instance_valid(_world_editor.material_pattern_dialog):
		remove_control_from_bottom_panel(_world_editor.material_pattern_dialog)
		_world_editor.material_pattern_dialog.free()
	if is_instance_valid(_world_editor) and is_instance_valid(_world_editor.placement_panel):
		remove_control_from_bottom_panel(_world_editor.placement_panel)
		_world_editor.placement_panel.free()
	if is_instance_valid(_world_editor) and is_instance_valid(_world_editor.shape_panel):
		remove_control_from_bottom_panel(_world_editor.shape_panel)
		_world_editor.shape_panel.free()
	if is_instance_valid(_world_editor) and is_instance_valid(_world_editor.duplicate_panel):
		remove_control_from_bottom_panel(_world_editor.duplicate_panel)
		_world_editor.duplicate_panel.free()
	if is_instance_valid(_world_editor) and is_instance_valid(_world_editor.split_panel):
		remove_control_from_bottom_panel(_world_editor.split_panel)
		_world_editor.split_panel.free()
	if is_instance_valid(_world_editor) and is_instance_valid(_world_editor.conversion_panel):
		remove_control_from_bottom_panel(_world_editor.conversion_panel)
		_world_editor.conversion_panel.free()
	if _world_editor_dock_added: remove_dock(_world_editor_dock)
	_world_editor_dock_added = false
	if is_instance_valid(_world_editor_dock): _world_editor_dock.free()
	if is_instance_valid(_world_editor): _world_editor.free()
	if is_instance_valid(_world_editor_sidebar):
		remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_LEFT,_world_editor_sidebar)
		_world_editor_sidebar.free()
	if is_instance_valid(_world_editor_toolbar):
		remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU,_world_editor_toolbar)
		_world_editor_toolbar.free()
	if is_instance_valid(_editor_preparation):
		_editor_preparation.free()
	_editor_preparation = null
	if is_instance_valid(_object_brush):
		_object_brush.free()
		_object_brush = null
	if is_instance_valid(_detail_brush):
		_detail_brush.free()
		_detail_brush = null
	if is_instance_valid(_walk_surface_panel):
		remove_control_from_bottom_panel(_walk_surface_panel)
		_walk_surface_panel.free()
		_walk_surface_panel = null
	if is_instance_valid(_generation_panel):
		remove_control_from_bottom_panel(_generation_panel)
		_generation_panel.free()
		_generation_panel = null
	if is_instance_valid(_voxel_object_toolbar):
		remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _voxel_object_toolbar)
		_voxel_object_toolbar.queue_free()
	remove_tool_menu_item("Ember: Новая voxel-форма…")
	remove_tool_menu_item("Ember: Новая компактная карта…")
	remove_tool_menu_item("Ember: Точная voxel-расстановка…")
	remove_tool_menu_item("Ember: Open Combat Lab")
	remove_tool_menu_item("Ember: Open Combat Content")
	remove_tool_menu_item("Ember: Игровые системы")
	remove_tool_menu_item("Ember: Open Loot Library")
	remove_tool_menu_item("Ember: Run Combat Lab")
	remove_tool_menu_item("Ember: Open Battle Arena · E2")
	remove_tool_menu_item("Ember: Open Battle Arena · E3")
	if scene_changed.is_connected(_on_scene_changed):
		scene_changed.disconnect(_on_scene_changed)
	var selection := EditorInterface.get_selection()
	if selection and selection.selection_changed.is_connected(_refresh_voxel_gizmos):
		selection.selection_changed.disconnect(_refresh_voxel_gizmos)
	if _voxel_gizmo:
		remove_node_3d_gizmo_plugin(_voxel_gizmo)
		_voxel_gizmo = null
	if _trigger_gizmo:
		remove_node_3d_gizmo_plugin(_trigger_gizmo)
		_trigger_gizmo = null
	if _walk_surface_gizmo:
		remove_node_3d_gizmo_plugin(_walk_surface_gizmo)
		_walk_surface_gizmo = null
	if _object_inspector:
		remove_inspector_plugin(_object_inspector)
		_object_inspector = null
	if _camera_rig_inspector:
		remove_inspector_plugin(_camera_rig_inspector)
		_camera_rig_inspector = null
	if _battlefield_inspector:
		remove_inspector_plugin(_battlefield_inspector)
		_battlefield_inspector = null
	if _voxel_surface_inspector:
		remove_inspector_plugin(_voxel_surface_inspector)
		_voxel_surface_inspector = null
	if _battlefield_tile_library_inspector:
		remove_inspector_plugin(_battlefield_tile_library_inspector)
		_battlefield_tile_library_inspector = null
	if _encounter_inspector:
		remove_inspector_plugin(_encounter_inspector)
		_encounter_inspector = null
	if _battlefield_painter:
		_battlefield_painter.shutdown()
		_battlefield_painter = null
	if _battlefield_toolbar:
		remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _battlefield_toolbar)
		_battlefield_toolbar.queue_free()
		_battlefield_toolbar = null
	if _world_surface_selector:
		_world_surface_selector.shutdown()
		_world_surface_selector = null
	if _world_surface_toolbar:
		remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _world_surface_toolbar)
		_world_surface_toolbar.queue_free()
		_world_surface_toolbar = null
	_battlefield_paint_actions = null
	if _graph_workspace:
		_graph_workspace.queue_free()
		_graph_workspace = null
	_interact_actions = null
	if _dock:
		remove_control_from_bottom_panel(_dock)
		_dock.queue_free()
		_dock = null
	if _object_library:
		remove_control_from_bottom_panel(_object_library)
		_object_library.queue_free()
		_object_library = null


func _open_combat_lab() -> void:
	EditorInterface.open_scene_from_path(COMBAT_LAB_SCENE)


func _open_combat_content() -> void:
	EditorInterface.set_main_screen_editor("Ember Graph")
	if _graph_workspace != null:
		_graph_workspace.open_resource("combat_content", "combat_library")


func _open_loot_library() -> void:
	EditorInterface.set_main_screen_editor("Ember Graph")
	if _graph_workspace != null:
		_graph_workspace.open_resource("loot", "")


func _open_game_systems() -> void:
	EditorInterface.set_main_screen_editor("Ember Graph")
	if _graph_workspace != null:
		_graph_workspace.open_resource("systems", "systems_library")


func _inspect_game_systems_resource(path: String) -> void:
	if path == COMBAT_LAB_SCENE:
		_open_combat_lab()
	elif ResourceLoader.exists(path):
		EditorInterface.edit_resource(load(path))


func _show_game_systems_file(path: String) -> void:
	if FileAccess.file_exists(path): EditorInterface.get_file_system_dock().navigate_to_path(path)


func _run_combat_lab() -> void:
	if EditorInterface.is_playing_scene():
		EditorInterface.stop_playing_scene()
	EditorInterface.play_custom_scene(COMBAT_LAB_SCENE)


func _open_combat_arena_e2() -> void:
	EditorInterface.open_scene_from_path(COMBAT_ARENA_E2_SCENE)


func _open_combat_arena_e3() -> void:
	EditorInterface.open_scene_from_path(COMBAT_ARENA_E3_SCENE)


func _open_battlefield_surface(field: EmberBattlefieldResource) -> void:
	if field == null or _graph_workspace == null:
		return
	var surface := field.visual_surface
	var surface_path := EmberVoxelSculptModel.surface_save_path(
		surface,
		surface.resource_path if surface != null else "",
	)
	if surface_path.is_empty():
		surface_path = EmberVoxelSculptModel.battle_surface_path(field.field_id)
	if surface != null and not field.visual_surface_matches_field():
		push_warning(
			"Ember Surface: %s имеет размер %dx%d, а поле боя %dx%d. "
			+ "Сохраните старую поверхность и очистите Visual Surface перед созданием новой."
			% [surface.display_name, surface.size_blocks.x, surface.size_blocks.z, field.width, field.height]
		)
		return
	if surface == null and ResourceLoader.exists(surface_path):
		surface = ResourceLoader.load(
			surface_path, "", ResourceLoader.CACHE_MODE_REPLACE
		) as EmberVoxelModelResource
		if surface != null and (
			surface.size_blocks.x != field.width or surface.size_blocks.z != field.height
		):
			surface = null
			surface_path = "%s/%s_surface_%dx%d.tres" % [
				EmberVoxelSculptModel.BATTLE_SURFACE_DIRECTORY,
				field.field_id.to_lower().validate_filename().replace(" ", "_"),
				field.width,
				field.height,
			]
	if surface == null:
		surface = EmberVoxelSculptModel.make_battlefield_surface(
			field.field_id,
			field.display_name,
			field.width,
			field.height,
			field.elevations,
			field.terrain_kinds,
			field.blocked,
		)
		var absolute := ProjectSettings.globalize_path(surface_path)
		DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
		var save_error := ResourceSaver.save(
			surface, surface_path, ResourceSaver.FLAG_CHANGE_PATH
		)
		if save_error != OK:
			push_error("Ember Surface: не удалось создать %s: %s" % [surface_path, error_string(save_error)])
			return
		surface.take_over_path(surface_path)
		preload("res://addons/ember_import/ember_editor_filesystem.gd").request(get_editor_interface().get_resource_filesystem())
	elif not EmberVoxelSculptModel.is_writable_resource_path(surface.resource_path):
		# v2.19 initially saved the bytes but did not change the in-memory
		# Resource path, so saving Battlefield could embed a second 1–2 MB copy.
		# Externalize the exact current object before opening it again.
		var externalize_error := ResourceSaver.save(
			surface, surface_path, ResourceSaver.FLAG_CHANGE_PATH
		)
		if externalize_error != OK:
			push_error("Ember Surface: не удалось вынести embedded поверхность: %s" % error_string(externalize_error))
			return
		surface.take_over_path(surface_path)
		field.notify_authoring_changed()
		if EmberVoxelSculptModel.is_writable_resource_path(field.resource_path):
			var owner_save_error := ResourceSaver.save(field, field.resource_path)
			if owner_save_error != OK:
				push_error(
					"Ember Surface: внешний файл сохранён, но Battlefield link не обновлён: %s"
					% error_string(owner_save_error)
				)
				return
		preload("res://addons/ember_import/ember_editor_filesystem.gd").request(get_editor_interface().get_resource_filesystem())
	if field.visual_surface != surface:
		_battlefield_paint_actions.assign_visual_surface(field, surface)
	_open_surface_canvas(surface, surface_path)


func _open_surface_from_inspector(surface: EmberVoxelModelResource) -> void:
	if surface == null:
		return
	if "battlefield" in surface.tags:
		var field_path := EmberVoxelSculptModel.battlefield_resource_path_for_surface(surface)
		var field := load(field_path) as EmberBattlefieldResource if not field_path.is_empty() else null
		if field != null and field.visual_surface == surface:
			_open_battlefield_surface(field)
			return
	var save_path := EmberVoxelSculptModel.surface_save_path(surface, surface.resource_path)
	_open_surface_canvas(surface, save_path if not save_path.is_empty() else surface.resource_path)


func _voxel_canvas_action(prop: EmberVoxelProp, action: String) -> void:
	_stop_scene_object_brush()
	if not is_instance_valid(prop):
		return
	if action == "linked":
		_duplicate_voxel_prop(prop)
		return
	if action == "shared":
		var confirm := ConfirmationDialog.new()
		confirm.title = "Общая voxel-модель"
		confirm.dialog_text = "Сохранение изменит общую модель и связанные экземпляры. Сначала сохраните и закройте другие вкладки сцен. Для изменения только этого объекта выберите «Редактировать в Canvas»."
		confirm.ok_button_text = "Редактировать общую модель"
		get_editor_interface().get_base_control().add_child(confirm)
		confirm.confirmed.connect(func():
			_open_voxel_object(prop, true)
			confirm.queue_free()
		)
		confirm.canceled.connect(confirm.queue_free)
		confirm.popup_centered(Vector2i(620, 160))
		return
	if action == "independent":
		var session := preload("res://addons/ember_import/ember_voxel_object_session.gd").new()
		if not session.open(prop, get_editor_interface().get_edited_scene_root(), get_undo_redo()) or not session.create_independent_copy():
			push_warning(session.error)
		return
	_open_voxel_object(prop, false)


func _open_voxel_assembly(group: Node3D) -> void:
	# A converted pier may still have its original StaticBody wrapper.
	while group.get_child_count() == 1 and group.get_child(0) is Node3D:
		if group.get_child(0) is EmberVoxelProp:
			_open_voxel_object(group.get_child(0),false)
			return
		group = group.get_child(0)
	var session := preload("res://addons/ember_import/ember_voxel_assembly_session.gd").new()
	if not session.open(group,EditorInterface.get_edited_scene_root(),get_undo_redo()):
		push_warning(session.error)
		return
	var workspace := EditorInterface.get_base_control().find_child(SURFACE_WORKSPACE_NODE,true,false) as EmberVoxelSculptWorkspace
	if workspace == null:
		push_warning("Surface Canvas отключён.")
		return
	workspace.open_object(session)
	_connect_generator_library(workspace)
	EditorInterface.set_main_screen_editor(SURFACE_MAIN_SCREEN)

func _open_voxel_object(prop: EmberVoxelProp, shared: bool) -> void:
	if not is_instance_valid(prop):
		return
	if not shared:
		_world_editor.open_object_canvas(prop)
		return
	var session := preload("res://addons/ember_import/ember_voxel_object_session.gd").new()
	if not session.open(prop, get_editor_interface().get_edited_scene_root(), get_undo_redo(), shared):
		push_warning(session.error)
		return
	var workspace := EditorInterface.get_base_control().find_child(SURFACE_WORKSPACE_NODE, true, false) as EmberVoxelSculptWorkspace
	if workspace == null:
		push_warning("Surface Canvas отключён. Включите его editor plugin.")
		return
	workspace.open_object(session)
	_connect_generator_library(workspace)
	EditorInterface.set_main_screen_editor(SURFACE_MAIN_SCREEN)


func _open_world_surface(map: EmberMapLoader, region_blocks: Rect2i) -> void:
	if map == null or _graph_workspace == null:
		return
	if is_instance_valid(_world_editor) and _world_editor.active:
		_world_editor.target_choice.select(0)
		_world_editor._target_changed(0)
		_world_editor.edit_region = region_blocks
		_world_editor.open_canvas()
		return
	var surface := map.resolved_visual_surface()
	if surface == null:
		push_warning("Ember Surface: у карты нет подходящей native voxel Surface. Простые формы редактируются в сцене.")
		return
	var surface_path := EmberVoxelSculptModel.surface_save_path(surface, surface.resource_path)
	_open_surface_canvas(surface, surface_path, region_blocks)


func _open_surface_canvas(
	surface: EmberVoxelModelResource,
	surface_path: String,
	region_blocks := Rect2i(),
) -> void:
	var main_screen := EditorInterface.get_base_control()
	var workspace := main_screen.find_child(
		SURFACE_WORKSPACE_NODE, true, false
	) as EmberVoxelSculptWorkspace
	if workspace == null:
		# Keep the old embedded workspace as a recovery path when somebody disables
		# only the thin main-screen adapter in Project Settings.
		push_warning("Ember Surface: отдельная вкладка отключена; открыт резервный workspace в Ember Graph.")
		EditorInterface.set_main_screen_editor("Ember Graph")
		if _graph_workspace != null:
			_graph_workspace.open_voxel_surface(surface, surface_path, region_blocks)
		return
	workspace.open_surface(surface, surface_path, region_blocks)
	_connect_generator_library(workspace)
	EditorInterface.set_main_screen_editor(SURFACE_MAIN_SCREEN)


func _connect_generator_library(workspace: EmberVoxelSculptWorkspace) -> void:
	workspace.configure_forms(_world_editor.sessions,func():
		if workspace._object_session!=null:_world_editor.scene=workspace._object_session._root.get_ref()
		_world_editor.entry=workspace._world_entry
		return _world_editor.save_all())
	if not workspace.generator_assets_changed.is_connected(_refresh_generator_library):
		workspace.generator_assets_changed.connect(_refresh_generator_library)


func _refresh_generator_library(model_id: String) -> void:
	if is_instance_valid(_object_library):
		_object_library.refresh(model_id)


func _rebuild_from_inspector(prop: EmberVoxelProp) -> void:
	if _dock:
		make_bottom_panel_item_visible(_dock)
		_dock.rebuild_prop(prop)
		prop.notify_property_list_changed()


func _voxel_refresh_guard() -> String:
	var workspace := EditorInterface.get_base_control().find_child(SURFACE_WORKSPACE_NODE, true, false) as EmberVoxelSculptWorkspace
	if workspace != null and workspace.has_unsaved_changes():
		return "Сначала сохраните или отмените ручные изменения Canvas. Они не заменены."
	return ""


func _save_interact_from_inspector(prop: EmberVoxelProp, values: Dictionary) -> void:
	if _interact_actions and not _interact_actions.save(prop, values):
		push_warning("Ember Inspector: Interact save target is no longer valid.")


func _remove_interact_from_inspector(prop: EmberVoxelProp) -> void:
	if _interact_actions and not _interact_actions.remove(prop):
		push_warning("Ember Inspector: Interact remove target is no longer valid.")


func _save_chain_from_inspector(prop: EmberVoxelProp, document: Dictionary) -> void:
	if _interact_actions and not _interact_actions.save_chain(prop, document):
		push_warning("Ember Inspector: action-chain save target or document is invalid.")


func _remove_chain_from_inspector(prop: EmberVoxelProp) -> void:
	if _interact_actions and not _interact_actions.remove_chain(prop):
		push_warning("Ember Inspector: action-chain remove target is no longer valid.")


func _save_standalone_from_inspector(interact: EmberInteract, values: Dictionary) -> void:
	if _interact_actions and not _interact_actions.save_standalone(interact, values):
		push_warning("Ember Inspector: standalone Interact save target is no longer valid.")


func _remove_standalone_from_inspector(interact: EmberInteract) -> void:
	if _interact_actions == null or not _interact_actions.remove_standalone(interact):
		push_warning("Ember Inspector: standalone Interact remove target is no longer valid.")
		return
	var selection := EditorInterface.get_selection()
	if selection:
		selection.clear()
	EditorInterface.mark_scene_as_unsaved()


func _save_standalone_chain_from_inspector(interact: EmberInteract, document: Dictionary) -> void:
	if _interact_actions and not _interact_actions.save_standalone_chain(interact, document):
		push_warning("Ember Inspector: standalone action-chain save failed.")


func _remove_standalone_chain_from_inspector(interact: EmberInteract) -> void:
	if _interact_actions and not _interact_actions.remove_standalone_chain(interact):
		push_warning("Ember Inspector: standalone action-chain remove failed.")


func _save_standalone_bounds_from_inspector(interact: EmberInteract, size: Vector3) -> void:
	if _interact_actions and not _interact_actions.save_standalone_bounds(interact, size):
		push_warning("Ember Inspector: standalone trigger bounds save failed.")


func _save_dialogue_from_inspector(document: Dictionary) -> void:
	if _interact_actions and not _interact_actions.save_dialogue(document):
		push_warning("Ember Inspector: dialogue document is invalid or could not be saved.")


func _save_action_script_from_graph(document: Dictionary) -> void:
	if _interact_actions and not _interact_actions.save_action_script(document, self):
		push_warning("Ember Graph: action document is invalid or could not be saved.")


func _save_dialogue_from_graph(document: Dictionary) -> void:
	if _interact_actions and not _interact_actions.save_dialogue_graph(document, self):
		push_warning("Ember Graph: dialogue document is invalid or could not be saved.")


func _save_quest_from_graph(document: Dictionary) -> void:
	if _interact_actions and not _interact_actions.save_quest_document(document, self):
		push_warning("Ember Graph: quest document is invalid or could not be saved.")


func _save_shop_from_editor(document: Dictionary) -> void:
	if _interact_actions and not _interact_actions.save_shop(document, self):
		push_warning("Ember shop: document is invalid or could not be saved.")


func _save_item_from_editor(document: Dictionary) -> void:
	if _interact_actions and not _interact_actions.save_item(document, self):
		push_warning("Ember item: document is invalid or could not be saved.")


func _save_quest_from_inspector(interact: EmberInteract, document: Dictionary) -> void:
	if _interact_actions and not _interact_actions.save_quest_for_interact(interact, document):
		push_warning("Ember quest: document or quest-marker target is invalid.")


func _has_main_screen() -> bool:
	return true


func _make_visible(visible: bool) -> void:
	if _graph_workspace:
		_graph_workspace.visible = visible


func _forward_3d_gui_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	if is_instance_valid(_mechanism_world_wires) and _mechanism_world_wires.is_editing():
		_stop_scene_object_brush()
		return _mechanism_world_wires.forward_input(viewport_camera, event)
	if is_instance_valid(_detail_brush) and _detail_brush.active:
		return _detail_brush.forward_input(viewport_camera, event)
	if is_instance_valid(_world_editor) and (_world_editor.active or _world_editor._panel_host.blocks_viewport_tools()):
		return _world_editor.forward_input(viewport_camera,event)
	if is_instance_valid(_walk_surface_panel):
		var support_result: int = _walk_surface_panel.forward_3d_gui_input(viewport_camera,event)
		if support_result == EditorPlugin.AFTER_GUI_INPUT_STOP:
			_stop_scene_object_brush()
			return support_result
	var world_result: int = (
		_world_surface_selector.forward_3d_gui_input(viewport_camera, event)
		if _world_surface_selector != null
		else EditorPlugin.AFTER_GUI_INPUT_PASS
	)
	if world_result == EditorPlugin.AFTER_GUI_INPUT_STOP:
		_stop_scene_object_brush()
		return world_result
	# Existing explicitly enabled editing tools take precedence over object placement.
	if _battlefield_painter != null and _battlefield_painter.get("_enabled").button_pressed:
		_stop_scene_object_brush()
	var brush_result: int = _object_brush.forward_input(viewport_camera, event) if is_instance_valid(_object_brush) else EditorPlugin.AFTER_GUI_INPUT_PASS
	if brush_result == EditorPlugin.AFTER_GUI_INPUT_STOP:
		return brush_result
	return (
		_battlefield_painter.forward_3d_gui_input(viewport_camera, event)
		if _battlefield_painter != null
		else EditorPlugin.AFTER_GUI_INPUT_PASS
	)


func _forward_3d_force_draw_over_viewport(overlay: Control) -> void:
	if is_instance_valid(_mechanism_world_wires) and _mechanism_world_wires.active:
		if not is_instance_valid(_mechanism_world_wires._camera):
			_mechanism_world_wires._camera = EditorInterface.get_editor_viewport_3d(0).get_camera_3d()
		_mechanism_world_wires.draw_overlay(overlay)
		return
	if is_instance_valid(_world_editor) and _world_editor._panel_host.blocks_viewport_tools(): return
	if is_instance_valid(_world_editor) and _world_editor.active:
		_world_editor.draw_overlay(overlay)
		return
	if _world_surface_selector != null:
		_world_surface_selector.draw_overlay(overlay)
	if _battlefield_painter != null:
		_battlefield_painter.draw_overlay(overlay)


func _get_window_layout(configuration: ConfigFile) -> void:
	if _graph_workspace != null:
		configuration.set_value(
			GRAPH_LAYOUT_SECTION,
			GRAPH_LAYOUT_WORKSPACE,
			_graph_workspace.export_editor_layout(),
		)


func _set_window_layout(configuration: ConfigFile) -> void:
	if _graph_workspace == null:
		return
	var data: Variant = configuration.get_value(
		GRAPH_LAYOUT_SECTION,
		GRAPH_LAYOUT_WORKSPACE,
		{},
	)
	if data is Dictionary:
		_graph_workspace.import_editor_layout(data as Dictionary)


func _get_plugin_name() -> String:
	return "Ember Graph"

func _get_unsaved_status(for_scene: String) -> String:
	return _world_editor.unsaved_status(for_scene) if is_instance_valid(_world_editor) else ""

func _apply_changes() -> void:
	if is_instance_valid(_world_editor): _world_editor.prepare_plan_surface_save()
	var canvas:=EditorInterface.get_base_control().find_child(SURFACE_WORKSPACE_NODE,true,false) as EmberVoxelSculptWorkspace
	if canvas!=null and canvas._canvas_forms!=null:canvas._forms_panel.finish_input()
	# Godot calls this before serializing a scene. West/north preview temporarily
	# offsets displayed groups, so restore them before scene data is packed.
	if is_instance_valid(_compact_extension_dialog) and is_instance_valid(_world_editor):
		_world_editor.clear_compact_extension_preview()
		_compact_extension_dialog.call("show_error", "Предпросмотр закрыт перед сохранением. Выберите сторону ещё раз.")
	if is_instance_valid(_world_editor) and is_instance_valid(_world_editor._generation_panel):
		_world_editor.clear_terrain_generation_preview()
		if _world_editor._generation_panel.visible:
			_world_editor._generation_panel.set_pending("Предпросмотр закрыт перед сохранением. Обновите его для применения.")

func _save_external_data() -> void:
	# Godot is still inside _save_scene here; recursive save_scene is forbidden.
	# Godot has already serialized the scene before this hook. Publish resources
	# and the updated native PackedScene here, before Godot records its final
	# modified time/close state. Never start a second EditorInterface Save task.
	if is_instance_valid(_world_editor) and not _world_editor.sessions.saving and (_world_editor.sessions.dirty_count(_world_editor.scene) > 0 or _world_editor.sessions.needs_plan_storage(_world_editor.scene)):
		_world_editor.save_all(true)

func _build() -> bool:
	if is_instance_valid(_world_editor) and _world_editor.sessions.dirty_count(_world_editor.scene) > 0:
		return _world_editor.save_all()
	return true


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon("VisualShader", "EditorIcons")


func _select_graph_scene_node(node_path: NodePath) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		return
	var interact := root.get_node_or_null(node_path) as EmberInteract
	if interact == null:
		push_warning("Ember Graph: scene backlink no longer exists: %s" % node_path)
		return
	var target: Node = EmberObjectInspectorModel.voxel_owner(interact)
	if target == null:
		target = interact
	var selection := EditorInterface.get_selection()
	if selection != null:
		selection.clear()
		selection.add_node(target)
	EditorInterface.edit_node(target)
	EditorInterface.set_main_screen_editor("3D")


func _bind_graph_quest_event(
	scene_path: NodePath,
	event_token: String,
	quest_document: Dictionary,
) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or _interact_actions == null:
		return
	var target := root.get_node_or_null(scene_path)
	if target == null:
		push_warning("Ember Graph: selected scene object no longer exists: %s" % scene_path)
		return
	if not _interact_actions.bind_quest_event(
		target, event_token, root, quest_document
	):
		push_warning("Ember Graph: quest event could not be bound to %s." % scene_path)
		return
	EditorInterface.mark_scene_as_unsaved()
	_graph_workspace.call_deferred(
		"accept_quest_binding_save",
		"Событие задания привязано к %s · Ctrl+Z отменяет" % str(target.name),
	)


func _bind_graph_quest_conversation(scene_path: NodePath, event_token: String, dialogue_id: String, quest_document: Dictionary, handover_costs: Dictionary, choice_outcome: Dictionary, conversation_options: Dictionary) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or _interact_actions == null:
		return
	var target := root.get_node_or_null(scene_path)
	if not _interact_actions.bind_quest_conversation(target, event_token, dialogue_id, root, quest_document, null, Vector3.ZERO, handover_costs, choice_outcome, conversation_options):
		push_warning("Разговор не назначен. Нужны NPC этого задания и действующий диалог. Напоминание не может содержать события этого квеста или награду; награда по конкретному ответу требует отдельной цели.")
		return
	EditorInterface.mark_scene_as_unsaved()
	_graph_workspace.call_deferred("accept_quest_binding_save", "Разговор цели назначен · Ctrl+Z отменяет", true)


func _create_graph_quest_conversation(anchor_path: NodePath, display_name: String, event_token: String, dialogue_id: String, quest_document: Dictionary, handover_costs: Dictionary, choice_outcome: Dictionary, conversation_options: Dictionary) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or _interact_actions == null:
		return
	var anchor := root.get_node_or_null(anchor_path) as Node3D if not anchor_path.is_empty() else null
	var placement := EmberSceneAuthoring.quest_npc_position(root, anchor)
	if not bool(placement.get("ok", false)):
		push_warning(str(placement.get("error", "Нет места для NPC.")))
		return
	var npc := _interact_actions.create_quest_conversation(root, placement.position, display_name, event_token, dialogue_id, quest_document, handover_costs, choice_outcome, conversation_options)
	if npc == null:
		push_warning("Не удалось создать собеседника. Проверьте задание и выбранный диалог.")
		return
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(npc)
	EditorInterface.mark_scene_as_unsaved()
	_graph_workspace.call_deferred("accept_quest_binding_save", "Создан собеседник %s · сохраните сцену Ctrl+S · Ctrl+Z отменяет" % display_name, true)


func _create_graph_quest_reach_zone(anchor_path: NodePath, objective_id: String, quest_document: Dictionary) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or _interact_actions == null:
		return
	for entry in EmberQuestUsageIndex.entries(quest_document):
		if str(entry.get("targetId", "")) == objective_id:
			push_warning("Эта цель уже связана с событием. Добавьте отдельную цель для места.")
			return
	var anchor := root.get_node_or_null(anchor_path) as Node3D if not anchor_path.is_empty() else null
	var placement := EmberSceneAuthoring.quest_npc_position(root, anchor)
	if not placement.get("ok", false):
		push_warning(str(placement.get("error", "Выберите место на карте.")))
		return
	var zone := _interact_actions.create_quest_reach_zone(root, placement.position + Vector3.UP * 4.0, objective_id, quest_document)
	if zone == null:
		push_warning("Не удалось создать место цели. Проверьте выбранную цель.")
		return
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(zone)
	EditorInterface.mark_scene_as_unsaved()
	_graph_workspace.call_deferred("accept_quest_binding_save", "Место создано · переместите зону на карте · Ctrl+S сохранить сцену")


func _create_graph_quest_object_placement(anchor_path: NodePath, objective_id: String, quest_document: Dictionary) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or _interact_actions == null:
		return
	for entry in EmberQuestUsageIndex.entries(quest_document):
		if str(entry.get("targetId", "")) == objective_id:
			push_warning("Эта цель уже связана с событием. Добавьте отдельную цель для ящика.")
			return
	var anchor := root.get_node_or_null(anchor_path) as Node3D if not anchor_path.is_empty() else null
	var placement := EmberSceneAuthoring.quest_npc_position(root, anchor)
	if not placement.get("ok", false):
		push_warning(str(placement.get("error", "Выберите место на карте.")))
		return
	var map := root as EmberMapLoader if root is EmberMapLoader else root.find_child("Map", true, false) as EmberMapLoader
	var zone_at: Vector3 = placement.position + Vector3(64, 0, 0)
	var floor := map.surface_floor_sample(zone_at)
	if not floor.get("solid", false) or floor.get("submerged", false):
		push_warning("Для отмеченной зоны нужна сухая поверхность рядом с ящиком.")
		return
	zone_at.y = (floor.position as Vector3).y
	var compound := _interact_actions.create_quest_object_placement(root, placement.position + Vector3.UP * 0.15, zone_at, objective_id, quest_document)
	if compound == null:
		push_warning("Не удалось создать ящик и зону. Проверьте выбранную цель.")
		return
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(compound)
	EditorInterface.mark_scene_as_unsaved()
	_graph_workspace.call_deferred("accept_quest_binding_save", "Созданы ящик и зона · Ctrl+S сохранить сцену · F взять/поставить")


func _unbind_graph_quest_event(scene_path: NodePath, event_entry: Dictionary) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or _interact_actions == null:
		return
	var target := root.get_node_or_null(scene_path)
	if target == null:
		push_warning("Ember Graph: selected scene object no longer exists: %s" % scene_path)
		return
	var result := _interact_actions.unbind_quest_event(target, event_entry, root)
	var message := str(result.get("message", "Событие задания не удалось отвязать."))
	if not bool(result.get("ok", false)):
		push_warning("Ember Graph: %s" % message)
		_graph_workspace.call_deferred("refresh_quest_scene_projection", message)
		return
	EditorInterface.mark_scene_as_unsaved()
	_graph_workspace.call_deferred(
		"refresh_quest_scene_projection",
		"%s · Ctrl+Z отменяет" % message,
	)


func _remove_graph_quest_event(event_entry: Dictionary) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if _interact_actions == null:
		return
	var result := _interact_actions.remove_unbound_quest_event(event_entry, root)
	var message := str(result.get("message", "Лишнее событие не удалось удалить."))
	if not bool(result.get("ok", false)):
		push_warning("Ember Graph: %s" % message)
	_graph_workspace.call_deferred(
		"refresh_quest_scene_projection",
		"%s%s" % [message, " · Ctrl+Z отменяет" if bool(result.get("ok", false)) else ""],
	)


func _on_scene_binding_changed() -> void:
	if _graph_workspace:
		_graph_workspace.call_deferred("refresh_quest_scene_projection")


func _create_pressure_gate() -> void:
	EditorInterface.set_main_screen_editor("3D")
	_mechanism_world_wires._toggle.button_pressed = true
	_set_mechanism_editing(true)

func _clear_mechanism_inspector() -> void:
	if is_instance_valid(_mechanism_inspector): _mechanism_inspector.release_view()
	if _mechanism_dock_added and is_instance_valid(_mechanism_dock): remove_dock(_mechanism_dock)
	_mechanism_dock_added = false
	if is_instance_valid(_mechanism_dock): _mechanism_dock.queue_free()
	if is_instance_valid(_mechanism_workspace): _mechanism_workspace.queue_free()
	_mechanism_inspector = null; _mechanism_dock = null; _mechanism_workspace = null

func _refresh_mechanism_selection() -> void:
	if is_instance_valid(_mechanism_inspector) and _mechanism_dock_added:
		_mechanism_inspector.select_native_object()
		_mechanism_dock.call_deferred("make_visible")

func _set_mechanism_editing(enabled: bool) -> void:
	if not enabled:
		if _mechanism_dock_added: remove_dock(_mechanism_dock); _mechanism_dock_added = false
		if is_instance_valid(_mechanism_workspace): _mechanism_workspace.hide()
		return
	var scene := EditorInterface.get_edited_scene_root() as Node3D
	if scene == null:
		_mechanism_world_wires._toggle.set_pressed_no_signal(false); _mechanism_world_wires.active = false
		return
	if is_instance_valid(_mechanism_inspector):
		if not _mechanism_dock_added: add_dock(_mechanism_dock); _mechanism_dock_added = true
		_mechanism_dock.make_visible(); _refresh_mechanism_selection(); return
	_mechanism_workspace = load("res://addons/ember_import/ember_mechanism_workspace.gd").new()
	EditorInterface.get_base_control().add_child(_mechanism_workspace)
	_mechanism_workspace.setup(scene, _interact_actions,
		func(): return scene == EditorInterface.get_edited_scene_root(),
		func():
			var at := Vector3.ZERO
			var selected := EditorInterface.get_selection().get_selected_nodes()
			if not selected.is_empty() and selected[0] is Node3D and (selected[0] == scene or scene.is_ancestor_of(selected[0])):
				at = (selected[0] as Node3D).global_position
			else:
				var spawn := scene.find_child("PlayerStart", true, false) as Node3D
				if spawn: at = spawn.global_position
			var kit := _interact_actions.create_pressure_gate(scene, at, true)
			if kit:
				EditorInterface.get_selection().clear()
				EditorInterface.get_selection().add_node(kit),
		func(): EditorInterface.save_scene()
	)
	_mechanism_inspector = preload("res://addons/ember_import/ember_mechanism_inspector.gd").new()
	_mechanism_dock = EditorDock.new(); _mechanism_dock.title = "Механизмы"
	_mechanism_dock.default_slot = EditorDock.DOCK_SLOT_RIGHT_UL
	_mechanism_dock.add_child(_mechanism_inspector)
	_mechanism_inspector.setup(scene, _interact_actions, _mechanism_workspace, _mechanism_world_wires, func():
		var selected := EditorInterface.get_selection().get_selected_nodes()
		return selected[0] if selected.size() == 1 and selected[0] is Node3D else null
	)
	add_dock(_mechanism_dock); _mechanism_dock_added = true; _mechanism_dock.make_visible()


func _open_story_authoring() -> void:
	var scene := EditorInterface.get_edited_scene_root() as Node3D
	if scene == null:
		push_warning("Открой3D-сцену с участниками и предметом")
		return
	if is_instance_valid(_story_authoring_dialog):
		_story_authoring_dialog.queue_free()
	_story_authoring_dialog = load("res://addons/ember_import/ember_story_authoring_dialog.gd").new()
	EditorInterface.get_base_control().add_child(_story_authoring_dialog)
	_story_authoring_dialog.setup(scene)
	_story_authoring_dialog.create_requested.connect(func(values: Dictionary):
		if scene != EditorInterface.get_edited_scene_root():
			_story_authoring_dialog.show_error("Карта сменилась — закрой форму и открой её заново")
			return
		var result := _interact_actions.create_story_scene(scene, values)
		if not result.ok:
			_story_authoring_dialog.show_error(str(result.error))
			return
		_story_authoring_dialog.hide()
		var player: Node = result.node.get_node("AnimationPlayer")
		EditorInterface.set_main_screen_editor("3D")
		EditorInterface.get_selection().clear()
		EditorInterface.get_selection().add_node(player)
		EditorInterface.edit_node(player)
	)
	_story_authoring_dialog.popup_centered_clamped(Vector2i(720, 700), 0.9)


func _create_standalone_trigger(anchor: Node3D) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or _interact_actions == null:
		return
	var world_position := Vector3.ZERO
	if is_instance_valid(anchor) and (anchor == root or root.is_ancestor_of(anchor)):
		world_position = anchor.global_position
		if anchor is EmberVoxelProp:
			world_position.y += 4.0
	else:
		var start := root.find_child("player_start", true, false) as Node3D
		if start != null:
			world_position = start.global_position
	var interact := _interact_actions.create_standalone_trigger(root, world_position)
	if interact == null:
		if _dock:
			_dock.show_status("Не удалось создать самостоятельную зону.", true)
		return
	var selection := EditorInterface.get_selection()
	if selection:
		selection.clear()
		selection.add_node(interact)
	EditorInterface.mark_scene_as_unsaved()
	if _dock:
		_dock.show_status("Создана %s в AuthoredTriggers. Задайте цепочку и размер в Inspector; Ctrl+Z отменяет." % interact.name)


func _close_migration_panel() -> void:
	hide_bottom_panel()


func _open_voxel_object_library() -> void:
	if _object_library == null:
		return
	var context := _voxel_object_library_context()
	_object_library.open_for(
		context.get("anchor") as Node3D,
		bool(context.get("can_place", false)),
		str(context.get("label", "Место: откройте Ember Map")),
	)
	make_bottom_panel_item_visible(_object_library)


func _close_object_library() -> void:
	hide_bottom_panel()


func _voxel_object_library_context() -> Dictionary:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		return {"anchor": null, "can_place": false, "label": "Место: откройте Ember Map"}
	var map := root.find_child("Map", true, false) as EmberMapLoader
	if map == null or map.get_node_or_null("Props") == null:
		return {"anchor": null, "can_place": false, "label": "Место: в сцене нет Map/Props"}
	var anchor: Node3D
	var selection := EditorInterface.get_selection()
	if selection != null:
		for selected in selection.get_selected_nodes():
			var current := selected as Node
			var selected_3d := selected as Node3D
			var transient := false
			while current != null:
				if current.has_meta(preload("res://addons/ember_import/ember_voxel_generation_session.gd").PREVIEW_META):
					transient = true
					break
				if current is EmberVoxelProp:
					selected_3d = current as Node3D
					break
				current = current.get_parent()
			if selected_3d != null and not transient:
				anchor = selected_3d
				break
	if anchor != null:
		return {
			"anchor": anchor,
			"can_place": true,
			"label": "Место: рядом с «%s» · смещение +X" % anchor.name,
		}
	var start := root.find_child("player_start", true, false) as Node3D
	if start == null:
		start = root.find_child("PlayerStart", true, false) as Node3D
	return {
		"anchor": null,
		"can_place": true,
		"label": "Место: у точки старта" if start != null else "Место: начало координат Map/Props",
	}


func _open_voxel_library_resource(model_id: String) -> void:
	var resource := EmberVoxelCatalog.native_resource(model_id)
	if resource == null:
		_object_library.show_status("Godot Resource для %s ещё не создан." % model_id, true)
		return
	EditorInterface.edit_resource(resource)
	_object_library.show_status("Открыт Resource модели %s." % model_id)


func _edit_voxel_library_template(model_id: String) -> void:
	var resource := EmberVoxelCatalog.native_resource(model_id)
	if resource == null:
		_object_library.show_status("Godot Resource для %s не найден." % model_id, true)
		return
	_open_surface_canvas(resource, resource.resource_path)
	_object_library.show_status("Шаблон %s открыт в Canvas · изменения затронут все экземпляры." % model_id)


func _on_voxel_model_changed(model_id: String) -> void:
	if _dock:
		_dock.call_deferred("accept_voxel_migration_change", model_id)
	if _object_library:
		_object_library.call_deferred("refresh", model_id)


func _new_voxel_shape() -> void:
	var root := EditorInterface.get_edited_scene_root() as Node3D
	if root == null:
		push_warning("Откройте 3D-сцену для создания voxel-формы.")
		return
	if _world_editor._shape_mode and _world_editor.shape_panel._root == root:
		_world_editor.show_shape_panel(); return
	if not _world_editor.can_leave_panel(): return
	_stop_scene_object_brush()
	var parent := root.get_node_or_null("Map/Props") as Node3D
	if parent == null:
		parent = root
	var start := root.find_child("PlayerStart", true, false) as Node3D
	if start == null:
		start = root.find_child("player_start", true, false) as Node3D
	var position := parent.to_local(start.global_position) if start != null else Vector3.ZERO
	var map := root.get_node_or_null("Map") as EmberMapLoader
	_world_editor.shape_panel.open_for(root, parent, get_undo_redo(), position, map.imported_tile_size if map != null and map.imported_tile_size > 0 else 16.0)
	_world_editor.show_shape_panel()


func _new_compact_map() -> void:
	if is_instance_valid(_world_editor) and _world_editor._panel_host.is_active("map"):
		_world_editor._panel_host.reveal()
		return
	if is_instance_valid(_world_editor) and not _world_editor.can_leave_panel(): return
	if not is_instance_valid(_compact_map_panel):
		_stop_scene_object_brush()
		var panel := preload("res://addons/ember_import/ember_compact_map_dialog.gd").new()
		_compact_map_panel = panel
		panel.created.connect(func(path: String) -> void:
			_cancel_compact_map_creation()
			preload("res://addons/ember_import/ember_editor_filesystem.gd").request()
			EditorInterface.open_scene_from_path(path)
		)
		panel.cancel_requested.connect(_cancel_compact_map_creation)
	_world_editor.show_map_creation_panel(_compact_map_panel)
	_compact_map_panel.open_for()


func _cancel_compact_map_creation() -> void:
	if not is_instance_valid(_compact_map_panel): return
	var panel := _compact_map_panel
	_compact_map_panel = null
	panel.clear_preview(); panel.hide()
	_world_editor.close_map_creation_panel()
	panel.queue_free()


func _extend_compact_map() -> void:
	_world_editor.begin_section_selection()


func _extend_compact_map_by_address() -> void:
	var root := EditorInterface.get_edited_scene_root()
	var map := root.find_child("Map", true, false) as EmberMapLoader if root != null else null
	if map == null or map.compact_terrain == null:
		_world_editor._status("Откройте компактную карту, чтобы добавить участок.")
		return
	if is_instance_valid(_compact_extension_dialog):
		_compact_extension_dialog.call("open_for", map)
		return
	var dialog := preload("res://addons/ember_import/ember_compact_map_extension_dialog.gd").new() as ConfirmationDialog
	_compact_extension_dialog = dialog
	EditorInterface.get_base_control().add_child(dialog)
	if not _world_editor.is_connected("compact_extension_preview_ready", Callable(self, "_on_compact_extension_preview_ready")):
		_world_editor.connect("compact_extension_preview_ready", Callable(self, "_on_compact_extension_preview_ready"))
	dialog.connect("preview_requested", func(direction: String, mode: String) -> void:
		var error: String = _world_editor.preview_compact_extension(direction, mode, dialog.call("section_index"), dialog.call("section_address"))
		if not error.is_empty():
			var draft: Dictionary = _world_editor.sessions.open_map(map, root)
			var mismatch: bool = not draft.is_empty() and map.authored_size_blocks != Vector2i(draft.resource.width / 16, draft.resource.depth / 16)
			dialog.call("show_error", error, mismatch)
	)
	dialog.connect("extent_repair_requested", func() -> void:
		var error: String = _world_editor.repair_compact_map_extent()
		if not error.is_empty(): dialog.call("show_error", error, true)
		else: dialog.call("open_for", map)
	)
	dialog.connect("requested", func(direction: String, mode: String) -> void:
		var error: String = _world_editor.extend_compact_map(direction, mode, dialog.call("section_index"), dialog.call("section_address"))
		if not error.is_empty():
			dialog.call("show_error", error)
			return
		_compact_extension_dialog = null
		dialog.queue_free()
	)
	dialog.canceled.connect(func() -> void:
		_world_editor.clear_compact_extension_preview()
		_compact_extension_dialog = null
		dialog.queue_free()
	)
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible and _compact_extension_dialog == dialog:
			_world_editor.clear_compact_extension_preview()
			_compact_extension_dialog = null
			dialog.queue_free()
	)
	dialog.call("open_for", map)


func _on_compact_extension_preview_ready() -> void:
	if is_instance_valid(_compact_extension_dialog):
		_compact_extension_dialog.call("show_preview_ready")


func _new_voxel_tree() -> void:
	_open_voxel_tree_dialog(null)


func _new_voxel_tree_variant(model_id: String) -> void:
	var creation := preload("res://addons/ember_import/ember_voxel_tree_object_creation.gd")
	var recipe := creation.load_recipe(model_id)
	if recipe == null:
		if _object_library:
			_object_library.show_status("Для %s не найден рецепт большого дерева." % model_id, true)
		return
	if not preload("res://addons/ember_import/ember_voxel_generator.gd").editing_fields(recipe).is_empty():
		_edit_voxel_library_template(model_id)
		var workspace := EditorInterface.get_base_control().find_child(SURFACE_WORKSPACE_NODE, true, false) as EmberVoxelSculptWorkspace
		if workspace != null and workspace._resource != null and workspace._resource.model_id == model_id:
			workspace._sidebar_tabs.current_tab = 2
		return
	_open_voxel_tree_dialog(recipe)


func _open_voxel_tree_dialog(recipe: Resource) -> void:
	if is_instance_valid(_generation_panel):
		var keep: bool = _generation_panel.session.running or not _generation_panel.session.candidates.is_empty()
		if keep:
			_resume_generation_workshop()
			make_bottom_panel_item_visible(_generation_panel)
			_generation_panel._status.text = "Открыт текущий набор. Для другого шаблона сначала сохраните лучшие и закройте набор."
			return
	if not is_instance_valid(_generation_panel):
		_generation_panel = preload("res://addons/ember_import/ember_voxel_generation_panel.gd").new()
		add_control_to_bottom_panel(_generation_panel, "Генерация")
		_generation_panel.assets_changed.connect(func(id: String):
			if is_instance_valid(_object_library): _object_library.refresh(id)
		)
		_generation_panel.edit_requested.connect(_edit_voxel_library_template)
		_generation_panel.studio_requested.connect(_resume_generation_workshop)
		_generation_panel.close_requested.connect(func():
			remove_control_from_bottom_panel(_generation_panel)
			_generation_panel.queue_free()
			_generation_panel = null
		)
	_generation_initialization_pending = true
	_generation_next_recipe = recipe
	_resume_generation_workshop()


func _resume_generation_workshop() -> void:
	var path: String = preload("res://addons/ember_import/ember_voxel_generation_session.gd").STUDIO_PATH
	EditorInterface.open_scene_from_path(path)
	EditorInterface.set_main_screen_editor("3D")
	_bind_generation_workshop.call_deferred()


func _bind_generation_workshop() -> void:
	if not is_instance_valid(_generation_panel): return
	var root := EditorInterface.get_edited_scene_root()
	if root == null or root.scene_file_path != preload("res://addons/ember_import/ember_voxel_generation_session.gd").STUDIO_PATH: return
	if _generation_initialization_pending:
		_generation_initialization_pending = false
		_generation_panel.open_for({"root": root, "parent": root, "undo": get_undo_redo(),
			"world_size": 1.0, "position": Vector3.ZERO}, _generation_next_recipe)
		_generation_next_recipe = null
	else:
		_generation_panel.scene_context_changed(root, get_undo_redo())
	make_bottom_panel_item_visible(_generation_panel)


func _voxel_canvas_is_clean() -> bool:
	var workspace := EditorInterface.get_base_control().find_child(SURFACE_WORKSPACE_NODE,true,false) as EmberVoxelSculptWorkspace
	return workspace == null or not workspace.has_unsaved_changes()

func _open_selected_canvas(separating := false) -> void:
	_stop_scene_object_brush()
	var selection := EditorInterface.get_selection().get_selected_nodes()
	if not separating and selection.size()==1 and selection[0] is Node3D and not selection[0] is EmberVoxelProp:
		_open_voxel_assembly(selection[0])
		return
	if selection.is_empty() or selection.size()>32 or (separating and selection.size()!=1) or selection.any(func(node):return not node is EmberVoxelProp):
		push_warning("Выберите1–32 объёмных объекта; для разбора — одну склейку.")
		return
	if not _world_editor.open_object_canvas(selection[0]):return
	if separating or selection.size()>1:
		var workspace:=EditorInterface.get_base_control().find_child(SURFACE_WORKSPACE_NODE,true,false) as EmberVoxelSculptWorkspace
		workspace.open_scene_forms(selection,separating)


func _walk_surface_selected() -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	if selected.size() != 1 or not selected[0] is Node3D:
		push_warning("Выберите одну группу настила, объект или существующую поверхность прохода.")
		return
	# Tool-script hot reload does not rebuild an already constructed panel.
	# Reopening the command must expose controls added since its construction.
	if is_instance_valid(_walk_surface_panel) and not is_instance_valid(_walk_surface_panel.get("_replace")):
		remove_control_from_bottom_panel(_walk_surface_panel)
		_walk_surface_panel.queue_free()
		_walk_surface_panel = null
	if not is_instance_valid(_walk_surface_panel):
		_walk_surface_panel = preload("res://addons/ember_import/ember_walk_surface_panel.gd").new()
		add_control_to_bottom_panel(_walk_surface_panel, "Опора")
		_walk_surface_panel.closed.connect(_close_walk_surface_panel)
	make_bottom_panel_item_visible(_walk_surface_panel)
	if not _walk_surface_panel.open_for(selected[0], EditorInterface.get_edited_scene_root(), get_undo_redo()):
		push_warning(_walk_surface_panel._status.text)

func _close_walk_surface_panel() -> void:
	if is_instance_valid(_walk_surface_panel) and _walk_surface_panel.is_visible_in_tree():
		hide_bottom_panel()

func _scene_assembly_command(command: int) -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	var root := EditorInterface.get_edited_scene_root()
	if command == 4 and _world_editor._duplicate_mode and selected.size() == 1 and _world_editor.duplicate_panel.placement.target() == selected[0]:
		_world_editor.show_duplicate_panel(); return
	if not _world_editor.can_leave_panel(): return
	var operation := preload("res://addons/ember_import/ember_voxel_scene_assembly.gd").new()
	if command == 2:
		if operation.group(selected, root, get_undo_redo()) == null:
			push_warning(operation.error)
		return
	if command == 3:
		if selected.size() != 1 or not selected[0] is Node3D:
			push_warning("Выберите одну группу voxel-деталей.")
		elif not operation.ungroup(selected[0], root, get_undo_redo()):
			push_warning(operation.error)
		return
	if selected.size() != 1 or not selected[0] is EmberVoxelProp:
		push_warning("Для дублирования выберите одну voxel-деталь, не всю группу.")
		return
	if command == 5:
		if _last_duplicate_step.is_zero_approx():
			push_warning("Сначала выполните «Дублировать со смещением…». Повтор создаёт одну копию выбранной детали с прежним мировым шагом.")
		elif not operation.prepare_copies(selected[0], root, _last_duplicate_step, 1) or operation.commit_copies(get_undo_redo()).is_empty():
			push_warning(operation.error)
		return
	if not _world_editor.duplicate_panel.open_for(selected[0], root, get_undo_redo()):
		push_warning(_world_editor.duplicate_panel._status.text); return
	_world_editor.show_duplicate_panel()

func _place_voxel_selection() -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	if selected.size() != 1 or not selected[0] is Node3D:
		push_warning("Выберите один voxel-объект или существующую группу его частей.")
		return
	if _world_editor._placement_mode and _world_editor.placement_panel.placement.target() == selected[0]:
		_world_editor.show_placement_panel(); return
	if not _world_editor.can_leave_panel(): return
	var root := EditorInterface.get_edited_scene_root()
	var session := preload("res://addons/ember_import/ember_voxel_placement_session.gd").new()
	if not session.open(selected[0],root,get_undo_redo()):
		push_warning(session.error)
		return
	if not _world_editor.placement_panel.open_for(session):
		push_warning("Не удалось открыть точную voxel-расстановку.")
		return
	_world_editor.show_placement_panel()


func _split_voxel_object() -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	var scene := EditorInterface.get_edited_scene_root()
	if selected.size() == 1 and _world_editor._panel_host.is_active("split") and _world_editor.split_panel.matches_context(selected[0],scene):
		_world_editor._panel_host.reveal(); return
	if not _world_editor.can_leave_panel(): return
	if selected.size() != 1 or not selected[0] is EmberVoxelProp:
		push_warning("Выберите один voxel-объект. Для простой формы сначала выполните «Форму в voxel…».")
		return
	_world_editor.split_panel.open_split(selected[0],scene,get_undo_redo())
	_world_editor._panel_host.open("split")

func _convert_voxel_form() -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	var root := EditorInterface.get_edited_scene_root()
	if selected.size() == 1 and _world_editor._panel_host.is_active("conversion") and _world_editor.conversion_panel.matches_context(selected[0],root):
		_world_editor._panel_host.reveal(); return
	if not _world_editor.can_leave_panel(): return
	if selected.size() != 1:
		push_warning("Выберите одну простую форму или её контейнер в дереве сцены.")
		return
	var conversion := preload("res://addons/ember_import/ember_voxel_primitive_conversion.gd")
	var inspection := conversion.inspect(selected[0],root)
	if inspection.get("alignable",false):
		var target_ref := weakref(selected[0])
		var root_ref := weakref(root)
		var prompt := ConfirmationDialog.new()
		prompt.title = "Совместить коллизию"
		prompt.dialog_text = inspection.error
		prompt.get_ok_button().text = "Совместить коллизию с моделью"
		EditorInterface.get_base_control().add_child(prompt)
		prompt.confirmed.connect(func():
			if conversion.align_collision(target_ref.get_ref(),root_ref.get_ref(),get_undo_redo()):
				push_warning("Коллизия совмещена. Нажмите «Форму в voxel…» повторно. Ctrl+Z отменяет совмещение.")
			else:
				push_warning("Объект или сцена изменились: совмещение отменено. Выберите форму заново.")
			prompt.queue_free()
		)
		prompt.canceled.connect(prompt.queue_free)
		prompt.popup_centered()
		return
	var map := root.get_node_or_null("Map") as EmberMapLoader
	if _world_editor.conversion_panel.open_conversion(selected[0],root,get_undo_redo(),map.imported_tile_size if map != null and map.imported_tile_size > 0 else 16.0):
		_world_editor._panel_host.open("conversion")


func _stop_scene_object_brush() -> void:
	if is_instance_valid(_detail_brush): _detail_brush.deactivate()
	if is_instance_valid(_object_brush):
		_object_brush.deactivate()


func _activate_detail_brush(kind_index := -1) -> void:
	if not is_instance_valid(_world_editor) or not _world_editor.can_leave_panel(): return
	var scene := EditorInterface.get_edited_scene_root() as Node3D
	var map := scene.find_child("Map", true, false) as EmberMapLoader if scene != null else null
	if map == null: return
	_stop_scene_object_brush()
	if _world_surface_selector != null: _world_surface_selector.get("_select_button").button_pressed = false
	if _battlefield_painter != null: _battlefield_painter.get("_enabled").button_pressed = false
	if is_instance_valid(_walk_surface_panel) and _walk_surface_panel.get("_brush") != null: _walk_surface_panel.get("_brush").select(0)
	if not _world_editor._panel_host.open("details"): return
	if _detail_brush.activate_details(scene, map, get_undo_redo()):
		if kind_index >= 0:
			_detail_brush.controls.kind.select(kind_index)
			_detail_brush.select_kind(kind_index)
		_world_editor.plugin._world_editor_dock.make_visible()


func _activate_object_brush(model_id: String) -> void:
	if is_instance_valid(_world_editor) and not _world_editor.can_leave_panel(): return
	if is_instance_valid(_world_editor) and (_world_editor.dragging or not _world_editor.grab.is_empty()):
		_world_editor._status("Подождите завершения мазка или отмените его Esc.")
		return
	var root := EditorInterface.get_edited_scene_root() as Node3D
	var map := root.find_child("Map", true, false) as EmberMapLoader if root != null else null
	var props := map.get_node_or_null("Props") as Node3D if map != null else null
	if props == null:
		_object_library.show_status("Не найден контейнер Map/Props.", true)
		return
	var tile_size := map.imported_tile_size if map.imported_tile_size > 0 else 16.0
	var path := EmberVoxelPrefab.prefab_path(model_id)
	var packed := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene if ResourceLoader.exists(path) else null
	if packed == null or not EmberVoxelPrefab.validate_packed(model_id, packed).get("ok", false):
		EmberVoxelPrefab.begin_import()
		packed = EmberVoxelPrefab.ensure_saved(model_id, tile_size, {})
	if packed == null or not EmberVoxelPrefab.validate_packed(model_id, packed).get("ok", false):
		_object_library.show_status("Шаблон не собран или не прошёл проверку.", true)
		return
	if _world_surface_selector != null:
		_world_surface_selector.get("_select_button").button_pressed = false
	if _battlefield_painter != null:
		_battlefield_painter.get("_enabled").button_pressed = false
	if is_instance_valid(_walk_surface_panel) and _walk_surface_panel.get("_brush") != null:
		_walk_surface_panel.get("_brush").select(0) # Preserve the support draft; stop its input only.
	if not _object_brush.activate(root, props, packed, model_id, get_undo_redo(), tile_size):
		_object_library.show_status("Не удалось подготовить превью объекта.", true)
		return
	if is_instance_valid(_world_editor) and _world_editor.active:
		_world_editor.remember_object(model_id)
	else:
		_open_object_brush_settings()


func _open_object_brush_settings() -> void:
	if not _object_brush.active:
		_open_voxel_object_library()
		return
	if is_instance_valid(_world_editor) and _world_editor._panel_host.is_active("objects"):
		_world_editor.show_object_brush_panel()
		return
	if not is_instance_valid(_world_editor) or not _world_editor.can_leave_panel(): return
	_object_brush.cancel_stroke()
	_world_editor.show_object_brush_panel()


func _create_voxel_prop(model_id: String, anchor: Node3D) -> void:
	_stop_scene_object_brush()
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		return
	var map := root.find_child("Map", true, false) as EmberMapLoader
	var props := map.get_node_or_null("Props") if map != null else null
	if map == null or props == null:
		if _dock:
			_dock.show_status("Не найден контейнер Map/Props.", true)
		if _object_library:
			_object_library.show_status("Не найден контейнер Map/Props.", true)
		return
	var tile_size := map.imported_tile_size if map.imported_tile_size > 0.0 else 16.0
	var prefab_path := EmberVoxelPrefab.prefab_path(model_id)
	var packed := ResourceLoader.load(
		prefab_path,
		"",
		ResourceLoader.CACHE_MODE_REPLACE,
	) as PackedScene if ResourceLoader.exists(prefab_path) else null
	var report := EmberVoxelPrefab.validate_packed(model_id, packed)
	if packed == null or not bool(report.get("ok", false)):
		var stats := {}
		EmberVoxelPrefab.begin_import()
		packed = EmberVoxelPrefab.ensure_saved(model_id, tile_size, stats)
	if packed == null:
		if _dock:
			_dock.show_status("Prefab %s не собран: проверьте voxel-исходник." % model_id, true)
		if _object_library:
			_object_library.show_status("Prefab %s не собран: проверьте voxel-исходник." % model_id, true)
		return
	report = EmberVoxelPrefab.validate_packed(model_id, packed)
	if not bool(report.get("ok", false)):
		if _dock:
			_dock.show_status("Prefab %s не прошёл проверку: %s" % [model_id, "; ".join(report.get("errors", []))], true)
		if _object_library:
			_object_library.show_status("Prefab %s не прошёл проверку: %s" % [model_id, "; ".join(report.get("errors", []))], true)
		return
	var world_position := Vector3.ZERO
	if is_instance_valid(anchor) and (anchor == root or root.is_ancestor_of(anchor)):
		world_position = anchor.global_position + Vector3(tile_size, 0.0, 0.0)
	else:
		var start := root.find_child("player_start", true, false) as Node3D
		if start != null:
			world_position = start.global_position
	var prop := EmberSceneAuthoring.make_model_instance(
		root,
		packed,
		model_id,
		(props as Node3D).to_local(world_position),
	)
	if prop == null:
		if _dock:
			_dock.show_status("Не удалось создать instance %s." % model_id, true)
		if _object_library:
			_object_library.show_status("Не удалось создать instance %s." % model_id, true)
		return
	prop.configure_voxel_scale(prop.voxels_per_block, tile_size)
	var undo_redo := get_undo_redo()
	undo_redo.create_action("Добавить Ember voxel prefab", UndoRedo.MERGE_DISABLE, root)
	undo_redo.add_do_method(self, "_add_authored_voxel", props, prop, root)
	undo_redo.add_do_reference(prop)
	undo_redo.add_undo_method(self, "_remove_authored_voxel", props, prop)
	undo_redo.commit_action()


func _add_authored_voxel(parent: Node, prop: EmberVoxelProp, root: Node) -> void:
	EmberSceneAuthoring.attach_model_instance(root, parent, prop)
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(prop)
	EditorInterface.mark_scene_as_unsaved()
	preload("res://addons/ember_import/ember_editor_filesystem.gd").request()
	if _dock:
		_dock.show_status("Добавлен %s в Map/Props · %s. Ctrl+Z отменяет." % [prop.model_id, prop.placement_id])
		_dock.refresh()
	if _object_library:
		_object_library.show_status("Добавлен %s · Ctrl+Z отменяет." % prop.name)
		_object_library.refresh_context(prop, true, "Место: рядом с «%s» · смещение +X" % prop.name)


func _remove_authored_voxel(parent: Node, prop: EmberVoxelProp) -> void:
	var selection := EditorInterface.get_selection()
	if selection:
		selection.remove_node(prop)
	if prop.get_parent() == parent:
		parent.remove_child(prop)
	EditorInterface.mark_scene_as_unsaved()
	if _dock:
		_dock.show_status("Добавление voxel-prefab отменено.")
		_dock.refresh()
	if _object_library:
		_object_library.show_status("Добавление объекта отменено через Ctrl+Z.")


func _on_scene_changed(root: Node) -> void:
	if not is_instance_valid(_mechanism_inspector) or _mechanism_inspector._scene != root: _clear_mechanism_inspector()
	if is_instance_valid(_mechanism_world_wires): _mechanism_world_wires.set_scene(root)
	if is_instance_valid(_compact_extension_dialog):
		_compact_extension_dialog.hide()
	if is_instance_valid(_world_editor): _world_editor.scene_changed(root)
	if is_instance_valid(_object_brush):
		_object_brush.deactivate()
	if is_instance_valid(_walk_surface_panel):
		_walk_surface_panel.scene_context_changed(root)
	if is_instance_valid(_generation_panel):
		if root != null and root.scene_file_path == preload("res://addons/ember_import/ember_voxel_generation_session.gd").STUDIO_PATH:
			_bind_generation_workshop.call_deferred()
		else:
			_generation_panel.scene_context_changed(root, get_undo_redo())
	if _graph_workspace:
		_graph_workspace.set_scene_root(root)
	if _dock:
		_dock.refresh()
	if _object_library:
		var context := _voxel_object_library_context()
		_object_library.refresh_context(
			context.get("anchor") as Node3D,
			bool(context.get("can_place", false)),
			str(context.get("label", "Место: откройте Ember Map")),
		)
	if _battlefield_painter:
		_battlefield_painter.refresh_context()
	if _world_surface_selector:
		_world_surface_selector.refresh_context()


func _refresh_voxel_gizmos() -> void:
	if is_instance_valid(_last_selected_voxel):
		_last_selected_voxel.update_gizmos()
	if is_instance_valid(_last_selected_trigger):
		_last_selected_trigger.update_gizmos()
	_last_selected_voxel = null
	_last_selected_trigger = null
	var selection := EditorInterface.get_selection()
	if selection == null:
		if _graph_workspace:
			_graph_workspace.set_scene_selection(null)
		return
	var graph_target: Node
	for selected in selection.get_selected_nodes():
		var object:=EmberObjectInspectorModel.voxel_owner(selected)
		if object!=null:
			_last_selected_voxel=object;object.update_gizmos();graph_target=object;break
		var current := selected as Node
		while current:
			var conversation := EmberObjectInspectorModel.quest_conversation_target(current)
			if conversation != null:
				_last_selected_trigger = conversation
				_last_selected_trigger.update_gizmos()
				graph_target = current
				break
			if current is EmberInteract and EmberObjectInspectorModel.voxel_owner(current) == null:
				_last_selected_trigger = current
				_last_selected_trigger.update_gizmos()
				graph_target = current
				break
			current = current.get_parent()
		if graph_target != null:
			break
	if _graph_workspace:
		_graph_workspace.set_scene_selection(graph_target)
	if _battlefield_painter:
		_battlefield_painter.refresh_context()
	if _world_surface_selector:
		_world_surface_selector.refresh_context()
	if _object_library:
		var context := _voxel_object_library_context()
		_object_library.refresh_context(
			context.get("anchor") as Node3D,
			bool(context.get("can_place", false)),
			str(context.get("label", "Место: откройте Ember Map")),
		)
	if is_instance_valid(_world_editor):_world_editor.context_selection_changed(selection.get_selected_nodes())


func _duplicate_voxel_prop(source: EmberVoxelProp) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or not is_instance_valid(source) or source.get_parent() == null:
		if _dock:
			_dock.show_status("Не удалось определить выбранный scene-owned prefab.", true)
		return
	var map := root.find_child("Map", true, false) as EmberMapLoader
	var tile_size := map.imported_tile_size if map and map.imported_tile_size > 0.0 else 16.0
	var duplicate := EmberSceneAuthoring.make_duplicate(root, source, Vector3(tile_size, 0.0, 0.0))
	if duplicate == null:
		if _dock:
			_dock.show_status("Не удалось создать копию prefab.", true)
		return
	var parent := source.get_parent()
	var undo_redo := get_undo_redo()
	undo_redo.create_action("Дублировать Ember prefab", UndoRedo.MERGE_DISABLE, root)
	undo_redo.add_do_method(self, "_add_authored_duplicate", parent, source, duplicate, root)
	undo_redo.add_do_reference(duplicate)
	undo_redo.add_undo_method(self, "_remove_authored_duplicate", parent, duplicate)
	undo_redo.commit_action()


func _add_authored_duplicate(
	parent: Node,
	source: EmberVoxelProp,
	duplicate: EmberVoxelProp,
	root: Node,
) -> void:
	EmberSceneAuthoring.attach_duplicate(root, source, parent, duplicate)
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(duplicate)
	EditorInterface.mark_scene_as_unsaved()
	if _dock:
		_dock.show_status("Создан %s · новый placement_id · сдвиг +X. Ctrl+Z отменяет." % duplicate.placement_id)
		_dock.refresh()


func _remove_authored_duplicate(parent: Node, duplicate: EmberVoxelProp) -> void:
	var selection := EditorInterface.get_selection()
	if selection:
		selection.remove_node(duplicate)
	if duplicate.get_parent() == parent:
		parent.remove_child(duplicate)
	EditorInterface.mark_scene_as_unsaved()
	if _dock:
		_dock.show_status("Дублирование отменено.")
		_dock.refresh()
