@tool
class_name EmberVoxelObjectLibraryPanel
extends VBoxContainer
## Persistent bottom shelf for choosing canonical voxel objects. Catalog,
## previews and placement remain owned by the existing Ember systems.

signal place_requested(model_id: String, anchor: Node3D)
signal brush_requested(model_id: String)
signal edit_requested(model_id: String)
signal open_resource_requested(model_id: String)
signal new_shape_requested
signal new_tree_requested
signal tree_variant_requested(model_id: String)
signal generate_similar_requested(model_id: String)
signal close_requested
signal import_scene_requested
signal update_scene_requested(model_id: String)
signal rebuild_library_requested
signal warehouse_import_requested(entry: Dictionary)
signal draft_requested(anchor: Node3D)
signal replace_draft_requested(model_id: String, anchor: Node3D)

const SceneAssets = preload("res://addons/ember_import/ember_scene_asset_library.gd")
const Warehouse = preload("res://addons/ember_import/ember_scene_asset_warehouse.gd")
const VisualLibraryPicker = preload("res://addons/ember_import/ember_visual_library_picker.gd")
const VoxelVisuals = preload("res://scripts/ember_voxel_visuals.gd")
const VoxelPreviewRenderer = preload("res://addons/ember_import/ember_voxel_preview_renderer.gd")
const WorkshopTheme = preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")
const GenerativeObjects = preload("res://addons/ember_import/ember_voxel_tree_object_creation.gd")
const HedgeSnap = preload("res://addons/ember_import/ember_hedge_snap.gd")
const ModelStore = preload("res://addons/ember_import/ember_voxel_model_store.gd")

var _all_entries: Array[Dictionary] = []
var _owner_filter := "all"
var _scene_assets_only := false
var _anchor: WeakRef
var _can_place := false
var _textures: Dictionary = {}

var _context_label: Label
var _picker: EmberVisualLibraryPicker
var _preview: TextureRect
var _name_label: Label
var _id_label: Label
var _metadata_label: Label
var _owner_label: Label
var _place_button: Button
var _brush_button: Button
var _edit_button: Button
var _more_button: MenuButton
var _filter_buttons: Dictionary = {}
var _status: Label
var _preview_renderer: EmberVoxelPreviewRenderer
var recipe_directory := "res://content/editor/voxel_generators"
var _variations: OptionButton
var _preferred_variation := ""
var _refresh_pending := false
var _filesystem: Object
var defer_initial_refresh := false
var _catalog_dirty := true
var _warehouse_mode := false
var _warehouse_toggle: OptionButton
var _warehouse_pack: OptionButton
var _warehouse_category: OptionButton
var _warehouse_preview_button: Button
var _warehouse_usage: OptionButton
var _draft_button: Button
var _replace_button: Button
var _warehouse_bounds: Dictionary = {}
var _warehouse_preview_started: Dictionary = {}


func _ready() -> void:
	if get_child_count() == 0:
		_build()
	if not ModelStore.asset_events.assets_published.is_connected(_on_assets_published):
		ModelStore.asset_events.assets_published.connect(_on_assets_published)
	if not visibility_changed.is_connected(_on_library_visibility_changed):
		visibility_changed.connect(_on_library_visibility_changed)
	if Engine.is_editor_hint():
		_filesystem = EditorInterface.get_resource_filesystem()
		if not _filesystem.resources_reimported.is_connected(_on_scene_sources_reimported):
			_filesystem.resources_reimported.connect(_on_scene_sources_reimported)
		if not _filesystem.filesystem_changed.is_connected(_queue_catalog_refresh):
			_filesystem.filesystem_changed.connect(_queue_catalog_refresh)
	if not defer_initial_refresh:
		refresh()


func _exit_tree() -> void:
	if ModelStore.asset_events.assets_published.is_connected(_on_assets_published):
		ModelStore.asset_events.assets_published.disconnect(_on_assets_published)
	if is_instance_valid(_filesystem) and _filesystem.filesystem_changed.is_connected(_queue_catalog_refresh):
		_filesystem.filesystem_changed.disconnect(_queue_catalog_refresh)
	if is_instance_valid(_filesystem) and _filesystem.resources_reimported.is_connected(_on_scene_sources_reimported):
		_filesystem.resources_reimported.disconnect(_on_scene_sources_reimported)
	_refresh_pending = false


