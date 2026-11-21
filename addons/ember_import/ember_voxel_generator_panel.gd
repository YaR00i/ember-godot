@tool
extends VBoxContainer
## Common recipe UI lifecycle. Provider descriptors supply the editable fields.
## Canonical source and scene remain untouched until explicit variant creation.

const Generator = preload("res://addons/ember_import/ember_voxel_generator.gd")
const Creation = preload("res://addons/ember_import/ember_voxel_tree_object_creation.gd")
const VectorField = preload("res://addons/ember_import/ember_voxel_vector_field.gd")
const TreePartField = preload("res://addons/ember_import/ember_tree_part_density_field.gd")
const TreeBranchField = preload("res://addons/ember_import/ember_tree_branch_field.gd")
const ArtworkShelf = preload("res://addons/ember_import/ember_tree_artwork_shelf.gd")
const RecipeTabs = preload("res://addons/ember_import/ember_tree_recipe_tabs.gd")
const BuildingPlan = preload("res://addons/ember_import/ember_building_plan_field.gd")
const BuildingLayout = preload("res://addons/ember_import/ember_building_layout.gd")

signal preview_changed(packed: PackedScene, source: EmberVoxelModelResource)
signal tree_branch_selected(key: String)
signal variant_created(prop: EmberVoxelProp)
signal assets_changed(model_id: String)

var recipe_directory := "res://content/editor/voxel_generators"
var recipe: Resource
var creation: RefCounted
var context := {}
var controls := {}
var history := UndoRedo.new()
var _baseline: Resource
var _source: EmberVoxelModelResource
var _fields: VBoxContainer
var _info: Label
var _preview_button: Button
var _save_button: Button
var _syncing := false
var _save_mode: OptionButton
var _variation_name: LineEdit
var _source_id := ""
var _building_plan:Control


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE or not is_instance_valid(history):
		return
	# Tree exit also occurs on reparenting. Keep Undo/Redo until actual disposal,
	# and never synchronize UI while its child controls are being destroyed.
	if history.version_changed.is_connected(_sync_controls):
		history.version_changed.disconnect(_sync_controls)
	history.clear_history()
	history.free()
	history = null


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_info)
	_save_mode = OptionButton.new()
	_save_mode.add_item("Новая вариация", 0)
	_save_mode.add_item("Обновить выбранную вариацию", 1)
	_save_mode.add_item("Отдельный объект", 2)
	_save_mode.item_selected.connect(_save_mode_changed)
	add_child(_save_mode)
	_variation_name = LineEdit.new()
	_variation_name.placeholder_text = "Имя вариации, например Осенний"
	_variation_name.max_length = 80
	_variation_name.text_changed.connect(func(_text: String): _clear_preview())
	add_child(_variation_name)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	_fields = VBoxContainer.new()
	_fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_fields)
	var history_row := HBoxContainer.new()
	add_child(history_row)
	_button(history_row, "↶ Параметры", undo_parameters)
	_button(history_row, "↷", redo_parameters)
	_button(history_row, "Сбросить", discard)
	_preview_button = _button(self, "Собрать предпросмотр", prepare)
	_save_button = _button(self, "Сохранить вариацию и поставить", save_variant)
	_save_button.theme_type_variation = &"WorkshopPrimaryButton"
	_save_button.disabled = true
	history.version_changed.connect(_sync_controls)


