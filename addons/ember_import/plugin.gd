@tool
extends EditorPlugin

const ConstructionDraw = preload("res://scripts/ember_construction_draw.gd")
const SavedMapPreparation = preload("res://addons/ember_import/ember_saved_map_preparation.gd")
var _saved_map_preparation: Node

const TerrainCacheExport = preload("res://addons/ember_import/ember_terrain_cache_export.gd")
var _terrain_cache_export: EditorExportPlugin

const EmberToolsDock = preload("res://addons/ember_import/ember_tools_dock.gd")
const SceneAssets = preload("res://addons/ember_import/ember_scene_asset_library.gd")
const FacadeAssetAuthoring = preload("res://addons/ember_import/ember_facade_asset_authoring.gd")
const Warehouse = preload("res://addons/ember_import/ember_scene_asset_warehouse.gd")
const AssetDraftBox = preload("res://prefabs/workshop/asset_draft_box.tscn")
const EmberVoxelObjectLibrary = preload("res://addons/ember_import/ember_voxel_object_library_panel.gd")
const EditorPreparation = preload("res://addons/ember_import/ember_editor_preparation.gd")
var _editor_preparation
const ObjectBrush = preload("res://addons/ember_import/ember_voxel_object_brush.gd")
const DetailBrush = preload("res://addons/ember_import/ember_detail_brush.gd")
var _detail_brush: Node
var _detail_bottom: PanelContainer
var _detail_bottom_tab: Button
var _detail_workspace_parent: Control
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
const NativeConstruction = preload("res://addons/ember_import/ember_native_construction.gd")
var _native_construction: NativeConstruction
const NativeActors = preload("res://addons/ember_import/ember_native_actors.gd")
var _native_actors: NativeActors
const QuestPointTool = preload("res://addons/ember_import/ember_quest_point_tool.gd")
var _quest_point_tool: QuestPointTool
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
var _mechanism_tools: VBoxContainer
var _mechanism_link_tool: VBoxContainer
var _mechanism_wire_tool: VBoxContainer
var _mechanism_parts: VBoxContainer
var _mechanism_select_tool := Callable()
var _mechanism_detail_kind := ""
var _mechanism_item_id := ""
var _mechanism_item_height := 0.0
var _mechanism_detail_hint: Label
var _mechanism_parts_tab: Button
var _rope_route: Array[Node3D] = []
var _rope_preview: MeshInstance3D
var _mechanism_scene_states := {}
var _story_authoring_dialog: ConfirmationDialog
const COMBAT_LAB_SCENE := "res://scenes/combat_lab.tscn"
const COMBAT_ARENA_E2_SCENE := "res://scenes/combat/arenas/colored_crossing.tscn"
const COMBAT_ARENA_E3_SCENE := "res://scenes/combat/arenas/thaw_keeper.tscn"
const SURFACE_MAIN_SCREEN := "Surface Canvas"
const SURFACE_WORKSPACE_NODE := "EmberSurfaceCanvasWorkspace"
var _voxel_object_toolbar: HFlowContainer
var _native_location_toolbar: HBoxContainer
var _spatial_toolbar: HFlowContainer
var _screen_buttons: Control
var _chrome_update_queued := false
var _native_toolbar_flags: Array[Dictionary] = []
const GRAPH_LAYOUT_SECTION := "EmberGraph"
const GRAPH_LAYOUT_WORKSPACE := "workspace_layout"

var _dock: VBoxContainer
var _object_library
var _scene_import_dialog: EditorFileDialog
var _scene_import_name: ConfirmationDialog
var _scene_import_key: LineEdit
var _scene_import_facade: OptionButton
var _scene_import_source := ""
var _scene_import_busy := false
var _facade_authoring: FacadeAssetAuthoring
var _generation_panel
var _generation_initialization_pending := false
var _generation_next_recipe: Resource
var _voxel_gizmo: EditorNode3DGizmoPlugin
var _trigger_gizmo: EditorNode3DGizmoPlugin
var _walk_surface_gizmo: EditorNode3DGizmoPlugin
var _water_obstacle_gizmo: EditorNode3DGizmoPlugin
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
	Warehouse.configure_editor_setting()
	_saved_map_preparation = SavedMapPreparation.new()
	add_child(_saved_map_preparation)
	_saved_map_preparation.status_changed.connect(func(message: String, failed: bool):
		if is_instance_valid(_world_editor) and is_instance_valid(_world_editor.scene) and _world_editor.scene.scene_file_path == _saved_map_preparation._active and _world_editor.sessions.dirty_count(_world_editor.scene) == 0:
			_world_editor._status(message)
		if failed: push_warning(message)
	)
	scene_saved.connect(_prepare_saved_map)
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
	_voxel_object_toolbar = HFlowContainer.new()
	var object_library := Button.new()
	object_library.name = "VoxelLibrary"
	object_library.text = "Объекты"
	object_library.tooltip_text = "Открыть нижнюю полку voxel-объектов."
	object_library.pressed.connect(_open_voxel_object_library)
	_voxel_object_toolbar.add_child(object_library)
	var create_shape := Button.new()
	create_shape.name = "CreateVoxelShape"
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
	place_object.name = "PlaceVoxelSelection"
	place_object.text = "Точная расстановка…"
	place_object.tooltip_text = "Координаты и смещения в voxel, pivot, привязка и поворот выбранного объекта или сборки."
	place_object.pressed.connect(_place_voxel_selection)
	_voxel_object_toolbar.add_child(place_object)
	var more := MenuButton.new()
	more.name = "VoxelSelectionActions"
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
	_add_spatial_toolbar(_voxel_object_toolbar)
	var maps := MenuButton.new()
	maps.name = "EmberMaps"
	maps.text = "Карты"
	maps.tooltip_text = "Открыть игровую карту в этом редакторе."
	var map_popup := maps.get_popup()
	map_popup.about_to_popup.connect(_fill_map_menu.bind(map_popup))
	map_popup.id_pressed.connect(func(id: int):
		var path := str(map_popup.get_item_metadata(map_popup.get_item_index(id)))
		EditorInterface.open_scene_from_path(path)
	)
	_add_spatial_toolbar(maps)
	_native_location_toolbar = HBoxContainer.new()
	_native_location_toolbar.name = "EmberNativeLocationToolbar"
	_native_location_toolbar.hide()
	var terrain_button := Button.new()
	terrain_button.name = "SelectNativeTerrain"
	terrain_button.text = "Земля и трава"
	terrain_button.tooltip_text = "Выбрать Terrain3D и открыть штатные кисти."
	terrain_button.pressed.connect(_select_native_terrain)
	_native_location_toolbar.add_child(terrain_button)
	var cover_button := Button.new()
	cover_button.name = "OpenNativeCoverBrush"
	cover_button.text = "Покрытия"
	cover_button.tooltip_text = "Рисовать листья, мох и другие покрытия по земле и объектам."
	cover_button.pressed.connect(_activate_detail_brush)
	_native_location_toolbar.add_child(cover_button)
	var assets_button := Button.new()
	assets_button.name = "OpenSceneAssets"
	assets_button.text = "Ассеты"
	assets_button.tooltip_text = "Открыть готовые сцены для расстановки на карте."
	assets_button.pressed.connect(_open_voxel_object_library)
	_native_location_toolbar.add_child(assets_button)
	var construction_button := Button.new()
	construction_button.name = "OpenNativeConstruction"
	construction_button.text = "Застройка"
	construction_button.toggle_mode = true
	construction_button.tooltip_text = "Строить улицы, размечать участки и редактировать дома."
	_native_location_toolbar.add_child(construction_button)
	_native_construction = NativeConstruction.new()
	_native_construction.name = "EmberNativeConstruction"
	add_child(_native_construction)
	construction_button.pressed.connect(func() -> void:
		_close_detail_brush()
		if is_instance_valid(_quest_point_tool) and _quest_point_tool.active():
			_quest_point_tool.close()
		if is_instance_valid(_native_actors): _native_actors.close()
	)
	_native_construction.attach(self, construction_button)
	var actors_button := Button.new()
	actors_button.name = "OpenNativeActors"
	actors_button.text = "NPC и враги"
	actors_button.toggle_mode = true
	actors_button.tooltip_text = "Расставить персонажей на Terrain3D и задать маршруты."
	_native_location_toolbar.add_child(actors_button)
	_native_actors = NativeActors.new()
	_native_actors.name = "EmberNativeActors"
	add_child(_native_actors)
	_native_actors.attach(self, actors_button)
	actors_button.pressed.connect(_toggle_native_actors)
	_add_spatial_toolbar(_native_location_toolbar)
	_object_brush = ObjectBrush.new()
	add_child(_object_brush)
	_detail_brush = DetailBrush.new()
	add_child(_detail_brush)
	_object_brush_button = Button.new()
	_object_brush_button.name = "VoxelObjectBrush"
	_object_brush_button.text = "Кисть объектов…"
	_object_brush_button.pressed.connect(_open_object_brush_settings)
	_voxel_object_toolbar.add_child(_object_brush_button)
	_object_brush.changed.connect(func() -> void:
		_queue_chrome_update()
		_object_brush_button.text = "Кисть: %s…" % _object_brush.model_id.trim_prefix("vox_").left(18) if _object_brush.active else "Кисть объектов…"
		_object_brush_button.tooltip_text = "Активна: %s · ЛКМ/мазок · Esc выключает" % _object_brush.model_id if _object_brush.active else "Выберите объект в библиотеке → Расставлять кистью"
		if is_instance_valid(_world_editor):
			if _object_brush.active:
				_world_editor._sync_object_brush_controls()
			else:
				_world_editor.close_object_brush_panel()
	)
	_object_brush.stroke_committed.connect(func(count: int) -> void:
		if is_instance_valid(_object_library):
			var message := "Модуль поставлен · Ctrl+Z отменяет." if _object_brush.is_hedge_module() else "Кисть: добавлено %d · Ctrl+Z отменяет весь мазок." % count
			_object_library.show_status(message)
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
	_water_obstacle_gizmo = preload("res://addons/ember_import/ember_water_obstacle_gizmo.gd").new()
	add_node_3d_gizmo_plugin(_water_obstacle_gizmo)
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
	_object_library.import_scene_requested.connect(_open_scene_import)
	_object_library.update_scene_requested.connect(_update_scene_source)
	_object_library.warehouse_import_requested.connect(_import_warehouse_asset)
	_object_library.draft_requested.connect(_add_asset_draft)
	_object_library.replace_draft_requested.connect(_replace_asset_draft)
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
	_graph_workspace.quest_conversation_transfer_requested.connect(_transfer_graph_quest_conversation)
	_graph_workspace.quest_conversation_create_requested.connect(_create_graph_quest_conversation)
	_graph_workspace.quest_object_placement_requested.connect(_create_graph_quest_object_placement)
	_graph_workspace.quest_reach_zone_requested.connect(_create_graph_quest_reach_zone)
	_graph_workspace.quest_reach_point_requested.connect(_begin_graph_quest_point)
	_quest_point_tool = QuestPointTool.new()
	add_child(_quest_point_tool)
	_quest_point_tool.attach(self)
	_quest_point_tool.placed.connect(_place_graph_quest_point)
	_quest_point_tool.canceled.connect(_cancel_graph_quest_point)
	main_screen_changed.connect(_quest_point_screen_changed)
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
	_add_spatial_toolbar(_battlefield_toolbar)
	_world_surface_selector = EmberWorldSurfaceSelectorScript.new()
	_world_surface_selector.configure(self, get_editor_interface())
	_world_surface_selector.surface_edit_requested.connect(_open_world_surface)
	_world_surface_toolbar = _world_surface_selector.build_toolbar()
	_add_spatial_toolbar(_world_surface_toolbar)
	_world_editor = WorldEditor.new()
	add_child(_world_editor)
	_world_editor.configure(self,get_undo_redo())
	_water_preview_debugger = WaterPreviewDebugger.new()
	_water_preview_debugger.apply_settings = _apply_water_preview_settings
	_water_preview_debugger.apply_camera = _apply_camera_preview_settings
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
	_add_spatial_toolbar(_world_editor_toolbar)
	_world_editor_sidebar = _world_editor.build_sidebar()
	_detail_workspace_parent = _world_editor._detail_brush_workspace.get_parent()
	_detail_bottom = PanelContainer.new()
	_detail_bottom.custom_minimum_size.y = 160
	_detail_bottom_tab = add_control_to_bottom_panel(_detail_bottom, "Покрытия")
	_detail_bottom_tab.hide()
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
	_mechanism_world_wires.docked_graph = true
	_register_mechanism_dock()
	_mechanism_world_wires.editing_changed.connect(_set_mechanism_editing)
	EditorInterface.get_selection().selection_changed.connect(_refresh_mechanism_selection)
	_add_spatial_toolbar(_mechanism_world_wires)
	EditorInterface.get_base_control().get_viewport().size_changed.connect(_queue_chrome_update)
	_queue_chrome_update()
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
	if is_instance_valid(_detail_bottom) and _detail_bottom.get_child_count() > 0: value = false
	if is_instance_valid(_world_editor) and _world_editor._uses_compact_workspace(): value = false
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


func _apply_camera_preview_settings(scene_path: String, node_path: NodePath, values: Dictionary) -> Dictionary:
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null or scene.scene_file_path != scene_path:
		return {"ok": false, "message": "Открой исходную карту в редакторе и повтори."}
	if not _interact_actions.apply_camera_tuning(scene, node_path, values):
		return {"ok": false, "message": "Зона изменилась или настройки некорректны. Перезапусти F6."}
	if EditorInterface.save_scene() != OK:
		return {"ok": false, "message": "Настройки применены в редакторе. Проверь сохранение карты."}
	return {"ok": true, "message": "Зона сохранена в карте."}



func _prepare_saved_map(path: String) -> void:
	_bake_saved_construction.call_deferred(path)
	# Interior rooms have no terrain or foliage to prepare.
	var root := EditorInterface.get_edited_scene_root()
	if root != null and root.scene_file_path == path:
		if NativeConstruction.Rooms.find_map(root) != null: return
		var map := root as EmberMapLoader
		if map == null: map = root.get_node_or_null("Map") as EmberMapLoader
		if map != null and map.authored_terrain3d != null and map.compact_terrain == null: return
	if is_instance_valid(_saved_map_preparation): _saved_map_preparation.request.call_deferred(path)

func _bake_saved_construction(path: String) -> void:
	var error := ConstructionDraw.bake_saved(path)
	if error != OK and error != ERR_BUSY:
		push_warning("Готовые меши построек не сохранены для %s: %s" % [path, error_string(error)])


func _add_spatial_toolbar(control: Control) -> void:
	if not is_instance_valid(_spatial_toolbar):
		_spatial_toolbar = HFlowContainer.new(); _spatial_toolbar.name = "EmberSpatialToolbar"
		_spatial_toolbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _spatial_toolbar)
		var native_row := _spatial_toolbar.get_parent() as Control
		for container in [native_row, native_row.get_parent() as Control]:
			if container != null:
				_native_toolbar_flags.append({"node": weakref(container), "horizontal": container.size_flags_horizontal})
				container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spatial_toolbar.add_child(control)