func _on_scene_sources_reimported(paths: PackedStringArray) -> void:
	for entry in SceneAssets.entries():
		if str(SceneAssets.metadata(entry.previewPath).get("source", "")) in paths:
			_textures.erase(entry.id)
			if is_instance_valid(_preview_renderer): _preview_renderer.clear_cache(entry.previewPath)
	_queue_catalog_refresh()


func _on_assets_published(paths: PackedStringArray) -> void:
	for path in paths:
		_textures.erase(path.get_file().get_basename())
		if is_instance_valid(_preview_renderer):
			_preview_renderer.clear_cache(path)
	_queue_catalog_refresh()


func _on_library_visibility_changed() -> void:
	if is_visible_in_tree() and _catalog_dirty:
		_queue_catalog_refresh()


func _queue_catalog_refresh() -> void:
	_catalog_dirty = true
	if _refresh_pending or not is_inside_tree():
		return
	_refresh_pending = true
	_refresh_after_publication.call_deferred()


func _refresh_after_publication() -> void:
	_refresh_pending = false
	if is_inside_tree() and is_visible_in_tree():
		refresh() # Existing projection retains query, owner filter and selection.


func open_for(anchor: Node3D, can_place: bool, placement_text: String) -> void:
	if get_child_count() == 0:
		_build()
	_anchor = weakref(anchor) if is_instance_valid(anchor) else null
	_can_place = can_place
	_context_label.text = placement_text
	if _catalog_dirty:
		refresh()
	else:
		_refresh_details()


func set_scene_assets_only(value: bool) -> void:
	if _scene_assets_only == value:
		return
	_scene_assets_only = value
	if not value:
		_warehouse_mode = false
	if is_instance_valid(_warehouse_toggle):
		_warehouse_toggle.visible = value
		_warehouse_toggle.select(1 if _warehouse_mode else 0)
		_warehouse_pack.visible = _warehouse_mode
		_warehouse_category.visible = _warehouse_mode and _warehouse_category.item_count > 1
		_draft_button.visible = value
	_catalog_dirty = true
	var title := find_child("AssetShelfTitle", true, false) as Label
	if title != null:
		title.text = "АССЕТЫ" if value else "ОБЪЕКТЫ"
	for control_name in ["VoxelLibraryNewShape", "VoxelLibraryNewLargeTree", "VoxelObjectLibraryFilters"]:
		var control := find_child(control_name, true, false) as Control
		if control != null:
			control.visible = not value
	if is_instance_valid(_brush_button):
		_brush_button.visible = not value
	if is_instance_valid(_more_button):
		_configure_asset_menu()
	if is_visible_in_tree():
		refresh()


func refresh(preferred_id := "", cached_only := false) -> void:
	if _picker == null or defer_initial_refresh:
		return
	var selected_id := preferred_id if not preferred_id.is_empty() else selected_model_id()
	_all_entries.clear()
	if _warehouse_mode:
		_all_entries = Warehouse.entries(Warehouse.root_path())
		_refresh_warehouse_packs()
		_refresh_warehouse_categories()
		_catalog_dirty = false
		_apply_filter(selected_id)
		return
	var entries := VoxelVisuals.entries()
	if _scene_assets_only:
		entries = entries.filter(func(entry: Dictionary) -> bool:
			return "bush" in entry.get("tags", []) and HedgeSnap.recipe_profile(str(entry.id)) != Vector4.ZERO)
	_all_entries = GenerativeObjects.grouped_entries(entries, recipe_directory)
	_all_entries.append_array(SceneAssets.entries())
	_catalog_dirty = cached_only
	_preferred_variation = selected_id
	_apply_filter(selected_id)
	if DisplayServer.get_name() != "headless":
		for entry in _all_entries:
			for member in entry.get("variations", [entry]):
				_preview_renderer.queue_preview(str(member.id), str(member.get("previewPath", "")),cached_only)


func prepare_for_startup() -> void:
	defer_initial_refresh = false
	refresh("",true)


func preparation_pending_count() -> int:
	return _preview_renderer.pending_count() if is_instance_valid(_preview_renderer) else 0


func preparation_failure_count() -> int:
	return _preview_renderer.failure_count() if is_instance_valid(_preview_renderer) else 0