func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func open_source(source: EmberVoxelModelResource, next_context := {}) -> bool:
	_clear_preview()
	history.clear_history()
	context = next_context
	_source = source
	recipe = null
	_baseline = null
	controls.clear()
	for child in _fields.get_children():
		child.free()
	if source == null:
		return false
	var source_id := str(context.get("source_id", source.model_id))
	_source_id = source_id
	var loaded := Creation.load_recipe(source_id, recipe_directory)
	if loaded == null or Generator.editing_fields(loaded).is_empty():
		_info.text = "Для модели нет поддерживаемого редактора рецепта."
		return false
	# Loading never regenerates geometry or modifies the saved recipe.
	recipe = loaded.duplicate(true)
	recipe.parameters = Generator.normalized_parameters(recipe.generator_id, recipe.parameters)
	if recipe.generator_id == Generator.BUILDING and not recipe.parameters.has("fixed_corner"):
		recipe.parameters.fixed_corner = BuildingLayout.front_corner(recipe.parameters)
	_baseline = recipe.duplicate(true)
	_save_mode.select(0)
	_variation_name.text = "Новая вариация"
	_save_button.text = "Сохранить вариацию и поставить"
	_info.text = ("Seed сохранён. Настройки меняют форму и цвет камня." if recipe.generator_id == Generator.ROCK else "Структура закреплена. Настройки меняют её оформление.") + "\nПредпросмотр — только рецепт; ручная лепка не переносится. Исходник не изменится."
	if recipe.generator_id == Generator.CLIFF:
		_info.text = "Трава сверху, земля и каменное основание. Толщина земли меняет долю камня.\nПредпросмотр точный; ручная лепка защищена до сохранения."
		if int(recipe.parameters.get("shape",0))==3:
			_info.text = "Цельный земляной выступ с травяной площадкой. Толщина земли меняет покрытие, не форму.\nСид и природная форма меняют силуэт; дальше можно лепить и красить в Canvas или3D."
	if recipe.generator_id == Generator.BUSH and int(recipe.parameters.generation_version) == Generator.BushProvider.FOLIAGE_VOLUME_VERSION:
		_info.text = "Выбери форму и настрой листву. Длина задаёт шаг модулей. Для стыковки используй одинаковую длину, ширину и высоту. Рецепт сохраняет рисунок дубовой листвы."
	if recipe.generator_id == Generator.BUSH and int(recipe.parameters.generation_version) == Generator.BushProvider.LEAFY_VERSION:
		_info.text = "Настрой форму, листья и ягоды. Ноль кистей даёт куст без плодов. Собери предпросмотр и сохрани вариацию."
	if recipe.generator_id == Generator.BUILDING:
		_info.text = "Размеры, этажи и крыша меняют форму дома. Цвета задают оформление.\nСоберите предпросмотр; исходник меняется только после сохранения."
	if recipe.generator_id==Generator.LARGE_TREE and int(recipe.parameters.generation_version) in [21,22,23,24,25]:
		_info.text="Настрой дерево и собери предпросмотр. Ручная лепка в вариацию не переносится."
	_rebuild_fields()
	_preview_button.disabled = false
	return true