func _remove_spatial_toolbar(control: Control) -> void:
	if is_instance_valid(_spatial_toolbar) and control.get_parent() == _spatial_toolbar:
		_spatial_toolbar.remove_child(control)
	else: remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, control)

func _queue_chrome_update(_child: Node = null) -> void:
	if _chrome_update_queued: return
	_chrome_update_queued = true; _fit_editor_chrome.call_deferred()

func _authored_location_terrain(root: Node) -> Node3D:
	if root == null:
		return null
	var map := root as EmberMapLoader
	if map == null:
		map = root.find_child("Map", true, false) as EmberMapLoader
	return map.authored_terrain3d if is_instance_valid(map) else null


func _select_native_terrain() -> void:
	_close_detail_brush()
	if is_instance_valid(_quest_point_tool) and _quest_point_tool.active(): _quest_point_tool.close()
	if is_instance_valid(_native_construction): _native_construction.close()
	if is_instance_valid(_native_actors): _native_actors.close()
	var terrain := _authored_location_terrain(EditorInterface.get_edited_scene_root())
	if not is_instance_valid(terrain):
		return
	EditorInterface.set_main_screen_editor("3D")
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(terrain)
	EditorInterface.edit_node(terrain)


func _toggle_native_actors() -> void:
	if not _native_actors.active():
		_close_detail_brush()
		if is_instance_valid(_quest_point_tool): _quest_point_tool.close()
		if is_instance_valid(_native_construction): _native_construction.close()
		if is_instance_valid(_mechanism_world_wires) and _mechanism_world_wires.is_editing():
			_mechanism_world_wires._toggle.button_pressed = false
		_stop_scene_object_brush()
	_native_actors.toggle()


func _fill_map_menu(popup: PopupMenu) -> void:
	popup.clear()
	var destinations := EmberMapTransition.test_destinations(true)
	for section: String in destinations:
		popup.add_separator(section)
		var maps: Dictionary = destinations[section]
		for id: String in maps:
			var path := EmberMapTransition.scene_path(id)
			if not ResourceLoader.exists(path, "PackedScene"):
				continue
			popup.add_item(str(maps[id]))
			popup.set_item_metadata(popup.item_count - 1, path)


func _refresh_location_toolbar(root: Node) -> void:
	if not is_instance_valid(_native_location_toolbar) or not is_instance_valid(_world_editor):
		return
	var terrain := is_instance_valid(_authored_location_terrain(root))
	var native := terrain or NativeConstruction.Rooms.find_map(root) != null
	_native_location_toolbar.get_node("SelectNativeTerrain").visible = terrain
	_native_location_toolbar.get_node("OpenNativeCoverBrush").visible = terrain
	_native_location_toolbar.get_node("OpenNativeActors").visible = terrain
	_native_location_toolbar.visible = native
	_world_editor_toolbar.visible = not native
	var show_voxel := false
	var selection := EditorInterface.get_selection().get_selected_nodes()
	if native and not selection.is_empty():
		show_voxel = selection.all(func(node): return is_instance_valid(EmberObjectInspectorModel.voxel_owner(node)))
	for child in _voxel_object_toolbar.get_children():
		child.visible = not native or (show_voxel and child.name in [
			"OpenSelectedCanvas", "PlaceVoxelSelection", "VoxelSelectionActions",
		])
	_voxel_object_toolbar.visible = show_voxel if native else not _world_editor.active
	if is_instance_valid(_object_library):
		_object_library.set_scene_assets_only(native)
	_queue_chrome_update()