func preparation_loading_fraction() -> float:
	return _preview_renderer.loading_fraction() if is_instance_valid(_preview_renderer) else 0.0


func cancel_preparation() -> void:
	if is_instance_valid(_preview_renderer):
		_preview_renderer.cancel_pending()


func refresh_context(anchor: Node3D, can_place: bool, placement_text: String) -> void:
	_anchor = weakref(anchor) if is_instance_valid(anchor) else null
	_can_place = can_place
	if _context_label != null:
		_context_label.text = placement_text
	_refresh_details()


func show_status(message: String, error := false) -> void:
	if _status == null:
		return
	_status.text = message
	_status.modulate = Color(1.0, 0.45, 0.40) if error else Color(0.60, 0.82, 0.94)


func _build() -> void:
	var base_theme := EditorInterface.get_editor_theme() if Engine.is_editor_hint() else ThemeDB.get_default_theme()
	theme = WorkshopTheme.build(base_theme)
	name = "EmberVoxelObjectLibrary"
	custom_minimum_size = Vector2(760, 330)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	add_child(header)
	var title := Label.new()
	title.name = "AssetShelfTitle"
	title.text = "ОБЪЕКТЫ"
	title.modulate = Color(0.96, 0.72, 0.32)
	title.add_theme_font_size_override("font_size", 16)
	header.add_child(title)
	_context_label = Label.new()
	_context_label.name = "VoxelObjectPlacementContext"
	_context_label.text = "Место: откройте Ember Map"
	_context_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_context_label.clip_text = true
	_context_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_context_label.modulate = Color(0.66, 0.74, 0.84)
	header.add_child(_context_label)
	_warehouse_toggle = OptionButton.new()
	_warehouse_toggle.name = "SceneAssetSource"
	_warehouse_toggle.add_item("В проекте")
	_warehouse_toggle.add_item("На складе")
	_warehouse_toggle.visible = _scene_assets_only
	_warehouse_toggle.item_selected.connect(func(index: int):
		_warehouse_mode = index == 1
		_warehouse_pack.visible = _warehouse_mode
		_warehouse_category.hide()
		_status.text = ""
		refresh()
	)
	header.add_child(_warehouse_toggle)
	_warehouse_pack = OptionButton.new()
	_warehouse_pack.name = "WarehousePackFilter"
	_warehouse_pack.hide()
	_warehouse_pack.item_selected.connect(func(_index: int):
		_refresh_warehouse_categories()
		_apply_filter(selected_model_id())
	)
	header.add_child(_warehouse_pack)
	_draft_button = Button.new()
	_draft_button.name = "AddSceneAssetDraft"
	_draft_button.text = "+ Набросок"
	_draft_button.visible = _scene_assets_only
	_draft_button.pressed.connect(func(): draft_requested.emit(_selected_anchor()))
	header.add_child(_draft_button)
	var import_scene := Button.new()
	import_scene.name = "ImportSceneAsset"
	import_scene.text = "Импорт 3D…"
	import_scene.pressed.connect(func(): import_scene_requested.emit())
	header.add_child(import_scene)
	var new_shape := Button.new()
	new_shape.name = "VoxelLibraryNewShape"
	new_shape.text = "+ Новая форма"
	new_shape.pressed.connect(func() -> void: new_shape_requested.emit())
	header.add_child(new_shape)
	var new_tree := Button.new()
	new_tree.name = "VoxelLibraryNewLargeTree"
	new_tree.text = "Генерация…"
	new_tree.tooltip_text = "Открыть мастерскую процедурных объектов. Сейчас подключён генератор деревьев 64–256 vox; результаты сохраняются в библиотеку, не в карту."
	new_tree.pressed.connect(func() -> void: new_tree_requested.emit())
	header.add_child(new_tree)
	var rebuild_library := Button.new()
	rebuild_library.name = "RebuildVoxelLibrary"
	rebuild_library.text = "Пересобрать всю библиотеку"
	rebuild_library.tooltip_text = "Все модели и вариации по одной. Source/рецепты не меняются; прогресс и отмена в Ember Migration."
	rebuild_library.pressed.connect(func(): rebuild_library_requested.emit())
	var close := Button.new()
	close.name = "CloseVoxelObjectLibrary"
	close.text = "Закрыть"
	close.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(close)

	var filters := HBoxContainer.new()
	filters.name = "VoxelObjectLibraryFilters"
	filters.add_theme_constant_override("separation", 4)
	add_child(filters)
	var filter_group := ButtonGroup.new()
	_add_filter(filters, filter_group, "all", "Все", true)
	_add_filter(filters, filter_group, "godot", "Готовы в Godot")
	filters.add_child(rebuild_library)
	_warehouse_category = OptionButton.new()
	_warehouse_category.name = "WarehouseCategoryFilter"
	_warehouse_category.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_warehouse_category.tooltip_text = "Категории моделей на складе"
	_warehouse_category.item_selected.connect(func(_index: int): _apply_filter(selected_model_id()))
	_warehouse_category.hide()
	add_child(_warehouse_category)

	var body := HBoxContainer.new()
	body.name = "VoxelObjectLibraryBody"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	add_child(body)
	_picker = VisualLibraryPicker.new() as EmberVisualLibraryPicker
	_picker.setup("КАТАЛОГ", [], "")
	_picker.custom_minimum_size = Vector2(420, 260)
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_picker.set_tile_layout(Vector2i(96, 96), 154, 2)
	_picker.set_choose_visible(false)
	_picker.selection_changed.connect(func(_value: String) -> void: _refresh_details())
	_picker.value_chosen.connect(func(_value: String) -> void: _place_selected())
	body.add_child(_picker)

	var details_panel := PanelContainer.new()
	details_panel.name = "VoxelObjectLibraryDetails"
	details_panel.custom_minimum_size.x = 280.0
	details_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	body.add_child(details_panel)
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_%s" % side, 10)
	details_panel.add_child(margin)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 6)
	margin.add_child(details)
	_preview = TextureRect.new()
	_preview.name = "VoxelObjectLibraryPreview"
	_preview.custom_minimum_size = Vector2(140, 92)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	details.add_child(_preview)
	_name_label = Label.new()
	_name_label.name = "VoxelObjectLibraryName"
	_name_label.add_theme_font_size_override("font_size", 16)
	_name_label.clip_text = true
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	details.add_child(_name_label)
	_variations = OptionButton.new()
	_variations.name = "VoxelObjectVariations"
	_variations.item_selected.connect(func(_index: int):
		_preferred_variation = selected_model_id()
		_refresh_variant_details()
	)
	details.add_child(_variations)
	_id_label = Label.new()
	_id_label.name = "VoxelObjectLibraryId"
	_id_label.modulate = Color(0.54, 0.64, 0.74)
	_id_label.clip_text = true
	_id_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	details.add_child(_id_label)
	_metadata_label = Label.new()
	_metadata_label.name = "VoxelObjectLibraryMetadata"
	_metadata_label.clip_text = true
	_metadata_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	details.add_child(_metadata_label)
	_owner_label = Label.new()
	_owner_label.name = "VoxelObjectLibraryOwner"
	_owner_label.clip_text = true
	_owner_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	details.add_child(_owner_label)
	_warehouse_usage = OptionButton.new()
	_warehouse_usage.name = "WarehouseAssetUsage"
	_warehouse_usage.tooltip_text = "Где использовать модель после добавления в проект"
	_warehouse_usage.add_item("Объект карты")
	_warehouse_usage.set_item_metadata(0, "")
	for role: String in ["furnish", "room_surface", "room_decor", "pendant"]:
		_warehouse_usage.add_item(SceneAssets.FACADE_LABELS[role])
		_warehouse_usage.set_item_metadata(_warehouse_usage.item_count - 1, role)
	_warehouse_usage.hide()
	details.add_child(_warehouse_usage)
	_warehouse_preview_button = Button.new()
	_warehouse_preview_button.name = "WarehouseSelectedPreview"
	_warehouse_preview_button.text = "Показать превью"
	_warehouse_preview_button.pressed.connect(func():
		_request_warehouse_preview(_picker.selected_entry())
	)
	_warehouse_preview_button.hide()
	details.add_child(_warehouse_preview_button)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_child(spacer)
	_edit_button = Button.new()
	_edit_button.name = "EditVoxelObjectTemplate"
	_edit_button.text = "Редактировать шаблон"
	_edit_button.tooltip_text = "Открыть общую voxel-модель в Canvas. Изменения затронут все её экземпляры в сценах."
	_edit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit_button.pressed.connect(_edit_selected)
	details.add_child(_edit_button)
	var brush_button := Button.new()
	_brush_button = brush_button
	brush_button.name = "BrushVoxelObject"
	brush_button.text = "Расставлять кистью…"
	brush_button.tooltip_text = "Выбрать объект один раз: клик ставит экземпляр, ведение ЛКМ — мазок. Esc выключает кисть."
	brush_button.pressed.connect(func() -> void:
		if _can_place and not selected_model_id().is_empty():
			brush_requested.emit(selected_model_id())
	)
	details.add_child(brush_button)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	details.add_child(actions)
	_place_button = Button.new()
	_place_button.name = "PlaceVoxelObject"
	_place_button.text = "Поставить в сцену"
	_place_button.theme_type_variation = &"WorkshopPrimaryButton"
	_place_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_place_button.pressed.connect(_place_selected)
	actions.add_child(_place_button)
	_more_button = MenuButton.new()
	_more_button.name = "VoxelObjectLibraryMore"
	_more_button.text = "Ещё…"
	_configure_asset_menu()
	_more_button.get_popup().id_pressed.connect(_on_more_action)
	actions.add_child(_more_button)
	_replace_button = Button.new()
	_replace_button.name = "ReplaceSceneAssetDraft"
	_replace_button.text = "Заменить форму"
	_replace_button.visible = false
	_replace_button.pressed.connect(func():
		var id := selected_model_id()
		if _warehouse_mode:
			id = _imported_warehouse_id(_picker.selected_entry())
		replace_draft_requested.emit(id, _selected_anchor())
	)
	details.add_child(_replace_button)

	_status = Label.new()
	_status.name = "VoxelObjectLibraryStatus"
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.modulate = Color(0.60, 0.82, 0.94)
	add_child(_status)
	_preview_renderer = VoxelPreviewRenderer.new() as EmberVoxelPreviewRenderer
	_preview_renderer.preview_ready.connect(_on_preview_ready)
	add_child(_preview_renderer)