func _rebuild_fields() -> void:
	# Descriptors may depend on the draft (style, provider capability, etc.).
	# Detach immediately, release after the input signal finishes.
	for child in _fields.get_children():
		_fields.remove_child(child)
		child.queue_free()
	controls.clear()
	var section := ""
	var grouped := bool(recipe.parameters.get("painted_tree", false))
	_syncing = true
	for field in _editing_fields():
		var parent: Container = RecipeTabs.field_parent(_fields, field) if grouped else _fields
		var field_type := str(field.get("type", "number"))
		if not grouped and str(field.group) != section:
			section = str(field.group)
			var heading := Label.new()
			heading.text = section.to_upper()
			_fields.add_child(heading)
		if field_type != "tree_artwork":
			if grouped and field_type not in ["tree_parts", "tree_branch_edits"]:
				var row := HBoxContainer.new()
				parent.add_child(row)
				parent = row
			var label := Label.new()
			label.text = field.label
			label.tooltip_text = field.label
			if parent is HBoxContainer:
				label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			parent.add_child(label)
		if str(field.get("type", "number")) == "tree_parts":
			var part:=TreePartField.new();part.configure(recipe.parameters,recipe.seed)
			part.value_changed.connect(set_tree_part_density);parent.add_child(part);controls[field.key]=part
		elif str(field.get("type", "")) == "tree_branch_edits":
			var branch := TreeBranchField.new()
			parent.add_child(branch)
			branch.configure(recipe.parameters, recipe.seed)
			branch.edits_changed.connect(set_tree_branch_edits)
			branch.branch_selected.connect(func(key: String): tree_branch_selected.emit(key))
			controls[field.key] = branch
		elif str(field.get("type", "")) == "tree_artwork":
			var shelf := ArtworkShelf.new()
			shelf.leaves = field.key == "tree_leaf_atlas"
			ArtworkShelf.add_to_tabs(parent, shelf, shelf.leaves)
			shelf.configure(recipe.parameters)
			shelf.artwork_selected.connect(func(value: Variant): set_parameter(field.key, value))
			controls[field.key] = shelf
		elif str(field.get("type", "number")) == "vector3i":
			var vector := VectorField.new()
			vector.setup(int(field.min), int(field.max))
			vector.set_vector_value(recipe.parameters[field.key])
			vector.value_changed.connect(func(value: Vector3i): set_parameter(field.key, value))
			parent.add_child(vector)
			controls[field.key] = vector
		elif str(field.get("type", "number")) == "bool":
			var toggle := CheckButton.new()
			toggle.button_pressed = bool(recipe.parameters[field.key])
			toggle.toggled.connect(func(value: bool): set_parameter(field.key, value))
			parent.add_child(toggle)
			controls[field.key] = toggle
		elif field.has("options"):
			var option := OptionButton.new()
			for title in field.options: option.add_item(title)
			option.select(field.values.find(recipe.parameters[field.key]) if field.has("values") else int(recipe.parameters[field.key]))
			if field.key == "foliage_style" and recipe.generator_id == Generator.LARGE_TREE: option.set_item_disabled(2, not Generator.LargeTreeProvider.FoliagePattern.supports_style(recipe.parameters, 2))
			option.item_selected.connect(func(value: int): set_parameter(field.key, field.values[value] if field.has("values") else value))
			if parent is HBoxContainer:
				option.fit_to_longest_item = false
				option.clip_text = true
				option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			parent.add_child(option)
			controls[field.key] = option
		elif str(field.get("type", "number")) == "color":
			var picker := ColorPickerButton.new()
			picker.custom_minimum_size.y = 30
			picker.edit_alpha = false
			picker.color = recipe.parameters[field.key]
			picker.color_changed.connect(func(value: Color): set_parameter(field.key, value))
			if parent is HBoxContainer:
				picker.custom_minimum_size.x = 52
			parent.add_child(picker)
			controls[field.key] = picker
		else:
			var value := SpinBox.new()
			value.min_value = field.min
			value.max_value = field.max
			value.step = float(field.get("step",1.0))
			if field.get("type","")=="float":
				value.custom_arrow_step=value.step;value.step=0.001
			value.value = recipe.parameters[field.key]
			value.value_changed.connect(func(number: float): set_parameter(field.key, number if field.get("type","")=="float" else int(number)))
			parent.add_child(value)
			controls[field.key] = value
	_sync_rock_fields()
	_syncing = false
	_building_plan=null
	if recipe.generator_id==Generator.BUILDING:
		_building_plan=BuildingPlan.new();_building_plan.add_tools(_fields)
		_building_plan.configure(recipe.parameters,recipe.structure)
		_building_plan.changed.connect(set_building_layout)

func set_building_layout(parameters:Dictionary,structure:Dictionary)->void:
	var normalized=Generator.normalized_parameters(Generator.BUILDING,parameters)
	var errors=Generator.BuildingProvider.Layout.errors(structure,normalized)
	if not errors.is_empty():_info.text=errors[0];_building_plan.cancel();return
	history.create_action("План дома")
	history.add_do_method(_assign_building.bind(normalized,structure.duplicate(true)))
	history.add_undo_method(_assign_building.bind(recipe.parameters.duplicate(true),recipe.structure.duplicate(true)))
	history.commit_action()

func _assign_building(parameters:Dictionary,structure:Dictionary)->void:
	recipe.parameters=parameters.duplicate(true);recipe.structure=structure.duplicate(true)
	_clear_preview();_sync_controls()
	_info.text="План изменён. Соберите точный предпросмотр; сохранённый дом пока прежний."

func forward_building_input(camera:Camera3D,event:InputEvent,frame:Transform3D)->bool:
	if not is_instance_valid(_building_plan):
		return false
	frame.origin -= frame.basis * building_source_offset()
	return _building_plan.forward_input(camera,event,frame)