func _fit_editor_chrome() -> void:
	_chrome_update_queued = false
	if not is_inside_tree() or not is_instance_valid(_voxel_object_toolbar): return
	var compact := get_viewport().get_visible_rect().size.x < 1800
	var natural_width := 0.0
	for child in _voxel_object_toolbar.get_children():
		if child is Control and child.visible: natural_width += child.get_combined_minimum_size().x + _voxel_object_toolbar.get_theme_constant("h_separation")
	_voxel_object_toolbar.custom_minimum_size.x = minf(natural_width, 480 * EditorInterface.get_editor_scale()) if compact else natural_width
	# Only our plugin buttons: retain their registered names for editor routing.
	# The guarded native-container lookup is optional on other Godot versions.
	if not is_instance_valid(_screen_buttons):
		_screen_buttons = EditorInterface.get_base_control().find_child("EditorMainScreenButtons", true, false)
		if is_instance_valid(_screen_buttons): _screen_buttons.child_entered_tree.connect(_queue_chrome_update)
	if not is_instance_valid(_screen_buttons): return
	for button in _screen_buttons.get_children():
		if not button is Button: continue
		var full_name := str(button.get_meta("ember_full_screen_name", button.text))
		if full_name not in ["Ember Graph", "Анимации", "Surface Canvas"]: continue
		if not button.has_meta("ember_full_screen_name"):
			button.set_meta("ember_full_screen_name", full_name)
			button.set_meta("ember_screen_tooltip", button.tooltip_text)
			button.set_meta("ember_screen_clip", button.clip_text)
			button.set_meta("ember_screen_overrun", button.text_overrun_behavior)
		button.clip_text = true if compact else bool(button.get_meta("ember_screen_clip", false))
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR if compact else int(button.get_meta("ember_screen_overrun", TextServer.OVERRUN_NO_TRIMMING))
		button.tooltip_text = full_name if compact else str(button.get_meta("ember_screen_tooltip", ""))

func _restore_screen_names() -> void:
	if not is_instance_valid(_screen_buttons): return
	for button in _screen_buttons.get_children():
		if not button is Button or not button.has_meta("ember_full_screen_name"): continue
		button.text = str(button.get_meta("ember_full_screen_name"))
		button.tooltip_text = str(button.get_meta("ember_screen_tooltip", ""))
		button.clip_text = bool(button.get_meta("ember_screen_clip", false))
		button.text_overrun_behavior = int(button.get_meta("ember_screen_overrun", TextServer.OVERRUN_NO_TRIMMING))
		for key in ["ember_full_screen_name", "ember_screen_tooltip", "ember_screen_clip", "ember_screen_overrun"]: button.remove_meta(key)

func _exit_tree() -> void:
	if is_instance_valid(_native_actors): _native_actors.release()
	if is_instance_valid(_quest_point_tool): _quest_point_tool.release()
	if is_instance_valid(_native_construction): _native_construction.release()
	_restore_screen_names()
	for saved in _native_toolbar_flags:
		var container = saved.node.get_ref()
		if is_instance_valid(container): container.size_flags_horizontal = saved.horizontal
	_native_toolbar_flags.clear()
	if scene_saved.is_connected(_prepare_saved_map): scene_saved.disconnect(_prepare_saved_map)
	if is_instance_valid(_saved_map_preparation):
		remove_child(_saved_map_preparation)
		_saved_map_preparation.free()
	# Godot 4.8 legacy main-screen docks are detached but not disposed by
	# the adapter. The plugin still owns this automatically created wrapper.
	if has_meta("_dock"):
		var main_screen_dock := get_meta("_dock") as Node
		if is_instance_valid(main_screen_dock): main_screen_dock.queue_free()
	_clear_mechanism_inspector()
	if _mechanism_dock_added and is_instance_valid(_mechanism_dock): remove_dock(_mechanism_dock)
	_mechanism_dock_added = false
	if is_instance_valid(_mechanism_dock): _mechanism_dock.queue_free()
	_mechanism_dock = null
	var mechanism_selection := EditorInterface.get_selection()
	if mechanism_selection != null and mechanism_selection.selection_changed.is_connected(_refresh_mechanism_selection):
		mechanism_selection.selection_changed.disconnect(_refresh_mechanism_selection)
	if is_instance_valid(_mechanism_world_wires):
		_remove_spatial_toolbar(_mechanism_world_wires)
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
	_close_detail_brush()
	if is_instance_valid(_detail_bottom):
		remove_control_from_bottom_panel(_detail_bottom)
		_detail_bottom.free()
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
		_remove_spatial_toolbar(_world_editor_toolbar)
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
	if is_instance_valid(_native_location_toolbar):
		_remove_spatial_toolbar(_native_location_toolbar)
		_native_location_toolbar.queue_free()
	if is_instance_valid(_voxel_object_toolbar):
		_remove_spatial_toolbar(_voxel_object_toolbar)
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
	if _water_obstacle_gizmo:
		remove_node_3d_gizmo_plugin(_water_obstacle_gizmo)
		_water_obstacle_gizmo = null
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
		_remove_spatial_toolbar(_battlefield_toolbar)
		_battlefield_toolbar.queue_free()
		_battlefield_toolbar = null
	if _world_surface_selector:
		_world_surface_selector.shutdown()
		_world_surface_selector = null
	if _world_surface_toolbar:
		_remove_spatial_toolbar(_world_surface_toolbar)
		_world_surface_toolbar.queue_free()
		_world_surface_toolbar = null
	_battlefield_paint_actions = null
	if is_instance_valid(_spatial_toolbar):
		remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _spatial_toolbar)
		_spatial_toolbar.queue_free(); _spatial_toolbar = null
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


func _open_native_actor_fighter(unit_id: String, path: String) -> void:
	_open_game_system_record("unit", unit_id, path)


func _open_game_system_record(module: String, id: String, path: String) -> void:
	if _graph_workspace == null:
		return
	EditorInterface.set_main_screen_editor("Ember Graph")
	_graph_workspace.open_game_system_record(module, id, path)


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
	if is_instance_valid(_quest_point_tool) and _quest_point_tool.active():
		return _quest_point_tool.forward_input(viewport_camera, event)
	if is_instance_valid(_native_actors) and _native_actors.active():
		return _native_actors.forward_input(viewport_camera, event)
	if is_instance_valid(_native_construction) and _native_construction._active:
		return _native_construction.forward_input(viewport_camera, event)
	if is_instance_valid(_mechanism_world_wires) and _mechanism_world_wires.is_editing():
		_stop_scene_object_brush()
		if is_instance_valid(_mechanism_wire_tool) and _mechanism_wire_tool.editing():
			return _mechanism_wire_tool.forward_input(viewport_camera, event)
		if is_instance_valid(_mechanism_link_tool) and _mechanism_link_tool.visible:
			return _mechanism_link_tool.forward_input(viewport_camera, event)
		_mechanism_world_wires._camera = viewport_camera
		if not _mechanism_detail_kind.is_empty():
			var placement := _forward_mechanism_detail_input(viewport_camera, event)
			if placement != EditorPlugin.AFTER_GUI_INPUT_PASS:
				return placement
		if is_instance_valid(_mechanism_inspector) and _mechanism_inspector.forward_wall_input(viewport_camera, event):
			update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if is_instance_valid(_detail_brush) and _detail_brush.active:
		var result: int = _detail_brush.forward_input(viewport_camera, event)
		if not _detail_brush.active: _close_detail_brush()
		return result
	if is_instance_valid(_generation_panel) and _generation_panel.context.get("root") == EditorInterface.get_edited_scene_root():
		if _generation_panel.forward_branch_input(viewport_camera, event):
			return EditorPlugin.AFTER_GUI_INPUT_STOP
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
	if is_instance_valid(_quest_point_tool) and _quest_point_tool.active():
		_quest_point_tool.draw(overlay)
		return
	if is_instance_valid(_native_actors) and _native_actors.active():
		_native_actors.draw(overlay)
		return
	if is_instance_valid(_native_construction) and _native_construction._active:
		_native_construction.draw(overlay)
		return
	if is_instance_valid(_mechanism_world_wires) and _mechanism_world_wires.is_editing():
		if is_instance_valid(_mechanism_wire_tool) and _mechanism_wire_tool.editing():
			return
		if is_instance_valid(_mechanism_link_tool) and _mechanism_link_tool.visible:
			_mechanism_link_tool.draw_overlay(overlay)
			return
		var camera: Camera3D = _mechanism_world_wires._camera
		if not is_instance_valid(camera):
			camera = EditorInterface.get_editor_viewport_3d(0).get_camera_3d()
		_mechanism_world_wires.draw_focused_object(overlay, camera)
		if is_instance_valid(_mechanism_inspector): _mechanism_inspector.draw_wall_selection(overlay, camera)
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
	_cache_mechanism_forms()
	var messages := PackedStringArray()
	var world: String = _world_editor.unsaved_status(for_scene) if is_instance_valid(_world_editor) else ""
	if not world.is_empty(): messages.append(world)
	var count := 0
	for entry in _mechanism_scene_states.values():
		var scene: Node = entry.scene.get_ref()
		if is_instance_valid(scene) and (for_scene.is_empty() or scene.scene_file_path == for_scene): count += entry.state.get("drafts", []).size()
	if count > 0: messages.append("Механизмы: %d неприменённых форм.\n«Сохранить» оставит ввод в черновиках редактора.\nДля изменения сцены вернись к «Применить параметры»." % count)
	var bounds: String = _object_inspector.bounds_unsaved_status(for_scene) if is_instance_valid(_object_inspector) else ""
	if not bounds.is_empty(): messages.append(bounds)
	return "\n".join(messages)

func _cache_mechanism_forms() -> void:
	for key in _mechanism_scene_states.keys():
		if not is_instance_valid(_mechanism_scene_states[key].scene.get_ref()): _mechanism_scene_states.erase(key)
	if not is_instance_valid(_mechanism_workspace): return
	var scene: Node = _mechanism_workspace._scene.get_ref()
	if is_instance_valid(scene):
		_mechanism_scene_states[scene.get_instance_id()] = {"scene": weakref(scene), "state": _mechanism_workspace.export_form_state()}

func _get_state() -> Dictionary:
	_cache_mechanism_forms()
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null: return {}
	return {
		"mechanism_forms": _mechanism_scene_states.get(scene.get_instance_id(), {}).get("state", {}).duplicate(true),
		"standalone_bounds_forms": _object_inspector.export_bounds_forms(scene) if is_instance_valid(_object_inspector) else [],
	}