func _configure_asset_menu() -> void:
	var popup := _more_button.get_popup()
	popup.clear()
	popup.add_item("Открыть Godot Resource", 0)
	popup.add_item("Обновить источник", 4)
	if not _scene_assets_only:
		popup.add_item("Создать вариант из рецепта…", 2)
		popup.add_item("Генерировать похожие · параметры…", 3)


func _add_filter(parent: Node, group: ButtonGroup, value: String, title: String, active := false) -> void:
	var button := Button.new()
	button.name = "VoxelObjectFilter_%s" % value
	button.text = title
	button.toggle_mode = true
	button.button_group = group
	button.button_pressed = active
	button.theme_type_variation = &"WorkshopSegmentButton"
	button.pressed.connect(func() -> void:
		_owner_filter = value
		_apply_filter(selected_model_id())
	)
	parent.add_child(button)
	_filter_buttons[value] = button


func _refresh_warehouse_packs() -> void:
	var previous := str(_warehouse_pack.get_selected_metadata()) if _warehouse_pack.selected >= 0 else ""
	var packs: Dictionary = {}
	for entry in _all_entries:
		packs[entry.pack] = int(packs.get(entry.pack, 0)) + 1
	var names := packs.keys()
	names.sort()
	_warehouse_pack.clear()
	_warehouse_pack.add_item("Все паки (%d)" % _all_entries.size())
	_warehouse_pack.set_item_metadata(0, "")
	for pack: String in names:
		var index := _warehouse_pack.item_count
		_warehouse_pack.add_item("%s (%d)" % [pack, packs[pack]])
		_warehouse_pack.set_item_metadata(index, pack)
		if pack == previous:
			_warehouse_pack.select(index)