func building_source_offset() -> Vector3:
	return _source.solid_surface.get("building_offset", Vector3.ZERO) if _source != null else Vector3.ZERO

func cancel_building_gesture()->bool:
	if not is_instance_valid(_building_plan) or not _building_plan._drag:return false
	_building_plan.cancel();return true


func _sync_rock_fields() -> void:
	if recipe.generator_id != Generator.ROCK: return
	if controls.has("dimensions"):
		controls.dimensions.set_axis_maximum(Generator.Rock.dimension_limits(recipe.parameters))
		controls.dimensions.set_vector_value(recipe.parameters.dimensions)
		controls.dimensions.tooltip_text = "Максимум сетки — 524 288 ячеек, включая округление X/Z до блока."
	if controls.has("crystal_base_size"):
		controls.crystal_base_size.editable = bool(recipe.parameters.crystal_base_enabled)
	for field in Generator.Rock.Surface.fields():
		if not controls.has(field.key): continue
		var control: Control = controls[field.key]
		var enabled := Generator.Rock.Surface.field_enabled(str(field.key), recipe.parameters)
		if control is SpinBox: control.editable = enabled
		elif control is BaseButton: control.disabled = not enabled
		control.tooltip_text = str(field.title)


func set_parameter(key: String, value: Variant) -> void:
	if _syncing or recipe == null or not controls.has(key):
		return
	if recipe.generator_id==Generator.BUILDING:
		var candidate=recipe.parameters.duplicate(true);candidate[key]=value
		var errors=Generator.BuildingProvider.Layout.errors(recipe.structure,Generator.normalized_parameters(Generator.BUILDING,candidate))
		if not errors.is_empty():_sync_controls();_info.text=errors[0];return
	var before: Variant = recipe.parameters[key]
	if typeof(before) == typeof(value) and before == value and not (recipe.generator_id == Generator.ROCK and Generator.Rock.Surface.needs_vein_upgrade(recipe.parameters, key, value)) and not (key == "foliage_style" and Generator.LargeTreeProvider.FoliagePattern.needs_style_upgrade(recipe.parameters, int(value))): return
	history.create_action("Параметр генератора: " + key)
	history.add_do_method(_assign.bind(key, value))
	history.add_undo_method(_assign.bind(key, before))
	if recipe.generator_id == Generator.ROCK and key == "mineral_pattern" and int(value) == 2:
		history.add_do_method(_assign.bind("mineral_vein_style", 1))
		history.add_undo_method(_assign.bind("mineral_vein_style", recipe.parameters.get("mineral_vein_style", 0)))
	if recipe.generator_id == Generator.LARGE_TREE and key == "foliage_style" and int(value) == 3:
		history.add_do_method(_assign.bind("foliage_cloud_version", 2))
		history.add_undo_method(_assign.bind("foliage_cloud_version", recipe.parameters.get("foliage_cloud_version", 1)))
	if key == "bark_pattern" and bool(value):
		history.add_do_method(_assign.bind("bark_pattern_version", 2))
		history.add_undo_method(_assign.bind("bark_pattern_version", recipe.parameters.get("bark_pattern_version", 1)))
	if recipe.generator_id == Generator.LARGE_TREE and key == "foliage_style" and int(value) == 1:
		if int(recipe.parameters.get("foliage_style", 0)) == 1 and int(recipe.parameters.get("foliage_pattern_version", 1)) < 2:
			history.add_do_method(_assign.bind("foliage_geometry_detail", recipe.parameters.foliage_detail))
			history.add_undo_method(_assign.bind("foliage_geometry_detail", recipe.parameters.get("foliage_geometry_detail", 55)))
		history.add_do_method(_assign.bind("foliage_pattern_version", 2))
		history.add_undo_method(_assign.bind("foliage_pattern_version", recipe.parameters.get("foliage_pattern_version", 1)))
	history.commit_action()