func _set_state(state: Dictionary) -> void:
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null: return
	var forms: Dictionary = state.get("mechanism_forms", {})
	_mechanism_scene_states[scene.get_instance_id()] = {"scene": weakref(scene), "state": forms.duplicate(true)}
	if is_instance_valid(_mechanism_workspace) and _mechanism_workspace._scene.get_ref() == scene:
		_mechanism_workspace.import_form_state(forms)
	var bounds: Variant = state.get("standalone_bounds_forms", [])
	if is_instance_valid(_object_inspector): _object_inspector.import_bounds_forms(scene, bounds if bounds is Array else [])

func _apply_changes() -> void:
	if is_instance_valid(_native_construction): _native_construction.flush_terrain_connections()
	_cache_mechanism_forms()
	if is_instance_valid(_mechanism_workspace) and not _mechanism_workspace._drafts.is_empty():
		_mechanism_workspace._form_error("Сцена сохраняет применённое. Неприменённый ввод останется в черновиках редактора.")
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


func _transfer_graph_quest_conversation(source_path: NodePath, target_path: NodePath, quest_id: String) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or _interact_actions == null:
		return
	if not _interact_actions.transfer_quest_conversation(root, root.get_node_or_null(source_path), root.get_node_or_null(target_path), quest_id):
		_graph_workspace._status.text = "Выберите свободного квестового NPC и действующий источник задания."
		return
	EditorInterface.mark_scene_as_unsaved()
	_graph_workspace.call_deferred("refresh_quest_scene_projection", "Задание перенесено · Ctrl+S сохраняет сцену")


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


func _begin_graph_quest_point(objective_id: String, document: Dictionary) -> void:
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null or _interact_actions == null: return
	var errors := preload("res://addons/ember_import/ember_quest_store.gd").validation_errors(document)
	if not errors.is_empty():
		_graph_workspace._status.text = errors[0]
		return
	for entry in EmberQuestUsageIndex.entries(document):
		if str(entry.get("targetId", "")) == objective_id:
			_graph_workspace._status.text = "У этой цели уже есть событие. Для места добавьте отдельную цель."
			return
	var terrain := _authored_location_terrain(scene)
	if terrain == null:
		_create_graph_quest_reach_zone(NodePath(), objective_id, document)
		return
	_close_detail_brush()
	_stop_scene_object_brush()
	if is_instance_valid(_native_construction): _native_construction.close()
	if is_instance_valid(_native_actors): _native_actors.close()
	EditorInterface.get_selection().clear()
	EditorInterface.set_main_screen_editor("3D")
	_quest_point_tool.open(scene, terrain, objective_id, document)


func _quest_point_screen_changed(screen: String) -> void:
	if screen != "3D" and is_instance_valid(_quest_point_tool) and _quest_point_tool.active():
		_quest_point_tool.close()
	if screen != "3D" and is_instance_valid(_native_actors): _native_actors.close()


func _cancel_graph_quest_point(objective_id: String) -> void:
	_return_to_quest_graph()
	_graph_workspace.select_quest_tool_objective.call_deferred(objective_id)


func _return_to_quest_graph() -> void:
	EditorInterface.set_main_screen_editor("Ember Graph")


func _place_graph_quest_point(scene: Node, point: Vector3, objective_id: String, document: Dictionary) -> void:
	if scene != EditorInterface.get_edited_scene_root(): return
	var zone := _interact_actions.create_quest_reach_zone(scene, point + Vector3.UP * 4.0, objective_id, document)
	_return_to_quest_graph()
	if zone == null:
		_graph_workspace._status.text = "Место не создано. Проверьте выбранную цель."
		return
	EditorInterface.mark_scene_as_unsaved()
	_graph_workspace.accept_quest_point.call_deferred(objective_id)


func _create_graph_quest_reach_zone(anchor_path: NodePath, objective_id: String, quest_document: Dictionary) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or _interact_actions == null:
		return
	if _authored_location_terrain(root) != null:
		_begin_graph_quest_point(objective_id, quest_document)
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
	if _mechanism_select_tool.is_valid(): _mechanism_select_tool.call("Схема")

func _register_mechanism_dock() -> void:
	# Register before native scene layout restore; replace only scene-bound controls.
	if is_instance_valid(_mechanism_dock): return
	_mechanism_dock = EditorDock.new(); _mechanism_dock.title = "Механизмы"
	_mechanism_dock.default_slot = EditorDock.DOCK_SLOT_RIGHT_UL
	_mechanism_dock.set_global(false)
	_mechanism_dock.set_transient(true)
	add_dock(_mechanism_dock); _mechanism_dock_added = true
	_mechanism_dock.close()

func _forward_mechanism_detail_input(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_mechanism_detail_kind = ""
		_mechanism_detail_hint.text = "Выбери деталь для размещения."
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT or event.alt_pressed:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	var scene := EditorInterface.get_edited_scene_root() as Node3D
	var map := scene.get_node_or_null("Map") as EmberMapLoader if scene != null else null
	var terrain := map.authored_terrain3d if map != null else null
	if not is_instance_valid(terrain):
		_mechanism_detail_hint.text = "Открой карту Terrain3D."
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	var at := ObjectBrush.terrain_intersection(terrain, camera.project_ray_origin(event.position),
		camera.project_ray_normal(event.position), camera.far)
	_place_mechanism_detail(scene, at)
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _place_mechanism_detail(scene: Node3D, at: Vector3) -> Node3D:
	if _mechanism_detail_kind.is_empty():
		return null
	var detail: Node3D = _interact_actions.place_mechanism_detail(scene, at, _mechanism_detail_kind, _mechanism_item_id, _mechanism_item_height)
	if detail == null:
		_mechanism_detail_hint.text = "Щёлкни по видимой земле Terrain3D."
		return null
	_mechanism_detail_kind = ""
	_mechanism_detail_hint.text = "Выбери следующую деталь или настрой выделенную справа."
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(detail)
	return detail


func _clear_mechanism_inspector() -> void:
	_cache_mechanism_forms()
	_mechanism_select_tool = Callable()
	if is_instance_valid(_mechanism_wire_tool): _mechanism_wire_tool.enabled = false
	_mechanism_wire_tool = null
	_mechanism_link_tool = null
	_mechanism_detail_kind = ""
	_mechanism_detail_hint = null
	if is_instance_valid(_mechanism_parts):
		if _mechanism_parts.visible: hide_bottom_panel()
		remove_control_from_bottom_panel(_mechanism_parts)
		_mechanism_parts.queue_free()
		_mechanism_parts = null
		_mechanism_parts_tab = null
	if is_instance_valid(_mechanism_tools):
		remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _mechanism_tools)
		_mechanism_tools.queue_free()
		_mechanism_tools = null
	_rope_route.clear()
	_rope_preview = null
	if is_instance_valid(_mechanism_inspector): _mechanism_inspector.release_view()
	if is_instance_valid(_mechanism_dock): _mechanism_dock.close()
	if is_instance_valid(_mechanism_inspector):
		_mechanism_inspector.get_parent().remove_child(_mechanism_inspector)
		_mechanism_inspector.queue_free()
	if is_instance_valid(_mechanism_workspace): _mechanism_workspace.queue_free()
	_mechanism_inspector = null; _mechanism_workspace = null

func _refresh_mechanism_selection() -> void:
	if is_instance_valid(_mechanism_inspector) and is_instance_valid(_mechanism_world_wires) and _mechanism_world_wires.is_editing():
		if is_instance_valid(_mechanism_wire_tool) and _mechanism_wire_tool.editing():
			return
		if is_instance_valid(_mechanism_link_tool) and _mechanism_link_tool.visible:
			_mechanism_link_tool.choose_tree_selection()
			return
		_mechanism_inspector.select_native_object()
		_mechanism_dock.call_deferred("make_visible")

func _set_mechanism_editing(enabled: bool) -> void:
	if enabled: _close_detail_brush()
	if enabled and is_instance_valid(_native_actors): _native_actors.close()
	if not enabled:
		_mechanism_detail_kind = ""
		if is_instance_valid(_mechanism_wire_tool): _mechanism_wire_tool.enabled = false
		_cache_mechanism_forms()
		_rope_route.clear()
		if is_instance_valid(_rope_preview): _rope_preview.mesh = null
		if is_instance_valid(_mechanism_tools): _mechanism_tools.hide()
		if is_instance_valid(_mechanism_parts_tab):
			if _mechanism_parts.visible: hide_bottom_panel()
			_mechanism_parts_tab.hide()
		if is_instance_valid(_mechanism_dock): _mechanism_dock.close()
		if is_instance_valid(_mechanism_workspace):
			_mechanism_workspace.collapse_graph_window()
			_mechanism_workspace.hide()
		return
	var scene := EditorInterface.get_edited_scene_root() as Node3D
	if scene == null:
		_mechanism_world_wires._toggle.set_pressed_no_signal(false); _mechanism_world_wires.active = false
		return
	if is_instance_valid(_mechanism_inspector):
		_mechanism_tools.show()
		_mechanism_parts_tab.show()
		if _mechanism_select_tool.is_valid(): _mechanism_select_tool.call("Связать")
		return
	_register_mechanism_dock()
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
		func(): return EditorInterface.save_scene()
	)
	_mechanism_inspector = preload("res://addons/ember_import/ember_mechanism_inspector.gd").new()
	_mechanism_dock.add_child(_mechanism_inspector)
	_mechanism_inspector.setup(scene, _interact_actions, _mechanism_workspace, _mechanism_world_wires, func():
		var selected := EditorInterface.get_selection().get_selected_nodes()
		return selected[0] if selected.size() == 1 and selected[0] is Node3D else null
	)
	_mechanism_inspector.use_docked_graph(func(object: Node3D):
		var selection := EditorInterface.get_selection()
		selection.clear()
		selection.add_node(object)
	, func(circuit: Node3D, kind: String, id: String):
		var selected := _selected_rope_endpoint(scene)
		var map := scene.get_node_or_null("Map") as EmberMapLoader
		var unit := map.imported_tile_size if map != null and map.imported_tile_size > 0.0 else 1.0
		var at := selected.global_position if selected != null else map.spawn_world() if map != null else scene.global_position
		if map != null:
			var floor_sample := map.surface_floor_sample(at)
			if bool(floor_sample.get("solid", false)): at.y = floor_sample.position.y
		return _interact_actions.place_mechanism_object(scene, at, unit, circuit, kind, id)
	)
	_mechanism_workspace.import_form_state(_mechanism_scene_states.get(scene.get_instance_id(), {}).get("state", {}))
	_build_mechanism_tools(scene)