func _refresh_warehouse_categories() -> void:
	var pack := str(_warehouse_pack.get_selected_metadata()) if _warehouse_pack.selected >= 0 else ""
	var previous := str(_warehouse_category.get_selected_metadata()) if _warehouse_category.selected >= 0 else ""
	var counts := {}
	for entry in _all_entries:
		var category := str(entry.get("category", ""))
		if not category.is_empty() and (pack.is_empty() or entry.pack == pack):
			counts[category] = int(counts.get(category, 0)) + 1
	var categories := counts.keys()
	categories.sort()
	_warehouse_category.clear()
	_warehouse_category.add_item("Все категории")
	_warehouse_category.set_item_metadata(0, "")
	for category: String in categories:
		var index := _warehouse_category.item_count
		_warehouse_category.add_item("%s (%d)" % [category, counts[category]])
		_warehouse_category.set_item_metadata(index, category)
		if category == previous:
			_warehouse_category.select(index)
	_warehouse_category.visible = _warehouse_mode and not categories.is_empty()


func _apply_filter(preferred_id: String) -> void:
	var filtered: Array[Dictionary] = []
	var pack := str(_warehouse_pack.get_selected_metadata()) if _warehouse_mode and _warehouse_pack.selected >= 0 else ""
	var category := str(_warehouse_category.get_selected_metadata()) if _warehouse_mode and _warehouse_category.selected >= 0 else ""
	for entry in _all_entries:
		if not category.is_empty() and entry.get("category", "") != category:
			continue
		if not pack.is_empty() and entry.pack != pack:
			continue
		if _scene_assets_only or _owner_filter == "all" or str(entry.get("owner", "")) == _owner_filter:
			var projected := entry.duplicate(true)
			var model_id := str(projected.get("id", ""))
			if _textures.has(model_id):
				projected["texture"] = _textures[model_id]
			filtered.append(projected)
	for entry in filtered:
		for member in entry.get("variations", []):
			if str(member.id) == preferred_id:
				_preferred_variation = preferred_id
				preferred_id = str(entry.id)
				break
	_picker.set_page_size(72 if _warehouse_mode else 0)
	_picker.set_entries(filtered, preferred_id, false)
	_refresh_details()