func _assign(key: String, value: Variant) -> void:
	recipe.parameters[key] = value
	if recipe.generator_id in [Generator.BUILDING, Generator.CLIFF]:
		recipe.parameters=Generator.normalized_parameters(recipe.generator_id,recipe.parameters)
	_clear_preview()
	_info.text = "Параметры изменены. Соберите новый точный предпросмотр. Исходник не меняется."
	_sync_controls()

func set_tree_part_density(value: Dictionary,revision: String) -> void:
	if _syncing or recipe==null:return
	history.create_action("Листва в выбранной части")
	history.add_do_method(_assign.bind("tree_leaf_local",value));history.add_do_method(_assign.bind("tree_leaf_revision",revision))
	history.add_undo_method(_assign.bind("tree_leaf_local",recipe.parameters.tree_leaf_local.duplicate(true)))
	history.add_undo_method(_assign.bind("tree_leaf_revision",recipe.parameters.tree_leaf_revision));history.commit_action()


func set_tree_branch_edits(edits: Dictionary, revision: String) -> void:
	if _syncing or recipe == null:
		return
	history.create_action("Правка отдельной ветви")
	for key in ["tree_branch_edits", "tree_branch_revision"]:
		var value: Variant = edits if key == "tree_branch_edits" else revision
		var previous: Variant = recipe.parameters.get(key, {} if key == "tree_branch_edits" else "")
		history.add_do_method(_assign.bind(key, value))
		history.add_undo_method(_assign.bind(key, previous))
	history.commit_action()


func selected_tree_branch() -> String:
	var field: Control = controls.get("tree_branch_edits")
	return field.selected_key() if field is TreeBranchField else ""


func pick_tree_branch(camera: Camera3D, pixel: Vector2, mesh: MeshInstance3D) -> bool:
	var field: Control = controls.get("tree_branch_edits")
	if creation == null or not field is TreeBranchField or not field.select_from_view(camera, pixel, mesh, creation.source):
		return false
	RecipeTabs.show_branch(_fields)
	return true


func _sync_controls() -> void:
	if recipe == null:
		return
	var descriptors := _editing_fields()
	var changed := descriptors.size() != controls.size()
	for field in descriptors:
		if not controls.has(field.key): changed = true
	if changed: _rebuild_fields()
	_syncing = true
	for key in controls:
		if controls[key] is TreePartField or controls[key] is TreeBranchField:
			controls[key].configure(recipe.parameters,recipe.seed)
		elif controls[key] is ArtworkShelf:
			controls[key].configure(recipe.parameters)
		elif controls[key] is VectorField:
			controls[key].set_vector_value(recipe.parameters[key])
		elif controls[key] is ColorPickerButton:
			controls[key].color = recipe.parameters[key]
		elif controls[key] is CheckButton:
			controls[key].button_pressed = bool(recipe.parameters[key])
		elif controls[key] is OptionButton:
			for field in descriptors:
				if field.key == key: controls[key].select(field.values.find(recipe.parameters[key]) if field.has("values") else int(recipe.parameters[key]))
		else:
			controls[key].value = recipe.parameters[key]
	_sync_rock_fields()
	_syncing = false
	if is_instance_valid(_building_plan):_building_plan.configure(recipe.parameters,recipe.structure)


func _editing_fields() -> Array:
	var fields := Generator.editing_fields(recipe)
	if not context.has("field_keys"):return fields
	return fields.filter(func(field: Dictionary):return field.key in context.field_keys)


func undo_parameters() -> void:
	history.undo()


func redo_parameters() -> void:
	history.redo()


func discard() -> void:
	_clear_preview()
	if _baseline != null:
		recipe = _baseline.duplicate(true)
	history.clear_history()
	_sync_controls()
	_info.text = "Параметры возвращены к исходному рецепту. Предпросмотр снят."


func _clear_preview() -> void:
	var had_preview := creation != null
	creation = null
	if is_instance_valid(_save_button):
		_save_button.disabled = true
	preview_changed.emit(null, null)
	if had_preview and is_instance_valid(_info):
		_info.text = "Предпросмотр снят. Настройки черновика сохранены до смены объекта."