func _build_mechanism_tools(scene: Node3D) -> void:
	_mechanism_tools = VBoxContainer.new()
	add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _mechanism_tools)
	_mechanism_parts = VBoxContainer.new()
	_mechanism_parts_tab = add_control_to_bottom_panel(_mechanism_parts, "Механизм")
	_mechanism_link_tool = preload("res://addons/ember_import/ember_mechanism_link_tool.gd").new()
	_mechanism_link_tool.name = "MechanismLink"
	_mechanism_parts.add_child(_mechanism_link_tool)
	_mechanism_link_tool.setup(scene, _interact_actions, update_overlays)
	_mechanism_wire_tool = preload("res://addons/ember_import/ember_mechanism_wire_tool.gd").new()
	_mechanism_wire_tool.name = "MechanismWireRoutes"
	_mechanism_parts.add_child(_mechanism_wire_tool)
	_mechanism_wire_tool.setup(scene, _interact_actions, func():
		var circuit: Node3D = _mechanism_workspace.root_circuit()
		return circuit if is_instance_valid(circuit) else _mechanism_world_wires.circuit(),
		func(): return _mechanism_link_tool.draft_wires(),
		func(circuit: Node3D):
			if _mechanism_workspace.root_circuit() == circuit and _mechanism_workspace._preview_toggle.button_pressed:
				return _mechanism_workspace._preview.frame.get("values", {})
			return {})
	_mechanism_link_tool.applied.connect(func(circuit: Node3D, id: String):
		_mechanism_world_wires.refresh_circuits()
		_mechanism_inspector.focus_component(circuit, id))
	var shelf := HFlowContainer.new()
	shelf.name = "MechanismShelf"
	_mechanism_parts.add_child(shelf)
	_mechanism_workspace.mount_graph(_mechanism_parts)
	var instruction := Label.new()
	instruction.text = "Выбери инструмент"
	shelf.add_child(instruction)
	_mechanism_detail_hint = instruction
	var detail_buttons: Array[Button] = []
	for entry in [
		["chest", "Сундук", "PlaceMechanismChest"],
		["interest", "Точка интереса", "PlaceMechanismInterest"],
		["fruit_tree", "Яблоня", "PlaceMechanismAppleTree"],
		["camera_zone", "Зона камеры", "PlaceCameraZone"],
		["elemental_tray", "Лоток для воды", "PlaceElementalTray"],
		["property_station", "Станция шара", "PlacePropertyStation"],
	]:
		var button := Button.new()
		button.text = entry[1]
		button.name = entry[2]
		var kind := str(entry[0])
		button.pressed.connect(func():
			_mechanism_detail_kind = kind
			instruction.text = "%s · щёлкни по земле или нажми Esc" % button.text
		)
		shelf.add_child(button)
		detail_buttons.append(button)
	var place_target := Button.new()
	place_target.name = "PlaceMechanismShotTarget"
	place_target.text = "Мишень"
	place_target.tooltip_text = "Поставить у выделенного объекта или у входа на карту"
	shelf.add_child(place_target)
	var item_picker := OptionButton.new()
	item_picker.name = "MechanismPlaceWorldItem"
	item_picker.custom_minimum_size.x = 205
	item_picker.fit_to_longest_item = false
	item_picker.clip_text = true
	shelf.add_child(item_picker)
	var item_height := SpinBox.new()
	item_height.name = "MechanismItemHeight"
	item_height.min_value = 0.0
	item_height.max_value = 64.0
	item_height.step = 0.1
	item_height.custom_minimum_size.x = 156
	item_height.prefix = "Высота"
	item_height.suffix = "м"
	item_height.tooltip_text = "Высота над землёй. При появлении предмет падает."
	shelf.add_child(item_height)
	var place_item := Button.new()
	place_item.name = "PlaceMechanismWorldItem"
	place_item.text = "Поставить предмет"
	place_item.disabled = true
	shelf.add_child(place_item)
	item_picker.item_selected.connect(func(index: int): place_item.disabled = index <= 0)
	place_item.pressed.connect(func():
		if item_picker.selected <= 0:
			return
		_mechanism_item_id = str(item_picker.get_selected_metadata())
		_mechanism_item_height = item_height.value
		_mechanism_detail_kind = "item"
		instruction.text = "Щёлкни по земле под предметом или нажми Esc."
	)
	var socket_marker := Button.new()
	socket_marker.name = "AddMechanismSocketMarker"
	socket_marker.text = "Точка гнезда"
	socket_marker.tooltip_text = "Добавить маркер внутрь выделенного объекта. Синяя ось направлена наружу."
	shelf.add_child(socket_marker)
	var capture := Button.new()
	capture.text = "Привязать к ящику"
	shelf.add_child(capture)
	var guide := Button.new()
	guide.text = "Через крюк"
	shelf.add_child(guide)
	var connect_rope := Button.new()
	connect_rope.text = "Привязать к столбу"
	shelf.add_child(connect_rope)
	var length := SpinBox.new()
	length.min_value = 0.1
	length.max_value = 100.0
	length.step = 0.05
	length.value = 5.0
	length.suffix = "м"
	length.tooltip_text = "Полная длина каната"
	shelf.add_child(length)
	var remove_guide := Button.new()
	remove_guide.text = "Убрать последний крюк"
	shelf.add_child(remove_guide)
	var preview := MeshInstance3D.new()
	_rope_preview = preview
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#f6bd63")
	preview.material_override = material
	_mechanism_parts.tree_exiting.connect(preview.queue_free)
	scene.add_child(preview)
	var palette: GridContainer = _mechanism_inspector._palette
	palette.reparent(shelf)
	palette.columns = 4
	var tool_group := ButtonGroup.new()
	var tool_buttons := {}
	var select_tool := func(tool: String) -> void:
		var graph := tool == "Схема"
		var linking := tool == "Связать"
		if not graph: _mechanism_workspace.collapse_graph_window()
		tool_buttons[tool].button_pressed = true
		shelf.visible = not graph and not linking
		_mechanism_link_tool.visible = linking
		_mechanism_wire_tool.visible = linking or graph
		_mechanism_wire_tool.enabled = linking or graph
		if linking:
			_mechanism_link_tool.reset()
			_mechanism_dock.close()
		else:
			_mechanism_dock.make_visible()
		_mechanism_workspace._editor_body.visible = graph
		var rope := tool == "Верёвка"
		_mechanism_detail_kind = ""
		place_target.visible = tool == "Разместить"
		for button in detail_buttons:
			button.visible = place_target.visible
		item_picker.visible = place_target.visible
		item_height.visible = place_target.visible
		place_item.visible = place_target.visible
		if item_picker.visible:
			_fill_mechanism_world_items(item_picker)
			place_item.disabled = item_picker.selected <= 0
		socket_marker.visible = tool == "Роли"
		_rope_route.clear()
		preview.mesh = null
		capture.visible = rope
		guide.visible = rope
		length.visible = rope
		remove_guide.visible = rope
		remove_guide.disabled = true
		connect_rope.visible = rope
		connect_rope.disabled = true
		guide.disabled = true
		palette.set_meta("mechanism_tool_hidden", tool != "Роли")
		_mechanism_inspector.placing_parts = tool == "Разместить"
		if not graph and not linking: _mechanism_inspector.select_native_object()
		_mechanism_world_wires.set_ports_visible(false)
		instruction.text = {
			"Связать": "",
			"Разместить": "Выбери деталь для размещения.",
			"Роли": "Выбери объект или маркер гнезда",
			"Схема": "",
			"Верёвка": "Выбери ящик",
		}[tool]
		make_bottom_panel_item_visible(_mechanism_parts)
		if graph: _mechanism_workspace.reveal_graph()
	_mechanism_select_tool = select_tool
	_mechanism_inspector.graph_requested.connect(select_tool.bind("Схема"))
	for tool in ["Связать", "Разместить", "Роли", "Схема", "Верёвка"]:
		var button := Button.new()
		button.text = tool
		button.toggle_mode = true
		button.button_group = tool_group
		button.pressed.connect(select_tool.bind(tool))
		tool_buttons[tool] = button
		_mechanism_tools.add_child(button)
	socket_marker.pressed.connect(func():
		var host := _selected_rope_endpoint(scene)
		var map := scene.get_node_or_null("Map") as EmberMapLoader
		var unit := map.imported_tile_size if map != null and map.imported_tile_size > 0.0 else 1.0
		var marker: Marker3D = _interact_actions.add_socket_marker(scene, host, unit)
		if marker == null:
			instruction.text = "Выбери объект с отверстием"
			return
		EditorInterface.get_selection().clear()
		EditorInterface.get_selection().add_node(marker)
		instruction.text = "Подвинь маркер в отверстие и выбери предмет справа"
	)
	place_target.pressed.connect(func():
		var selected := _selected_rope_endpoint(scene)
		var map := scene.get_node_or_null("Map") as EmberMapLoader
		var at := selected.global_position if selected != null else map.spawn_world() if map != null else scene.global_position
		var unit := map.imported_tile_size if map != null and map.imported_tile_size > 0.0 else 1.0
		if map != null:
			var floor_sample := map.surface_floor_sample(at)
			if bool(floor_sample.get("solid", false)): at.y = floor_sample.position.y
		var circuit: Node3D = null if _mechanism_inspector._new_circuit.button_pressed else _mechanism_world_wires.circuit()
		var result: Dictionary = _interact_actions.place_shot_target(scene, at, unit, circuit)
		if result.is_empty():
			instruction.text = "Проверь выбранную схему или выбери «В новом механизме»"
			return
		EditorInterface.get_selection().clear()
		EditorInterface.get_selection().add_node(result.target)
		select_tool.call("Схема")
		_mechanism_inspector._new_circuit.button_pressed = false
		_mechanism_inspector.focus_component(result.circuit, result.id)
	)
	capture.pressed.connect(func():
		var load := _selected_rope_endpoint(scene) as RigidBody3D
		if load == null or not load.has_method("attach_suspension") or not load.carryable:
			instruction.text = "Выбери переносимый ящик"
			return
		_rope_route.assign([load])
		preview.mesh = null
		instruction.text = "Выбери крюк или столб"
		connect_rope.disabled = false
		guide.disabled = false
		remove_guide.disabled = true
	)
	guide.pressed.connect(func():
		var point := _selected_rope_endpoint(scene)
		if not is_instance_valid(point) or point in _rope_route or _rope_route.is_empty(): return
		_rope_route.append(point)
		remove_guide.disabled = false
		_update_rope_preview(preview)
		instruction.text = "Крюков: %d. Выбери следующий или столб" % (_rope_route.size() - 1)
	)
	remove_guide.pressed.connect(func():
		if _rope_route.size() <= 1: return
		_rope_route.pop_back()
		remove_guide.disabled = _rope_route.size() <= 1
		_update_rope_preview(preview)
		instruction.text = "Крюков: %d. Выбери следующий или столб" % (_rope_route.size() - 1)
	)
	connect_rope.pressed.connect(func():
		var finish := _selected_rope_endpoint(scene)
		if not is_instance_valid(finish) or finish in _rope_route or _rope_route.is_empty():
			instruction.text = "Выбери столб или маркер крепления"
			return
		_rope_route.append(finish)
		var result := _create_mechanism_rope(scene, _rope_route, length.value)
		_rope_route.pop_back()
		if not result.is_empty():
			instruction.text = result
			return
		select_tool.call("Верёвка")
		instruction.text = "Верёвка проложена"
	)
	select_tool.call("Связать")