func _refresh_details() -> void:
	if _picker == null:
		return
	var group := _picker.selected_entry()
	_variations.clear()
	for member in group.get("variations", []):
		_variations.add_item(str(member.get("variation_name", "Основной")))
		_variations.set_item_metadata(_variations.item_count - 1, str(member.id))
		if str(member.id) == _preferred_variation:
			_variations.select(_variations.item_count - 1)
	_variations.visible = _variations.item_count > 1
	_refresh_variant_details()


func selected_model_id() -> String:
	if _variations != null and _variations.selected >= 0:
		return str(_variations.get_item_metadata(_variations.selected))
	return _picker.selected_id() if _picker != null else ""


func _refresh_variant_details() -> void:
	var group := _picker.selected_entry()
	if is_instance_valid(_draft_button):
		_draft_button.disabled = not _can_place
	if _warehouse_mode:
		_show_warehouse_entry(group)
		return
	_warehouse_usage.hide()
	_warehouse_preview_button.hide()
	_place_button.text = "Поставить в сцену"
	_edit_button.visible = true
	_more_button.visible = true
	if is_instance_valid(_replace_button):
		_replace_button.visible = _is_draft_selected() and SceneAssets.is_scene_id(selected_model_id())
	var entry := group
	var selected := selected_model_id()
	for member in group.get("variations", []):
		if str(member.id) == selected:
			entry = member
			break
	var model_id := str(entry.get("id", ""))
	var title := str(group.get("title", model_id))
	var owner := str(entry.get("owner", ""))
	_preview.texture = _textures.get(model_id, null) as Texture2D
	_name_label.text = title if not title.is_empty() else "Выберите объект"
	_name_label.tooltip_text = _name_label.text
	_id_label.text = model_id
	_id_label.tooltip_text = model_id
	_metadata_label.text = "Размер: %s" % str(entry.get("scale", "")).replace(" blocks", "")
	var tags := PackedStringArray(entry.get("tags", []))
	if not tags.is_empty():
		_metadata_label.text += "\nТеги: %s" % ", ".join(tags)
	_owner_label.text = (
		"● Готов для сцены"
		if owner == "godot"
		else "◇ Ожидает переноса · prefab соберётся при добавлении"
	)
	_owner_label.tooltip_text = (
		"Модель уже хранится как Godot Resource."
		if owner == "godot"
		else "Native source не найден. Готовый объект не изменён."
	)
	_owner_label.modulate = Color(0.50, 0.86, 0.62) if owner == "godot" else Color(0.94, 0.70, 0.38)
	_place_button.disabled = model_id.is_empty() or not _can_place
	if is_instance_valid(_brush_button): # Preserve old shelf instances during editor script hot-reload.
		_brush_button.disabled = _place_button.disabled or SceneAssets.is_scene_id(model_id)
		var module := "bush" in tags and HedgeSnap.recipe_profile(model_id) != Vector4.ZERO
		_brush_button.visible = module or not _scene_assets_only
		_place_button.visible = not module
		_brush_button.text = "Стыковать в 3D…" if module else "Расставлять кистью…"
		_brush_button.tooltip_text = "ЛКМ ставит модуль. Наведите на конец изгороди для привязки. R поворачивает на 90°." if module else "ЛКМ ставит экземпляр, ведение ЛКМ — мазок. Esc выключает кисть."
	_edit_button.disabled = model_id.is_empty()
	_edit_button.text = "Редактировать шаблон"
	_edit_button.tooltip_text = "Открыть общую native voxel-модель в Canvas. Изменения затронут все её экземпляры."
	if SceneAssets.is_scene_id(model_id):
		_edit_button.tooltip_text = "Открыть сцену-шаблон. Локальные материалы, вложения и трансформы хранятся здесь, отдельно от исходника."
	var popup := _more_button.get_popup()
	popup.set_item_disabled(popup.get_item_index(4), not SceneAssets.is_scene_id(model_id))
	popup.set_item_disabled(popup.get_item_index(0), owner != "godot")
	if _scene_assets_only:
		return
	if SceneAssets.is_scene_id(model_id):
		popup.set_item_disabled(popup.get_item_index(2), true)
		popup.set_item_disabled(popup.get_item_index(3), true)
		return
	var recipe_path := recipe_directory.path_join(model_id + ".tres")
	popup.set_item_disabled(popup.get_item_index(2), owner != "godot" or not ResourceLoader.exists(recipe_path))
	var recipe := GenerativeObjects.load_recipe(model_id, recipe_directory)
	var generator := preload("res://addons/ember_import/ember_voxel_generator.gd")
	if popup.get_item_index(3) < 0: popup.add_item("Генерировать похожие · параметры…", 3)
	popup.set_item_disabled(popup.get_item_index(3), recipe == null or not generator.validation_errors(recipe).is_empty() or generator.creation_fields(str(recipe.generator_id)).is_empty())