func prepare() -> void:
	_clear_preview()
	if recipe == null:
		return
	# Freeze from the original recipe, not from pending foliage edits.
	if recipe.structure.is_empty():
		var frozen := Generator.freeze_structure(_baseline)
		if frozen.has("error"):
			_info.text = str(frozen.error)
			return
		recipe.structure = frozen.recipe.structure.duplicate(true)
	var name := _variation_name.text.strip_edges()
	if name.is_empty():
		_info.text = "Укажите имя вариации или объекта."
		return
	var candidate := recipe.duplicate(true)
	var family := _source_id if _baseline.family_id.is_empty() else str(_baseline.family_id)
	var family_title := _source.display_name if _baseline.family_title.is_empty() else str(_baseline.family_title)
	if _save_mode.selected == 2:
		candidate.family_id = ""
		candidate.family_title = name
		candidate.variation_name = "Основной"
	else:
		candidate.family_id = family
		candidate.family_title = family_title
		candidate.variation_name = name
		var exclude := _source_id if _save_mode.selected == 1 else ""
		if Creation.variation_name_exists(family, name, exclude, recipe_directory):
			_info.text = "Такое имя в семействе уже есть. Выберите другое или обновите выбранную вариацию."
			return
	creation = Creation.new()
	creation.recipe_directory = recipe_directory
	creation.source_directory=str(context.get("source_directory",creation.source_directory))
	creation.prefab_directory=str(context.get("prefab_directory",creation.prefab_directory))
	creation.asset_changed.connect(func(id: String): assets_changed.emit(id))
	var title := name if _save_mode.selected == 2 else family_title + " · " + name
	if not creation.prepare_recipe(candidate, title, _source_id if _save_mode.selected == 1 else ""):
		_info.text = creation.error
		creation = null
		return
	_save_button.disabled = context.is_empty() or not context.has("undo")
	_info.text = "Точный предпросмотр готов. Камера доступна.\n" + ("Обновление заменит эту вариацию и все её экземпляры. Ручные изменения защищены проверкой." if _save_mode.selected == 1 else "Будет отдельная модель рядом с исходником; карточка семейства останется одна." if _save_mode.selected == 0 else "Будет новый самостоятельный объект с отдельной карточкой.")
	preview_changed.emit(creation.packed, creation.source)


func save_variant() -> bool:
	if creation == null:
		_info.text = "Сначала соберите точный предпросмотр текущих параметров. Ничего не сохранено."
		return false
	if context.is_empty() or not context.has("undo"):
		_info.text = "Нет контекста сохранения вариации. Ничего не сохранено."
		return false
	creation.world_size = float(context.world_size)
	if _save_mode.selected == 1:
		if not creation.update_variation(_source_id, context):
			_info.text = creation.error
			return false
		_clear_preview()
		_info.text = "Выбранная вариация обновлена. Scene Undo/Redo восстанавливает геометрию и рецепт."
		return true
	var offset := Vector3(float(_source.size_blocks.x + 1) * creation.world_size, 0, 0)
	var prop: EmberVoxelProp = creation.commit(context.root, context.parent, context.undo, context.position + offset)
	if prop == null:
		_info.text = creation.error
		return false
	if context.get("transform") is Transform3D:
		prop.basis = context.transform.basis
	variant_created.emit(prop)
	_clear_preview()
	_info.text = "Сохранён отдельный вариант: " + prop.model_id
	return true


func _save_mode_changed(_index: int) -> void:
	_clear_preview()
	if _baseline == null:
		return
	if _save_mode.selected == 1:
		_variation_name.text = _baseline.variation_name
		_save_button.text = "Обновить вариацию · все экземпляры"
		_info.text = "Обновление меняет только выбранную вариацию и все её экземпляры. Остальные вариации не изменятся."
	else:
		_variation_name.text = "Новая вариация" if _save_mode.selected == 0 else _source.display_name + " · копия"
		_save_button.text = "Сохранить вариацию и поставить" if _save_mode.selected == 0 else "Сохранить отдельный объект"


func close_source() -> void:
	_clear_preview()
	history.clear_history()
	recipe = null
	_baseline = null
	context = {}