func _fill_mechanism_world_items(picker: OptionButton) -> void:
	var previous := str(picker.get_selected_metadata()) if picker.selected > 0 else ""
	picker.clear()
	picker.add_item("Выбери предмет")
	var items := EmberItemCatalog.definitions()
	var ids := items.keys()
	ids.sort_custom(func(a, b):
		return str(items[a].get("nameRu", a)).naturalnocasecmp_to(str(items[b].get("nameRu", b))) < 0)
	var selected := 0
	for id in ids:
		var item: Dictionary = items[id]
		var path := str(item.get("worldScene", ""))
		if path.is_empty() or not ResourceLoader.exists(path, "PackedScene"):
			continue
		var index := picker.item_count
		picker.add_item(str(item.get("nameRu", id)))
		picker.set_item_metadata(index, id)
		if id == previous:
			selected = index
	picker.select(selected)


func _selected_rope_endpoint(scene: Node3D) -> Node3D:
	var selection := EditorInterface.get_selection().get_selected_nodes()
	if selection.size() != 1 or not selection[0] is Node3D:
		return null
	return selection[0] if scene.is_ancestor_of(selection[0]) else null


func _update_rope_preview(preview: MeshInstance3D) -> void:
	if _rope_route.size() < 2:
		preview.mesh = null
		return
	var line := ImmediateMesh.new()
	line.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for point in _rope_route:
		if is_instance_valid(point): line.surface_add_vertex(preview.to_local(point.global_position))
	line.surface_end()
	preview.mesh = line


func _create_mechanism_rope(scene: Node3D, route: Array[Node3D], length_metres: float) -> String:
	if route.size() < 2: return "Нужны два крепления"
	for point in route:
		if not is_instance_valid(point) or not scene.is_ancestor_of(point):
			return "Выбери крепления в текущей сцене"
	var finish := route[0] as RigidBody3D
	var start := route[-1]
	if finish == null or not finish.has_method("attach_suspension"):
		return "Первое крепление должно быть на переносимом грузе"
	var map := scene.get_node_or_null("Map") as EmberMapLoader
	var units := maxf(0.1, map.imported_tile_size) if map != null else 1.0
	var length := length_metres * units
	var span_length := 0.0
	for i in range(1, route.size()):
		span_length += route[i - 1].global_position.distance_to(route[i].global_position)
	if span_length > length + 0.002:
		return "Для этого пути нужно не менее %.2f м" % (ceilf(span_length / units * 100.0) / 100.0)
	for node in scene.find_children("*", "Area3D", true, false):
		if node.has_method("untie_for_pickup") and node.get_node_or_null(node.end_path) == finish:
			return "У ящика уже есть верёвка. Измени её крепления в инспекторе"
	var parent := scene.get_node_or_null("Map/Props") as Node3D
	if parent == null: parent = scene
	var rope := Area3D.new()
	rope.set_script(preload("res://scripts/ember_mechanism_rope.gd"))
	rope.name = "MechanismRope"
	var name_index := 2
	while parent.has_node(NodePath(str(rope.name))):
		rope.name = "MechanismRope%d" % name_index
		name_index += 1
	rope.start_path = NodePath("../" + str(parent.get_path_to(start)))
	rope.end_path = NodePath("../" + str(parent.get_path_to(finish)))
	for i in range(route.size() - 2, 0, -1):
		rope.guide_paths.append(NodePath("../" + str(parent.get_path_to(route[i]))))
	rope.cut_flag = "mechanism_rope_cut_" + Crypto.new().generate_random_bytes(8).hex_encode()
	rope.rope_length = length
	rope.radius = units * 0.035
	var undo := get_undo_redo()
	undo.create_action("Привязать верёвку", UndoRedo.MERGE_DISABLE, scene)
	undo.add_do_method(parent, "add_child", rope)
	undo.add_do_method(rope, "set_owner", scene)
	undo.add_undo_method(parent, "remove_child", rope)
	undo.add_do_reference(rope)
	undo.commit_action()
	return ""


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
	if is_instance_valid(_quest_point_tool) and _quest_point_tool.active(): _quest_point_tool.close()
	if is_instance_valid(_native_construction): _native_construction.close()
	if is_instance_valid(_native_actors): _native_actors.close()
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
				if current is EmberVoxelProp or current.has_meta(SceneAssets.DRAFT_META):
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
	if SceneAssets.is_scene_id(model_id):
		EditorInterface.edit_resource(load(SceneAssets.path_for(model_id)))
		return
	var resource := EmberVoxelCatalog.native_resource(model_id)
	if resource == null:
		_object_library.show_status("Godot Resource для %s ещё не создан." % model_id, true)
		return
	EditorInterface.edit_resource(resource)
	_object_library.show_status("Открыт Resource модели %s." % model_id)


func _edit_voxel_library_template(model_id: String) -> void:
	if SceneAssets.is_scene_id(model_id):
		EditorInterface.open_scene_from_path(SceneAssets.path_for(model_id))
		return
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


func _new_compact_map(on_created := Callable()) -> void:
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
			if on_created.is_valid(): on_created.call(path)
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
	var map := scene as EmberMapLoader
	if map == null and scene != null: map = scene.find_child("Map", true, false) as EmberMapLoader
	if map == null: return
	if is_instance_valid(_quest_point_tool): _quest_point_tool.close()
	if is_instance_valid(_native_construction): _native_construction.close()
	if is_instance_valid(_native_actors): _native_actors.close()
	if is_instance_valid(_mechanism_world_wires) and _mechanism_world_wires.is_editing():
		_mechanism_world_wires._toggle.button_pressed = false
	if is_instance_valid(map.authored_terrain3d):
		EditorInterface.get_selection().remove_node(map.authored_terrain3d)
		EditorInterface.set_main_screen_editor("3D")
	_stop_scene_object_brush()
	if _world_surface_selector != null: _world_surface_selector.get("_select_button").button_pressed = false
	if _battlefield_painter != null: _battlefield_painter.get("_enabled").button_pressed = false
	if is_instance_valid(_walk_surface_panel) and _walk_surface_panel.get("_brush") != null: _walk_surface_panel.get("_brush").select(0)
	if not _world_editor._panel_host.open("details"): return
	if _detail_brush.activate_details(scene, map, get_undo_redo()):
		if kind_index >= 0:
			_detail_brush.choose_kind(kind_index)
		if is_instance_valid(map.authored_terrain3d):
			var workspace: Control = _world_editor._detail_brush_workspace
			workspace.reparent(_detail_bottom)
			_set_world_editor_dock_active(false)
			_detail_bottom_tab.show()
			make_bottom_panel_item_visible(_detail_bottom)
		elif _world_editor_dock_added:
			_world_editor_dock.make_visible()
	else:
		_close_detail_brush()


func _close_detail_brush() -> void:
	if is_instance_valid(_world_editor): _world_editor._panel_host.close("details")