func _selected_anchor() -> Node3D:
	return _anchor.get_ref() as Node3D if _anchor != null else null


func _is_draft_selected() -> bool:
	var anchor := _selected_anchor()
	return _can_place and is_instance_valid(anchor) and anchor.has_meta(SceneAssets.DRAFT_META)


func _imported_warehouse_id(entry: Dictionary) -> String:
	if entry.is_empty():
		return ""
	var id := SceneAssets.PREFIX + str(entry.key)
	var info := SceneAssets.metadata(SceneAssets.path_for(id))
	var provenance: Dictionary = info.get("warehouse", {})
	return id if provenance.get("key", "") == entry.key else ""


func _show_warehouse_entry(entry: Dictionary) -> void:
	var id := str(entry.get("id", ""))
	var imported := _imported_warehouse_id(entry)
	var first_view: bool = _warehouse_usage.get_meta("entry_id", "") != id
	var ready: bool = entry.get("ready", false)
	if ready and entry.get("meshopt", false):
		ready = FileAccess.file_exists(Warehouse.root_path().path_join(str(entry.file)))
	if first_view:
		_warehouse_usage.set_meta("entry_id", id)
		var usage := str(entry.get("usage_default", ""))
		for option in _warehouse_usage.item_count:
			if _warehouse_usage.get_item_metadata(option) == usage:
				_warehouse_usage.select(option)
				break
	_warehouse_usage.visible = imported.is_empty() and ready
	_warehouse_preview_button.visible = ready and entry.get("meshopt", false) and not _textures.has(id)
	_warehouse_preview_button.disabled = _warehouse_preview_started.has(id)
	_preview.texture = _textures.get(id, null) as Texture2D
	_name_label.text = str(entry.get("title", "Выберите объект"))
	_name_label.tooltip_text = _name_label.text
	_id_label.text = str(entry.get("pack", "Склад ассетов"))
	_id_label.tooltip_text = str(entry.get("source", Warehouse.root_path()))
	if imported.is_empty():
		_owner_label.text = "Доступен на складе" if ready else "Файл на складе недоступен"
	else:
		var usage := str(SceneAssets.metadata(SceneAssets.path_for(imported)).get("facade_slot", ""))
		_owner_label.text = "В проекте · " + str(SceneAssets.FACADE_LABELS.get(usage, "Объект карты"))
	_owner_label.tooltip_text = str(entry.get("credit", ""))
	_metadata_label.text = str(entry.get("license", ""))
	var bounds: AABB = _warehouse_bounds.get(id, AABB())
	var anchor := _selected_anchor()
	var has_draft := _is_draft_selected()
	var scale := anchor.scale.abs() if has_draft else Vector3.ONE
	if bounds.has_surface():
		var size := bounds.size * scale
		_metadata_label.text += " · %.2f × %.2f × %.2f м" % [size.x, size.y, size.z]
	if has_draft:
		var draft := SceneAssets.mesh_bounds(anchor).size * scale
		_metadata_label.text += "\nНа карте %.2f × %.2f × %.2f м" % [draft.x, draft.y, draft.z]
	_edit_button.visible = false
	_more_button.visible = false
	_brush_button.hide()
	_place_button.show()
	_place_button.text = "Добавить в проект" if imported.is_empty() else "Поставить в сцену"
	_place_button.disabled = not ready if imported.is_empty() else not _can_place
	_replace_button.visible = _is_draft_selected() and not imported.is_empty()
	if ready and not entry.get("meshopt", false):
		_request_warehouse_preview(entry)