func _restore_detail_workspace() -> void:
	if not is_instance_valid(_detail_bottom) or _detail_bottom.get_child_count() == 0: return
	if _detail_bottom_tab.button_pressed: hide_bottom_panel()
	_detail_bottom_tab.hide()
	_world_editor._detail_brush_workspace.reparent(_detail_workspace_parent)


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
	if _object_brush.is_hedge_module() and is_instance_valid(map.authored_terrain3d):
		var selection := EditorInterface.get_selection()
		if map.authored_terrain3d in selection.get_selected_nodes():
			selection.remove_node(map.authored_terrain3d)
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
	if SceneAssets.is_scene_id(model_id):
		_place_scene_asset(model_id, anchor)
		return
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
	if is_instance_valid(_quest_point_tool): _quest_point_tool.context_changed(root)
	if is_instance_valid(_native_construction): _native_construction.context_changed(root)
	if is_instance_valid(_native_actors): _native_actors.context_changed(root)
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
	_refresh_location_toolbar(root)


func _refresh_voxel_gizmos() -> void:
	_refresh_location_toolbar(EditorInterface.get_edited_scene_root())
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


func _open_scene_import() -> void:
	if _scene_import_busy: return
	if not is_instance_valid(_scene_import_dialog):
		_scene_import_dialog = EditorFileDialog.new()
		_scene_import_dialog.title = "Импорт 3D в библиотеку"
		_scene_import_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
		_scene_import_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_scene_import_dialog.filters = PackedStringArray(["*.glb ; glTF Binary", "*.blend ; Blender (внутри проекта)", "*.gltf, *.tscn ; Сцена (внутри проекта)"])
		_scene_import_dialog.file_selected.connect(_scene_source_chosen)
		add_child(_scene_import_dialog)
	_scene_import_dialog.popup_centered_ratio(0.7)

func _scene_source_chosen(path: String) -> void:
	_scene_import_source = ProjectSettings.localize_path(path)
	if not _scene_import_source.begins_with("res://") and path.get_extension().to_lower() != "glb":
		_object_library.show_status("Внешний файл: экспортируй GLB из Blender. Для .blend/glTF с зависимостями выбери файл внутри проекта.", true)
		return
	if not is_instance_valid(_scene_import_name):
		_scene_import_name = ConfirmationDialog.new()
		_scene_import_name.title = "Имя объекта в библиотеке"
		_scene_import_name.ok_button_text = "Добавить"
		_scene_import_key = LineEdit.new()
		_scene_import_key.placeholder_text = "stable_asset_id"
		_scene_import_key.custom_minimum_size = Vector2(420, 40)
		var fields := VBoxContainer.new()
		fields.add_child(_scene_import_key)
		var label := Label.new()
		label.text = "Назначение в застройке"
		fields.add_child(label)
		_scene_import_facade = OptionButton.new()
		_scene_import_facade.add_item("Обычный объект")
		_scene_import_facade.set_item_metadata(0, "")
		for slot: String in SceneAssets.FACADE_LABELS:
			if slot in ["lot_fence", "wall", "roof_ridge", "roof_eave"]: continue
			_scene_import_facade.add_item(SceneAssets.FACADE_LABELS[slot])
			_scene_import_facade.set_item_metadata(_scene_import_facade.item_count - 1, slot)
		_scene_import_facade.tooltip_text = "Окна, двери и настенные детали появятся в «Застройка → Дом». Модель в метрах, верх +Y, лицевая сторона +Z."
		fields.add_child(_scene_import_facade)
		_scene_import_name.add_child(fields)
		_scene_import_name.confirmed.connect(_import_scene_asset)
		add_child(_scene_import_name)
	_scene_import_key.text = path.get_file().get_basename().validate_node_name().replace(" ", "_").replace("-", "_")
	_scene_import_facade.select(0)
	_scene_import_name.popup_centered()

func _import_scene_asset() -> void:
	if _scene_import_busy: return
	var key := _scene_import_key.text.strip_edges()
	if not key.is_valid_identifier():
		_object_library.show_status("Имя: латинские буквы, цифры и подчёркивание.", true)
		return
	var facade_slot := str(_scene_import_facade.get_selected_metadata())
	var source := _scene_import_source
	var external := ""
	if not source.begins_with("res://"):
		external = source
		source = SceneAssets.imported_source_path(key)
		if FileAccess.file_exists(SceneAssets.path_for(SceneAssets.PREFIX + key)):
			_object_library.show_status("Имя занято. Выбери существующий объект → Ещё → Обновить источник.", true)
			return
		var copied := SceneAssets.copy_glb(external, source)
		if not copied.ok:
			_object_library.show_status(str(copied.error), true)
			return
	_scene_import_busy = true
	_object_library.show_status("Штатный импорт Godot…")
	var imported := await _reimport_scene_source(source, false)
	if not imported:
		_scene_import_busy = false
		if not external.is_empty(): DirAccess.remove_absolute(ProjectSettings.globalize_path(source))
		_object_library.show_status("Штатный импорт не завершился успешно. Проверь журнал импорта Godot; шаблон не создан.", true)
		return
	var result := SceneAssets.register_scene(source, key, external, SceneAssets.DIRECTORY, {}, facade_slot)
	_scene_import_busy = false
	if not result.ok:
		_object_library.show_status(str(result.error), true)
		return
	EditorInterface.get_resource_filesystem().scan()
	_object_library.refresh(str(result.id))
	var status := "Добавлен «%s»." % key
	if not facade_slot.is_empty():
		var label: String = {"window": "Окна", "door": "Двери"}.get(facade_slot, SceneAssets.FACADE_LABELS[facade_slot])
		status += " Карточка доступна в «Застройка → %s»." % label
	_object_library.show_status(status)

func _reimport_scene_source(path: String, force := true) -> bool:
	var filesystem := EditorInterface.get_resource_filesystem()
	while filesystem.is_scanning() or filesystem.is_importing(): await get_tree().process_frame
	if force and path.get_extension() != "tscn" and not filesystem.get_file_type(path).is_empty():
		filesystem.reimport_files(PackedStringArray([path]))
	else:
		filesystem.scan()
		await get_tree().process_frame
		while filesystem.is_scanning() or filesystem.is_importing(): await get_tree().process_frame
	await get_tree().process_frame
	while filesystem.is_scanning() or filesystem.is_importing(): await get_tree().process_frame
	if path.get_extension() == "tscn": return ResourceLoader.exists(path, "PackedScene")
	if _scene_source_imported(filesystem, path): return true
	if not FileAccess.file_exists(path): return false
	# A burst of newly created sources can arrive after the previous scan snapshot.
	filesystem.update_file(path)
	await get_tree().process_frame
	while filesystem.is_scanning() or filesystem.is_importing(): await get_tree().process_frame
	filesystem.reimport_files(PackedStringArray([path]))
	await get_tree().process_frame
	while filesystem.is_scanning() or filesystem.is_importing(): await get_tree().process_frame
	return _scene_source_imported(filesystem, path)


func _scene_source_imported(filesystem: EditorFileSystem, path: String) -> bool:
	var directory := filesystem.get_filesystem_path(path.get_base_dir())
	if directory == null: return false
	var index := directory.find_file_index(path.get_file())
	if index < 0 or not directory.get_file_import_is_valid(index):
		return false
	var options := ConfigFile.new()
	if options.load(path + ".import") != OK:
		return false
	var imported := str(options.get_value("remap", "path", ""))
	return not imported.is_empty() and FileAccess.file_exists(imported)

func _facade_asset_dialog() -> FacadeAssetAuthoring:
	if not is_instance_valid(_facade_authoring):
		_facade_authoring = FacadeAssetAuthoring.new()
		add_child(_facade_authoring)
	return _facade_authoring


func open_facade_authoring(slot: String, dimensions: Vector2, depth: float, selected := "", roof_edge := "ridge") -> void:
	_facade_asset_dialog().open_for(self, slot, dimensions, depth, selected, roof_edge)


func open_house_mesh_authoring(scene: Node, house: Node3D, commit: Callable) -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	var preferred: Node = selected[0] if selected.size() == 1 else null
	_facade_asset_dialog().open_for_house(scene, house, commit, preferred)


func publish_facade_asset(draft: Dictionary, exported: String, profile: Dictionary) -> Dictionary:
	if _scene_import_busy: return {"ok": false, "error": "Дождись завершения другого импорта."}
	var key: String = draft.key
	var id := SceneAssets.PREFIX + key
	var target := SceneAssets.imported_source_path(key)
	var wrapper := SceneAssets.path_for(id)
	var old := SceneAssets.metadata(wrapper)
	var replacing := FileAccess.file_exists(wrapper)
	if replacing and (old.get("source") != target or old.get("facade_slot") != draft.slot or old.get("authoring") != profile):
		return {"ok": false, "error": "Размеры или места крепления изменились. Сохрани отдельный вариант карточки."}
	var previous := FileAccess.get_file_as_bytes(target) if replacing else PackedByteArray()
	var copied := SceneAssets.copy_glb(exported, target, replacing)
	if not copied.ok: return copied
	_scene_import_busy = true
	var imported := await _reimport_scene_source(target, replacing)
	var result := {"ok": imported, "id": id, "path": wrapper, "error": "Godot отклонил импорт модели."}
	if imported and not replacing:
		result = SceneAssets.register_scene(target, key, "", SceneAssets.DIRECTORY, {}, draft.slot, profile)
	if result.ok and draft.slot in ["roof_ridge", "roof_eave"]:
		var saved_mesh := SceneAssets.save_roof_detail_mesh(target, draft.slot)
		if saved_mesh != OK:
			if not replacing: DirAccess.remove_absolute(ProjectSettings.globalize_path(wrapper))
			result = {"ok": false, "error": "Не удалось сохранить меш детали кровли: " + error_string(saved_mesh)}
		else:
			# Refresh the existing mesh resource used by already placed roof batches.
			ResourceLoader.load(SceneAssets.roof_detail_mesh_path(target, draft.slot), "Mesh", ResourceLoader.CACHE_MODE_REPLACE)
	if not result.ok:
		if replacing:
			if SceneAssets.restore_source(target, previous):
				await _reimport_scene_source(target)
			else:
				push_error("Не удалось восстановить модель после импорта: " + target)
		else:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
	_scene_import_busy = false
	if result.ok:
		EditorInterface.get_resource_filesystem().scan()
		if is_instance_valid(_object_library): _object_library.refresh(id)
		if is_instance_valid(_native_construction): _native_construction.refresh_facade_assets()
	return result


func _update_scene_source(id: String) -> void:
	if _scene_import_busy: return
	var path := SceneAssets.path_for(id)
	var info := SceneAssets.metadata(path)
	if not info.has("source"): return
	if info.has("authoring"):
		open_facade_authoring(info.facade_slot, info.authoring.size, 0.375, path)
		return
	var previous := FileAccess.get_file_as_bytes(str(info.source))
	if not str(info.get("external", "")).is_empty():
		var copied := SceneAssets.copy_glb(str(info.external), str(info.source), true)
		if not copied.ok:
			_object_library.show_status(str(copied.error), true)
			return
	_scene_import_busy = true
	var imported := await _reimport_scene_source(str(info.source))
	if not imported:
		if not str(info.get("external", "")).is_empty():
			var restored := SceneAssets.restore_source(str(info.source), previous)
			if restored: await _reimport_scene_source(str(info.source))
			else: push_error("Не удалось восстановить источник: " + str(info.source))
		_scene_import_busy = false
		_object_library.show_status("Godot отклонил импорт. Обновление не принято; шаблон не перезаписан.", true)
		return
	_scene_import_busy = false
	_object_library.refresh(id)
	_object_library.show_status("Источник обновлён. Шаблон, размещение и локальные правки не перезаписаны. Открытую сцену проверь после штатного обновления Godot.")

func _import_warehouse_asset(entry: Dictionary) -> void:
	_object_library.show_status("Подготовка выбранной модели…")
	var result := await publish_warehouse_asset(entry)
	if not result.ok:
		_object_library.show_status(str(result.error), true)
		return
	_object_library.refresh(str(entry.id))
	var usage := str(entry.get("usage", ""))
	var destination := "Ассеты → В проекте" if usage.is_empty() else (
		"Застройка → Внутри → Расстановка → %s" % (
			"На мебель" if usage == "room_surface" else SceneAssets.FACADE_LABELS[usage]))
	_object_library.show_status("«%s» добавлен. Найти в разделе «%s»." % [entry.title, destination])


func publish_warehouse_asset(entry: Dictionary) -> Dictionary:
	if _scene_import_busy:
		return {"ok": false, "error": "Дождись окончания импорта."}
	var key := str(entry.get("key", ""))
	if not key.is_valid_identifier():
		return {"ok": false, "error": "Неверный идентификатор модели."}
	var target := SceneAssets.imported_source_path(key)
	var id := SceneAssets.PREFIX + key
	var path := SceneAssets.path_for(id)
	if FileAccess.file_exists(path):
		var existing := SceneAssets.metadata(path)
		var usage := str(entry.get("usage", ""))
		if existing.get("warehouse", {}).get("key", "") == key and existing.get("facade_slot", "") == usage:
			return {"ok": true, "path": path, "id": id}
		return {"ok": false, "error": "Модель уже используется в проекте с другим назначением."}
	_scene_import_busy = true
	var prepared := Warehouse.stage_glb(Warehouse.root_path(), entry)
	if prepared.has("error"):
		_scene_import_busy = false
		return {"ok": false, "error": str(prepared.error)}
	var copied := SceneAssets.copy_glb(str(prepared.path), target)
	if prepared.temporary:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(prepared.path)))
	if not copied.ok:
		_scene_import_busy = false
		return copied
	var embedded_textures: bool = entry.get("meshopt", false)
	var result := {"ok": false, "error": "Godot не завершил импорт источника."}
	var import_options_error := OK
	if embedded_textures:
		# Keep these warehouse textures in the scene and skip a separate image import.
		var options := ConfigFile.new()
		options.set_value("remap", "importer", "scene")
		options.set_value("params", "gltf/embedded_image_handling", GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_BASISU)
		import_options_error = options.save(target + ".import")
	if import_options_error == OK and await _reimport_scene_source(target, false):
		var authoring: Dictionary = entry.get("authoring", {}).duplicate()
		authoring.title = str(entry.title)
		result = SceneAssets.register_scene(target, key, "", SceneAssets.DIRECTORY,
			Warehouse.provenance(entry), str(entry.get("usage", "")), authoring)
	if not result.ok:
		_scene_import_busy = false
		DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
		if embedded_textures:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(target + ".import"))
		EditorInterface.get_resource_filesystem().scan()
		return result
	var filesystem := EditorInterface.get_resource_filesystem()
	if embedded_textures:
		filesystem.update_file(str(result.path))
	else:
		filesystem.scan()
		for frame in 3:
			await get_tree().process_frame
		while filesystem.is_scanning() or filesystem.is_importing():
			await get_tree().process_frame
	_scene_import_busy = false
	return result


func _add_asset_draft(anchor: Node3D) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		return
	var props := root.get_node_or_null("Map/Props") as Node3D
	if props == null:
		return
	var entry := root.get_node_or_null("Map/Regions/Entry") as Node3D
	var position := props.global_position
	if is_instance_valid(anchor):
		position = anchor.global_position + Vector3(2.0, 0.0, 0.0)
	elif entry != null:
		position = entry.global_position
	var terrain := root.get_node_or_null("Map/Terrain3D") as Terrain3D
	if terrain != null and terrain.data != null:
		var floor_height := terrain.data.get_surface_height(position)
		if is_finite(floor_height):
			position.y = floor_height
	var draft := Node3D.new()
	draft.name = "Набросок"
	draft.position = props.to_local(position)
	draft.set_meta(SceneAssets.DRAFT_META, true)
	var visual := AssetDraftBox.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	draft.add_child(visual)
	var undo := get_undo_redo()
	undo.create_action("Добавить набросок", UndoRedo.MERGE_DISABLE, root)
	undo.add_do_method(self, "_attach_scene_asset", props, draft, root)
	undo.add_do_property(visual, &"owner", root)
	undo.add_do_reference(draft)
	undo.add_undo_method(self, "_detach_scene_asset", props, draft)
	undo.commit_action()


func _replace_asset_draft(id: String, anchor: Node3D) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or not is_instance_valid(anchor) or anchor.owner != root \
			or not anchor.has_meta(SceneAssets.DRAFT_META) or not SceneAssets.is_scene_id(id):
		return
	var old := anchor.get_node_or_null("Visual") as Node3D
	if old == null or old.owner != root:
		_object_library.show_status("Нужен локальный дочерний узел Visual.", true)
		return
	var template := load(SceneAssets.path_for(id)) as PackedScene
	if template == null:
		return
	var visual := template.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	if visual == null:
		return
	var bounds := SceneAssets.mesh_bounds(visual)
	if not bounds.has_surface():
		visual.free()
		_object_library.show_status("У шаблона нет меша для размещения.", true)
		return
	var center := bounds.get_center()
	visual.position = -Vector3(center.x, bounds.position.y, center.z)
	visual.name = "Visual"
	var undo := get_undo_redo()
	undo.create_action("Заменить форму наброска", UndoRedo.MERGE_DISABLE, root)
	undo.add_do_method(self, "_swap_asset_draft_visual", anchor, old, visual, root)
	undo.add_undo_method(self, "_swap_asset_draft_visual", anchor, visual, old, root)
	undo.add_do_reference(visual)
	undo.add_undo_reference(old)
	undo.commit_action()
	_object_library.show_status("Форма заменена. Положение и привязки сохранены · Ctrl+Z отменяет.")


func _swap_asset_draft_visual(anchor: Node3D, old: Node3D, visual: Node3D, root: Node) -> void:
	var order := old.get_index()
	anchor.remove_child(old)
	anchor.add_child(visual)
	anchor.move_child(visual, order)
	visual.owner = root
	EditorInterface.mark_scene_as_unsaved()
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(anchor)


func _place_scene_asset(id: String, anchor: Node3D) -> void:
	_stop_scene_object_brush()
	var root := EditorInterface.get_edited_scene_root()
	if root == null: return
	var map := root.find_child("Map", true, false) as EmberMapLoader
	var parent := map.get_node_or_null("Props") if map != null else root
	if not parent is Node3D: return
	var packed := load(SceneAssets.path_for(id)) as PackedScene
	if packed == null: return
	var instance := packed.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	if instance == null: return
	var position := Vector3.ZERO
	var source := str(SceneAssets.metadata(SceneAssets.path_for(id)).get("source", ""))
	var units := map.imported_tile_size if map != null and source.get_extension() != "tscn" else 1.0
	instance.scale *= units
	if is_instance_valid(anchor): position = anchor.global_position + Vector3(units, 0, 0)
	else:
		var start := root.find_child("player_start", true, false) as Node3D
		if start != null: position = start.global_position
	instance.position = (parent as Node3D).to_local(position)
	var undo := get_undo_redo()
	undo.create_action("Добавить 3D-объект", UndoRedo.MERGE_DISABLE, root)
	undo.add_do_method(self, "_attach_scene_asset", parent, instance, root)
	undo.add_do_reference(instance)
	undo.add_undo_method(self, "_detach_scene_asset", parent, instance)
	undo.commit_action()

func _attach_scene_asset(parent: Node, instance: Node3D, root: Node) -> void:
	parent.add_child(instance, true)
	instance.owner = root
	EditorInterface.mark_scene_as_unsaved()
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(instance)

func _detach_scene_asset(parent: Node, instance: Node3D) -> void:
	EditorInterface.get_selection().remove_node(instance)
	if instance.get_parent() == parent: parent.remove_child(instance)
	EditorInterface.mark_scene_as_unsaved()