func _request_warehouse_preview(entry: Dictionary) -> void:
	if DisplayServer.get_name() == "headless" or entry.is_empty() or _warehouse_preview_started.has(entry.id):
		return
	_warehouse_preview_started[entry.id] = true
	_warehouse_preview_button.disabled = true
	_load_warehouse_preview.call_deferred(entry)


func _load_warehouse_preview(entry: Dictionary) -> void:
	var loaded := Warehouse.load_model(Warehouse.root_path(), entry)
	if loaded.has("error"):
		_warehouse_preview_started.erase(entry.id)
		if _warehouse_mode and selected_model_id() == entry.id:
			_warehouse_preview_button.disabled = false
			show_status(str(loaded.error), true)
		return
	var model: Node3D = loaded.model
	var packed := PackedScene.new()
	_warehouse_bounds[entry.id] = SceneAssets.mesh_bounds(model)
	for child in model.find_children("*", "", true, false):
		child.owner = model
	var error := packed.pack(model)
	model.free()
	if error == OK:
		_preview_renderer.queue_packed_preview(str(entry.id), packed, true)
	else:
		_warehouse_preview_started.erase(entry.id)
	if _warehouse_mode and selected_model_id() == entry.id:
		_show_warehouse_entry(entry)


func _place_selected() -> void:
	if _picker == null or _place_button.disabled:
		return
	if _warehouse_mode:
		var entry := _picker.selected_entry()
		var imported := _imported_warehouse_id(entry)
		if imported.is_empty():
			entry["usage"] = str(_warehouse_usage.get_selected_metadata())
			warehouse_import_requested.emit(entry)
		else:
			place_requested.emit(imported, _selected_anchor())
		return
	place_requested.emit(selected_model_id(), _selected_anchor())


func _edit_selected() -> void:
	if _picker == null or _edit_button.disabled:
		return
	edit_requested.emit(selected_model_id())


func _on_more_action(id: int) -> void:
	var model_id := selected_model_id()
	if model_id.is_empty():
		return
	if id == 0:
		open_resource_requested.emit(model_id)
	elif id == 2:
		tree_variant_requested.emit(model_id)
	elif id == 3:
		generate_similar_requested.emit(model_id)
	elif id == 4:
		update_scene_requested.emit(model_id)


func _on_preview_ready(model_id: String, texture: Texture2D) -> void:
	_textures[model_id] = texture
	_picker.set_entry_texture(model_id, texture)
	if selected_model_id() == model_id:
		_preview.texture = texture
		if _warehouse_mode:
			_warehouse_preview_button.hide()
