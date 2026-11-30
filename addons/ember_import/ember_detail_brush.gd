@tool
extends "res://addons/ember_import/ember_voxel_object_brush.gd"
## Density authoring uses the existing pointer/camera/one-stroke input controller.
const Patch = preload("res://scripts/ember_grass_patch.gd")
const Detail = preload("res://scripts/ember_detail_scatter.gd")
const PatternBake = preload("res://scripts/ember_detail_pattern_bake.gd")
const Cover = preload("res://scripts/ember_flowered_grass.gd")
const LeafCover = preload("res://scripts/ember_ground_leaf_cover.gd")
const GrassProfile = preload("res://scripts/ember_grass_profile.gd")
const ObjectMoss = preload("res://scripts/ember_object_moss.gd")
const SurfaceCover := preload("res://scripts/ember_surface_cover.gd")
const MeshMossTarget = preload("res://scripts/ember_mesh_moss_target.gd")
const MOSS_KIND := -1
const BASE_CHOICES := ["Трава", "Камушки на песке", "Цветы и злаки", "Ковёр листьев", "Мох", "Мокрая поверхность", "Лёд", "Огонь", "Магическая кристаллизация", "Тлеющая земля", "Тлеющий грунт", "Снег"]
var _grass_profile_fields: Dictionary = {}
var _grass_profile_panel: VBoxContainer
var _grass_profile_status: Label
var cover_pattern: EmberCompactTerrainPattern
var _cover_window: Window
var _cover_dialog
var _cover_button: Button
var _cover_group: VBoxContainer
var radius_m := 0.65
var density_per_m2 := 60.0
var detail_kind := 0
var pattern_preset: Resource
var pattern_variant := -1
var _pattern_ready := false
var _pattern_count := 0
var _selection_epoch := 0
var _variant_group: VBoxContainer
var size_value := 1.0
var jitter := 0.8
var variation := 0.25
var yaw_range := 180.0
var seed_value := 7
var erase := false
var panel: VBoxContainer
var controls: Dictionary = {}
var _map: EmberMapLoader
var _native_cover_only := false
var _before: Dictionary = {}
var _drafts: Dictionary = {}
var _moss_drafts: Dictionary = {}
var _moss_hit: Dictionary = {}
var _moss_ray := Vector3.FORWARD
var _cover_mesh_panel: VBoxContainer
var _cover_mesh_title: Label
var _cover_mesh_dimensions: VBoxContainer
var _cover_mesh_height: SpinBox
var _cover_mesh_width: SpinBox
var _cover_mesh_density: SpinBox
var _cover_mesh_preset_status: Label
var _cover_mesh_detail_preview := Vector3.ZERO
var _cover_mesh_history := UndoRedo.new()
var _snow_panel: VBoxContainer
var _snow_depth: SpinBox
var _snow_grain: SpinBox
var _snow_preview := Vector2.ZERO
var _snow_history := UndoRedo.new()
var _snow_status: Label
var _created: Array[Node] = []
var _status: Label
var _target_hint: Label
var _patch_lookup: Dictionary = {}

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_cover_mesh_history): _cover_mesh_history.free()
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_snow_history): _snow_history.free()

func build_panel() -> VBoxContainer:
	if panel != null: return panel
	panel = VBoxContainer.new(); panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var quick := HFlowContainer.new()
	panel.add_child(quick)
	var choice := OptionButton.new()
	for caption in BASE_CHOICES: choice.add_item(caption)
	quick.add_child(choice); controls.kind = choice
	choice.item_selected.connect(select_kind)
	var eraser := Button.new(); eraser.toggle_mode = true; eraser.text = "Ластик · выбранные детали"
	quick.add_child(eraser); controls.erase = eraser
	eraser.tooltip_text = "Стирает выбранный вид покрытия или растения. Ctrl+Z возвращает стёртый мазок."
	eraser.toggled.connect(func(value): cancel_stroke(); erase = value)
	_target_hint = Label.new()
	_target_hint.hide()
	panel.add_child(_target_hint)
	var hint := Label.new(); hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "ЛКМ · рисовать    Ctrl+Z · отменить мазок    Ctrl+S · сохранить    Esc · закрыть"
	panel.add_child(hint)
	_cover_group=VBoxContainer.new();panel.add_child(_cover_group);_cover_group.hide()
	var cover_label:=Label.new();cover_label.text="Вид растения";_cover_group.add_child(cover_label)
	var cover_choice:=OptionButton.new();_cover_group.add_child(cover_choice);controls.cover=cover_choice
	for entry in Cover.SETS:cover_choice.add_item(entry[0])
	cover_choice.item_selected.connect(select_cover)
	_cover_button = Button.new(); _cover_button.text = "Рисунок растения…"; _cover_button.hide(); panel.add_child(_cover_button)
	_cover_button.pressed.connect(_edit_cover)
	var refresh := Button.new(); refresh.text = "Обновить библиотеку"; panel.add_child(refresh)
	refresh.tooltip_text = "Сначала сохраните источник в Surface Canvas. Эта кнопка перечитает сохранённые наборы и обновит их экземпляры."
	refresh.pressed.connect(func(): refresh_patterns(true)); controls.refresh = refresh
	_variant_group = VBoxContainer.new(); panel.add_child(_variant_group); _variant_group.hide()
	var variant_label := Label.new(); variant_label.text = "Варианты набора"; _variant_group.add_child(variant_label)
	var variants := OptionButton.new(); _variant_group.add_child(variants); controls.variant = variants
	variants.item_selected.connect(func(index): cancel_stroke(); pattern_variant = index - 1)
	for spec in [["Радиус мазка · м","radius_m",0.15,4.0,0.05],["Плотность · на м²","density_per_m2",0.0,200.0,1.0],["Размер объектов · ×","size_value",0.2,4.0,0.05],["Разброс положения","jitter",0.0,1.0,0.05],["Вариация размера","variation",0.0,0.75,0.05],["Разброс поворота · °","yaw_range",0.0,180.0,5.0],["Вариант · seed","seed_value",0,1000000,1]]:
		var key: String = spec[1]
		var field_parent: Container = panel
		if key in ["radius_m", "density_per_m2"]:
			field_parent = HBoxContainer.new()
			quick.add_child(field_parent)
		var label := Label.new(); label.text = spec[0]; field_parent.add_child(label)
		var number := SpinBox.new(); number.min_value = spec[2]; number.max_value = spec[3]; number.step = spec[4]; number.value = get(key); field_parent.add_child(number)
		controls[key] = number
		controls[key + "_label"] = label
		if key == "size_value": number.tooltip_text = "1 — исходный размер, 2 — вдвое больше. Увеличьте для высокой камеры; площадь мазка задаётся отдельно."
		if key == "radius_m": number.tooltip_text = "Радиус области, в которой кисть размещает детали. Размер самих деталей задаётся ниже."
		number.value_changed.connect(func(value):
			cancel_stroke()
			var setting:float=value*2.0 if key=="density_per_m2" and detail_kind==SurfaceCover.SNOW else value
			set(key, int(setting) if key=="seed_value" else setting)
			spacing_blocks=maxf(0.05,radius_m*0.3))
	_add_grass_profile_panel()
	_add_cover_mesh_preset_panel()
	_add_snow_panel()
	_status = Label.new(); _status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; panel.add_child(_status)
	refresh_patterns()
	return panel


func _add_snow_panel() -> void:
	_snow_panel = VBoxContainer.new()
	panel.add_child(_snow_panel)
	_snow_panel.hide()
	var title := Label.new();title.text="Снег · общий пресет";_snow_panel.add_child(title)
	_snow_depth = _cover_mesh_field(_snow_panel,"Толщина при 100% · см",Vector2(1,60),1)
	_snow_grain = _cover_mesh_field(_snow_panel,"Размер присыпки · см",Vector2(0.5,6),0.1)
	var hint := Label.new();hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	hint.text="Низкая насыщенность — редкая присыпка, высокая — плотный снег. Толщина и зерно общие для снежного покрова."
	_snow_panel.add_child(hint)
	for spec in [["Предпросмотр",_preview_snow],["Отменить",_snow_history.undo],["Повторить",_snow_history.redo],["Сохранить общий пресет",_save_snow],["Сбросить несохранённое",_reset_snow]]:
		var button:=Button.new();button.text=spec[0];button.pressed.connect(spec[1]);_snow_panel.add_child(button)
	_snow_status=Label.new();_snow_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;_snow_panel.add_child(_snow_status)
	_show_snow()


func _show_snow() -> void:
	if not is_instance_valid(_snow_depth):return
	_snow_depth.set_value_no_signal((_snow_preview.x if _snow_preview.x>0 else SurfaceCover.Snow.cover_depth_m)*100.0)
	_snow_grain.set_value_no_signal((_snow_preview.y if _snow_preview.y>0 else SurfaceCover.Snow.cover_grain_m)*100.0)


func _apply_snow_preview(settings: Vector2) -> void:
	_snow_preview=settings
	SurfaceCover.preview_snow(settings)
	_show_snow()


func _preview_snow() -> void:
	var settings:=Vector2(_snow_depth.value,_snow_grain.value)/100.0
	if settings==_snow_preview:return
	_snow_history.create_action("Предпросмотр снега")
	_snow_history.add_do_method(_apply_snow_preview.bind(settings))
	_snow_history.add_undo_method(_apply_snow_preview.bind(_snow_preview))
	_snow_history.commit_action()
	_snow_status.text="Предпросмотр. Сохрани общий пресет для проекта."


func _reset_snow() -> void:
	_apply_snow_preview(Vector2.ZERO)
	if is_instance_valid(_snow_history):_snow_history.clear_history()
	if is_instance_valid(_snow_status):_snow_status.text=""


func _save_snow(path := "res://content/terrain_materials/snow_powder.tres") -> void:
	var draft:=SurfaceCover.Snow.duplicate() as EmberCompactTerrainPattern
	draft.cover_depth_m=_snow_depth.value/100.0;draft.cover_grain_m=_snow_grain.value/100.0
	if not draft.validation_errors().is_empty():_snow_status.text="Проверь параметры снега.";return
	var error:=ResourceSaver.save(draft,path)
	if error!=OK:_snow_status.text=error_string(error);return
	SurfaceCover.Snow.set("cover_depth_m",draft.cover_depth_m)
	SurfaceCover.Snow.set("cover_grain_m",draft.cover_grain_m)
	_reset_snow()
	_snow_status.text="Общий пресет снега сохранён."

func _add_cover_mesh_preset_panel() -> void:
	_cover_mesh_panel = VBoxContainer.new()
	panel.add_child(_cover_mesh_panel)
	_cover_mesh_panel.hide()
	_cover_mesh_title = Label.new()
	_cover_mesh_panel.add_child(_cover_mesh_title)
	_cover_mesh_dimensions = VBoxContainer.new()
	_cover_mesh_panel.add_child(_cover_mesh_dimensions)
	_cover_mesh_height = _cover_mesh_field(_cover_mesh_dimensions, "Высота побегов ×", EmberCompactTerrainPattern.DETAIL_SCALE_RANGE, 0.05)
	_cover_mesh_width = _cover_mesh_field(_cover_mesh_dimensions, "Ширина побегов ×", EmberCompactTerrainPattern.DETAIL_SCALE_RANGE, 0.05)
	_cover_mesh_density = _cover_mesh_field(_cover_mesh_panel, "Плотность объёмных деталей · %", EmberCompactTerrainPattern.DETAIL_DENSITY_RANGE * 100.0, 1.0)
	_cover_mesh_preset_button("Предпросмотр", _preview_cover_mesh_preset)
	var history := HBoxContainer.new()
	_cover_mesh_panel.add_child(history)
	for entry in [["Отменить", _cover_mesh_history.undo], ["Повторить", _cover_mesh_history.redo]]:
		var button := Button.new()
		button.text = entry[0]
		history.add_child(button)
		button.pressed.connect(entry[1])
	_cover_mesh_preset_button("Сохранить общий пресет", _save_cover_mesh_preset)
	_cover_mesh_preset_button("Сбросить несохранённое", _reset_cover_mesh_preview)
	_cover_mesh_preset_status = Label.new()
	_cover_mesh_preset_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cover_mesh_panel.add_child(_cover_mesh_preset_status)
	_show_cover_mesh_preset()


func _cover_mesh_field(parent: Control, caption: String, limits: Vector2, step: float) -> SpinBox:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var field := SpinBox.new()
	field.min_value = limits.x
	field.max_value = limits.y
	field.step = step
	row.add_child(field)
	return field


func _cover_mesh_preset_button(caption: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	_cover_mesh_panel.add_child(button)
	button.pressed.connect(callback)


func _show_cover_mesh_preset() -> void:
	if not is_instance_valid(_cover_mesh_height): return
	var leaves := detail_kind == LeafCover.KIND
	var saved := Vector3(1.0, 1.0, LeafCover.preset.detail_density) if leaves else ObjectMoss.saved_detail()
	var detail := _cover_mesh_detail_preview if _cover_mesh_detail_preview.x > 0.0 else saved
	_cover_mesh_title.text = "Материалы и меши · Ковёр листьев" if leaves else "Материалы и меши · Мох"
	_cover_mesh_dimensions.visible = not leaves
	_cover_mesh_height.set_value_no_signal(detail.x)
	_cover_mesh_width.set_value_no_signal(detail.y)
	_cover_mesh_density.set_value_no_signal(detail.z * 100.0)


func _preview_cover_mesh_preset() -> void:
	var detail := Vector3(_cover_mesh_height.value, _cover_mesh_width.value, _cover_mesh_density.value / 100.0)
	if detail == _cover_mesh_detail_preview: return
	_cover_mesh_history.create_action("Предпросмотр деталей покрытия")
	_cover_mesh_history.add_do_method(_apply_cover_mesh_preview.bind(detail))
	_cover_mesh_history.add_undo_method(_apply_cover_mesh_preview.bind(_cover_mesh_detail_preview))
	_cover_mesh_history.commit_action()


func _apply_cover_mesh_preview(detail: Vector3) -> void:
	_cover_mesh_detail_preview = detail
	_show_cover_mesh_preset()
	if is_inside_tree():
		if detail_kind == LeafCover.KIND:
			get_tree().call_group(LeafCover.PAINTED_GROUP, &"preview_leaf_details", detail)
		else:
			get_tree().call_group(ObjectMoss.PAINTED_GROUP, &"preview_moss_details", detail)
	if is_instance_valid(_cover_mesh_preset_status):
		_cover_mesh_preset_status.text = "Предпросмотр. Сохрани пресет, чтобы применить настройки в проекте." if detail.x > 0.0 else ""


func _reset_cover_mesh_preview() -> void:
	if _cover_mesh_detail_preview.x > 0.0: _apply_cover_mesh_preview(Vector3.ZERO)
	if is_instance_valid(_cover_mesh_history): _cover_mesh_history.clear_history()
	_show_cover_mesh_preset()


func _save_cover_mesh_preset(path := "") -> void:
	# The material editor can save artwork while the detail panel is open.
	var leaves := detail_kind == LeafCover.KIND
	var preset_path := LeafCover.PRESET_PATH if leaves else ObjectMoss.PRESET_PATH
	var draft: EmberCompactTerrainPattern
	if path.is_empty() or path == preset_path:
		path = preset_path
		draft = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as EmberCompactTerrainPattern
	else:
		var preset: EmberCompactTerrainPattern = LeafCover.preset if leaves else ObjectMoss.preset
		draft = preset.duplicate() as EmberCompactTerrainPattern
	if draft == null:
		_cover_mesh_preset_status.text = "Не удалось прочитать общий пресет покрытия."
		return
	draft.detail_height = _cover_mesh_height.value
	draft.detail_width = _cover_mesh_width.value
	draft.detail_density = _cover_mesh_density.value / 100.0
	if not draft.validation_errors().is_empty():
		_cover_mesh_preset_status.text = "Проверь настройки пресета."
		return
	var error := ResourceSaver.save(draft, path)
	if error != OK:
		_cover_mesh_preset_status.text = "Не удалось сохранить пресет: " + error_string(error)
		return
	if leaves: LeafCover.preset = draft
	else: ObjectMoss.preset = draft
	_apply_cover_mesh_preview(Vector3.ZERO)
	_cover_mesh_history.clear_history()
	_cover_mesh_preset_status.text = "Общий пресет сохранён."

func _add_grass_profile_panel() -> void:
	_grass_profile_panel = VBoxContainer.new()
	panel.add_child(_grass_profile_panel)
	var title := Label.new()
	title.text = "Общий пресет обычной травы"
	_grass_profile_panel.add_child(title)
	var labels := {
		"grass_amount": "Общая плотность · %", "grass_width": "Ширина травы ×",
		"grass_height": "Высота травы ×", "camera_distance": "Камера сравнения · м",
		"camera_fov": "Поле зрения · °", "camera_polar": "Угол камеры · °",
	}
	for key: String in labels:
		var row := HBoxContainer.new()
		_grass_profile_panel.add_child(row)
		var label := Label.new()
		label.text = labels[key]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var field := SpinBox.new()
		field.min_value = GrassProfile.FIELDS[key][0]
		field.max_value = GrassProfile.FIELDS[key][1]
		field.step = GrassProfile.FIELDS[key][2]
		row.add_child(field)
		_grass_profile_fields[key] = field
	_show_grass_profile(GrassProfile.settings())
	var import_button := Button.new()
	import_button.text = "Загрузить срез стресс-теста…"
	_grass_profile_panel.add_child(import_button)
	import_button.pressed.connect(_open_grass_profile_snapshot)
	var save_button := Button.new()
	save_button.text = "Сохранить общий пресет"
	_grass_profile_panel.add_child(save_button)
	save_button.pressed.connect(_save_grass_profile)
	_grass_profile_status = Label.new()
	_grass_profile_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_grass_profile_panel.add_child(_grass_profile_status)


func _show_grass_profile(settings: Dictionary) -> void:
	for key: String in settings:
		_grass_profile_fields[key].set_value_no_signal(settings[key])


func _open_grass_profile_snapshot() -> void:
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.filters = PackedStringArray(["*.json ; Срез стресс-теста"])
	panel.add_child(dialog)
	dialog.canceled.connect(dialog.queue_free)
	dialog.file_selected.connect(func(path: String):
		var values := GrassProfile.read_settings(path)
		if values.size() == GrassProfile.FIELDS.size():
			_show_grass_profile(values)
			_grass_profile_status.text = "Срез загружен. Сохрани его, чтобы применить в проекте."
		else:
			_grass_profile_status.text = "В срезе отсутствуют настройки травы или камеры."
		dialog.queue_free())
	dialog.popup_centered_ratio(0.7)


func _save_grass_profile() -> void:
	var settings := {}
	for key: String in _grass_profile_fields:
		settings[key] = _grass_profile_fields[key].value
	var error := GrassProfile.save_settings(settings)
	if error != OK:
		_grass_profile_status.text = "Не удалось сохранить пресет: " + error_string(error)
		return
	cancel_stroke()
	get_tree().call_group(&"ember_grass_patches", &"refresh_grass_profile")
	_grass_profile_status.text = "Общий пресет сохранён."


func refresh_patterns(reload_saved := false) -> void:
	cancel_stroke()
	var choice: OptionButton = controls.kind
	var selected := pattern_preset.resource_path if pattern_preset != null else ""
	choice.clear()
	for caption in BASE_CHOICES: choice.add_item(caption)
	var selected_index := 3 if detail_kind == LeafCover.KIND else 2 if detail_kind == 3 else detail_kind if detail_kind < 2 else 0
	if detail_kind == MOSS_KIND: selected_index = 4
	if SurfaceCover.is_elemental(detail_kind): selected_index = detail_kind - 1
	for entry in PatternBake.choices(reload_saved):
		var suffix := "форма" if entry.variant_count == 1 else "формы" if entry.variant_count in [2,3,4] else "форм"
		choice.add_item(entry.name + " · %d %s" % [entry.variant_count,suffix])
		var index := choice.item_count - 1
		choice.set_item_metadata(index,entry.path)
		choice.set_item_disabled(index,not entry.supported)
		choice.set_item_tooltip(index,entry.path if entry.supported else entry.reason)
		if entry.path == selected and entry.supported: selected_index = index
	choice.select(selected_index)
	_update_native_choices()
	if detail_kind == 2: select_kind(selected_index,false)

func choose_kind(index: int) -> void:
	var choice: OptionButton = controls.kind
	if index < 0 or index >= choice.item_count or choice.is_item_disabled(index): return
	choice.select(index)
	select_kind(index)


func _update_native_choices() -> void:
	var choice: OptionButton = controls.kind
	for index in choice.item_count:
		if index >= 3 and index < BASE_CHOICES.size(): continue
		if index < 3:
			choice.set_item_disabled(index, _native_cover_only)
		elif _native_cover_only:
			choice.set_item_disabled(index, true)
		if _native_cover_only:
			choice.set_item_tooltip(index, "Трава — «Земля и трава». Расстановка — «Ассеты».")
		elif index < 3:
			choice.set_item_tooltip(index, "")


func select_kind(index: int, reset_density := true) -> void:
	if _native_cover_only and (index < 3 or index >= BASE_CHOICES.size()): return
	_target_hint.visible = _native_cover_only
	_target_hint.text = "Поверхность · земля" if index == 3 else "Поверхность · земля и объекты"
	if detail_kind == SurfaceCover.SNOW: _reset_snow()
	_snow_panel.visible = index == SurfaceCover.SNOW-1
	if _snow_panel.visible: _show_snow()
	_grass_profile_panel.visible = index == 0
	cancel_stroke(); _selection_epoch += 1; _pattern_ready = false
	var epoch := _selection_epoch
	pattern_preset = null; pattern_variant = -1
	var leaves := index == 3
	var moss := index == 4
	var elemental := SurfaceCover.is_elemental(index + 1)
	var surface := moss or elemental
	var was_moss := detail_kind == MOSS_KIND
	if (detail_kind == LeafCover.KIND and not leaves) or (was_moss and not moss):
		_reset_cover_mesh_preview()
	_cover_mesh_panel.visible = moss or leaves
	controls.refresh.visible = not surface and not leaves
	controls.erase.text = "Ластик · мох" if moss else "Ластик · выбранное покрытие" if elemental else "Ластик · выбранные цветы" if index == 2 else "Ластик · выбранные детали"
	_variant_group.visible = index >= BASE_CHOICES.size()
	_cover_button.visible = index == 2
	_cover_group.visible = index == 2
	for key in ["jitter", "variation", "yaw_range"]:
		controls[key].visible = not leaves and not surface
		controls[key + "_label"].visible = not leaves and not surface
	for key in ["size_value", "seed_value"]:
		controls[key].visible = not surface
		controls[key + "_label"].visible = not surface
	var snow := index==SurfaceCover.SNOW-1
	controls.density_per_m2_label.text = "Насыщенность снега · %" if snow else "Сила кисти · 0–200" if surface else "Плотность покрытия" if leaves else "Плотность · на м²"
	controls.density_per_m2.set_block_signals(true)
	controls.density_per_m2.max_value=100.0 if snow else 200.0
	controls.density_per_m2.set_block_signals(false)
	controls.density_per_m2.tooltip_text="Редкая присыпка → плотный покров. Одинаково для земли, камней и деревьев; толщина задаётся общим пресетом ниже." if snow else ""
	controls.size_value_label.text = "Размер листьев · ×" if leaves else "Размер объектов · ×"
	if index < BASE_CHOICES.size():
		if surface:
			detail_kind = MOSS_KIND if moss else index + 1
			if moss: _show_cover_mesh_preset()
			if reset_density: density_per_m2 = 200.0
			controls.density_per_m2.set_value_no_signal(density_per_m2*0.5 if snow else density_per_m2)
			_status.text = "Рисуй по поверхности. Покрытие применяется при отпускании ЛКМ."
			return
		detail_kind = LeafCover.KIND if leaves else 3 if index == 2 else index
		if leaves: _show_cover_mesh_preset()
		if detail_kind == 3 and cover_pattern == null: cover_pattern = load(Cover.PATTERN_PATH)
		if reset_density: density_per_m2 = 150.0 if leaves else 10.0 if detail_kind == 3 else 60.0 if index == 0 else 9.0
		controls.density_per_m2.set_value_no_signal(density_per_m2)
		_status.text = "Рисуй по земле. Ластик убирает листья; Ctrl+S сохраняет мазки." if leaves else ""
		return
	detail_kind = 2
	controls.variant.disabled = true
	var path: String = controls.kind.get_item_metadata(index)
	pattern_preset = load(path)
	_status.text = "Подготовка трёх обликов набора…"
	var prepared: Dictionary = await PatternBake.prepare(pattern_preset,self)
	if epoch != _selection_epoch: return
	if prepared.has("error"):
		_status.text = prepared.error; return
	_pattern_count = prepared.variants.size()
	_variant_group.visible = _pattern_count > 1
	var variants: OptionButton = controls.variant; variants.clear()
	variants.add_item("Смешивать все %d" % _pattern_count)
	for i in _pattern_count: variants.add_item("Вариант %d" % (i+1))
	variants.select(0); pattern_variant = -1; variants.disabled = false
	_pattern_ready = true
	if reset_density: density_per_m2 = 9.0
	controls.density_per_m2.set_value_no_signal(density_per_m2)
	_status.text = "Набор готов · %d форм, три облика" % _pattern_count

func select_cover(index: int) -> void:
	cancel_stroke()
	if _cover_dialog != null and _cover_dialog.is_dirty():
		for i in Cover.SETS.size():
			if cover_pattern.resource_path==Cover.SETS[i][1]:controls.cover.select(i)
		_status.text="Сначала сохраните или отмените рисунок открытого набора.";return
	if _cover_dialog != null: _cover_dialog.cancel_edit()
	cover_pattern=load(Cover.SETS[index][1]);controls.cover.select(index)

func activate_details(scene: Node3D, map: EmberMapLoader, undo: Object) -> bool:
	deactivate()
	if scene == null or map == null or undo == null or map.get_node_or_null("Props") == null: return false
	_scene = scene; _map = map; _parent = map.get_node("Props"); _undo = undo; _tile_size = map.imported_tile_size
	if is_instance_valid(map.authored_terrain3d) != _native_cover_only:
		_native_cover_only = is_instance_valid(map.authored_terrain3d)
		if not controls.is_empty():
			refresh_patterns()
			choose_kind(3 if _native_cover_only and controls.kind.is_item_disabled(controls.kind.selected) else controls.kind.selected)
	model_id = "details"; spacing_blocks = maxf(0.05, radius_m * 0.3)
	_preview = Node3D.new(); scene.add_child(_preview, false, Node.INTERNAL_MODE_BACK)
	_hover = _make_ghost(); _preview.add_child(_hover); _hover.hide()
	_stroke = Node3D.new(); _preview.add_child(_stroke)
	active = true; changed.emit(); return true

func deactivate() -> void:
	_reset_snow()
	_reset_cover_mesh_preview()
	_moss_hit.clear()
	super.deactivate()

func _is_surface_brush() -> bool:
	return detail_kind == MOSS_KIND or SurfaceCover.is_elemental(detail_kind)


func transform_at(point: Vector3) -> Transform3D:
	if _is_surface_brush() and not _moss_hit.is_empty():
		var normal: Vector3 = _moss_hit.normal
		var basis := Basis(Quaternion(Vector3.UP, normal))
		return Transform3D(basis.scaled_local(Vector3(radius_m * _tile_size, 1, radius_m * _tile_size)), point + normal * 0.025)
	return Transform3D(Basis.IDENTITY.scaled(Vector3(radius_m * _tile_size, 1, radius_m * _tile_size)), point + Vector3.UP * 0.04)

func pick(camera: Camera3D, position: Vector2) -> Dictionary:
	if _is_surface_brush() and is_instance_valid(camera) and camera.is_inside_tree():
		_moss_ray = camera.project_ray_normal(position)
	return super.pick(camera, position)

func _project_surface(point: Vector3) -> Dictionary:
	if _is_surface_brush():
		return _ray(point - _moss_ray * _tile_size, point + _moss_ray * _tile_size)
	return super._project_surface(point)

func _ray(first: Vector3, last: Vector3) -> Dictionary:
	if not _is_surface_brush():
		if _native_cover_only:
			return _native_ground_hit(first, last)
		return super._ray(first, last)
	_moss_hit = _pick_moss_surface(first, last)
	return _moss_hit


func _pick_moss_surface(first: Vector3, last: Vector3, candidates: Variant = null) -> Dictionary:
	var world := _scene.get_world_3d()
	if world == null: return {}
	var physical := world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(first, last, 1))
	var node := physical.get("collider") as Node
	var terrain: Node = _map._visual_surface_projection
	var result := _native_ground_hit(first, last, candidates != null) if _native_cover_only else {}
	if terrain is EmberTerrainPilotProjection:
		var ground: Dictionary = terrain.pick_ground_top(first, last, true)
		if not ground.is_empty():
			var normal: Vector3 = (terrain.global_basis.inverse().transposed() * Vector3(ground.normal)).normalized()
			result = {"position": ground.world, "normal": normal}
	elif is_instance_valid(terrain) and node != null and (terrain.is_ancestor_of(node) or node == terrain or node == _map.get_node_or_null("Terrain/Collision")):
		result = physical
	while node != null and node != _map:
		if detail_kind == MOSS_KIND and node is EmberVoxelProp:
			if _map.is_ancestor_of(node) and node.moss_paint_bounds().has_volume():
				var surface: Dictionary = node.moss_surface_hit(first, last, physical)
				if not surface.is_empty() and (result.is_empty() or first.distance_squared_to(surface.position) < first.distance_squared_to(result.position)):
					surface.target = node
					result = surface
			break
		node = node.get_parent()
	var closest := first.distance_squared_to(result.position) if not result.is_empty() else first.distance_squared_to(last)
	var visuals: Array[MeshInstance3D] = candidates if candidates != null else _moss_meshes(RenderingServer.instances_cull_ray(first, last, world.scenario))
	for visual in visuals:
		var inverse := visual.global_transform.affine_inverse()
		var local_first := inverse * first
		var local_last := inverse * last
		if visual.get_aabb().grow(0.001).intersects_segment(local_first, local_last) == null: continue
		var triangles := visual.mesh.generate_triangle_mesh()
		if triangles == null: continue
		var local_hit := triangles.intersect_segment(local_first, local_last)
		if local_hit.is_empty(): continue
		var point := visual.to_global(local_hit.position)
		var distance := first.distance_squared_to(point)
		if distance >= closest: continue
		var normal := (visual.global_basis.inverse().transposed() * Vector3(local_hit.normal)).normalized()
		if normal.dot(last - first) > 0.0: normal = -normal
		result = {"position": point, "normal": normal, "target": visual}
		closest = distance
	return result


func _native_ground_hit(first: Vector3, last: Vector3, short_sample := false) -> Dictionary:
	var terrain := _map.authored_terrain3d as Terrain3D
	if not is_instance_valid(terrain) or terrain.data == null: return {}
	var point := Vector3.INF
	var ray := last - first
	if short_sample or absf(ray.x) + absf(ray.z) < 0.0001:
		# Footprint rays only span the brush. Find the crossing inside that
		# segment with bounded height samples instead of a camera-distance pick.
		var near_height := terrain.data.get_surface_height(first)
		var far_height := terrain.data.get_surface_height(last)
		if is_finite(near_height) and is_finite(far_height) and first.y >= near_height and last.y <= far_height:
			var high := first
			var low := last
			for step in 9:
				var middle := (high + low) * 0.5
				var height := terrain.data.get_surface_height(middle)
				if is_finite(height) and middle.y <= height: low = middle
				else: high = middle
			point = low
			point.y = terrain.data.get_surface_height(point)
	else:
		point = terrain_intersection(terrain, first, ray.normalized(), ray.length())
	if not point.is_finite(): return {}
	var normal := terrain.data.get_normal(point)
	return {"position": point, "normal": normal if normal.is_finite() else Vector3.UP}


func _moss_meshes(ids: PackedInt64Array) -> Array[MeshInstance3D]:
	var visuals: Array[MeshInstance3D] = []
	for id in ids:
		var visual := instance_from_id(id) as MeshInstance3D
		if is_instance_valid(visual) and visual.mesh != null and visual.is_visible_in_tree() and _moss_owner(visual) != null:
			visuals.append(visual)
	return visuals


func _moss_owner(visual: MeshInstance3D) -> Node3D:
	if visual.owner == null or not _map.is_ancestor_of(visual):
		return null
	var anchor: Node3D
	var node: Node = visual
	while node != null and node != _map:
		if detail_kind == MOSS_KIND and node is EmberVoxelProp:
			# Keep the existing object/skin path, including picking only the bark.
			var bounds: AABB = node.moss_paint_bounds()
			if bounds.has_volume() or node._has_bark(visual): return null
		if anchor == null and node is Node3D and node.owner == _scene:
			anchor = node
		node = node.get_parent()
	return anchor


func _stroke_missed() -> void:
	if _is_surface_brush():
		_last_point = Vector3.INF
	else:
		super._stroke_missed()

func _make_ghost() -> Node3D:
	var mesh := CylinderMesh.new(); mesh.top_radius = 1; mesh.bottom_radius = 1; mesh.height = 0.04; mesh.radial_segments = 48
	var material := StandardMaterial3D.new(); material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; material.albedo_color = Color(0.2, 0.85, 0.8, 0.28)
	var visual := MeshInstance3D.new(); visual.mesh = mesh; visual.material_override = material; visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return visual

func _snapshot(patch: Node) -> Dictionary:
	return {"cells":patch.density_cells.duplicate(),"size":patch.tuft_size,"seed":patch.scatter_seed,"jitter":patch.detail_jitter,"variation":patch.detail_variation,"yaw":patch.detail_yaw}

func _index_patches() -> void:
	_patch_lookup.clear()
	var kind := ObjectMoss.GROUND_KIND if detail_kind == MOSS_KIND else detail_kind
	var frame: Transform3D = _parent.global_transform.affine_inverse() * _map.global_transform
	for node in _parent.get_children():
		if node.get_script() != Patch or not node.painted_only or node.detail_kind != kind: continue
		if detail_kind == 3:
			var wanted: String = cover_pattern.resource_path if cover_pattern != null else Cover.PATTERN_PATH
			var actual: String = node.cover_pattern.resource_path if node.cover_pattern != null else Cover.PATTERN_PATH
			if wanted != actual: continue
		if detail_kind == 2 and (node.detail_preset != pattern_preset or node.detail_mixed != (pattern_variant < 0)): continue
		var origin: Vector3 = frame.affine_inverse() * node.position / (_tile_size * Detail.PATCH_M)
		var address := Vector2i(roundi(origin.x),roundi(origin.z))
		var expected: Transform3D = frame * Transform3D(Basis.IDENTITY,Vector3(address.x,0,address.y)*Detail.PATCH_M*_tile_size)
		if not node.transform.is_equal_approx(expected): continue
		_patch_lookup[Vector3i(address.x,address.y,node.detail_variant if detail_kind == 2 else 0)] = node

func _patch(address: Vector2i, variant := 0) -> Node3D:
	var kind := ObjectMoss.GROUND_KIND if detail_kind == MOSS_KIND else detail_kind
	var key := "Detail%s_%d_%d" % ["Grass" if detail_kind == 0 else "Flowers" if detail_kind == 3 else "Pebbles", address.x, address.y]
	if detail_kind == LeafCover.KIND: key = "GroundLeaves_%d_%d" % [address.x, address.y]
	if kind == ObjectMoss.GROUND_KIND: key = "GroundMoss_%d_%d" % [address.x, address.y]
	if SurfaceCover.is_elemental(kind): key = "GroundCover%d_%d_%d" % [kind, address.x, address.y]
	if detail_kind == 3 and cover_pattern != null and cover_pattern.resource_path != Cover.PATTERN_PATH:
		key="DetailFlowers_%s_%d_%d" % [cover_pattern.resource_path.sha256_text().substr(0,10),address.x,address.y]
	if detail_kind == 2:
		key = "DetailPattern_%s_%s%d_%d_%d" % [pattern_preset.geometry.model_id,"Mix" if pattern_variant < 0 else "One",variant,address.x,address.y]
	var slot := Vector3i(address.x,address.y,variant if detail_kind == 2 else 0)
	var patch := _patch_lookup.get(slot) as Node3D
	if patch == null and _native_cover_only:
		var group := Detail.ground_cover_group(_map.get_instance_id(), kind, address)
		patch = _map.get_tree().get_first_node_in_group(group) as Node3D
	if patch == null and not erase:
		if _created.size() >= 64: return null
		patch = Patch.new(); patch.name = key; patch.painted_only = true; patch.detail_kind = kind
		if detail_kind == 3: patch.cover_pattern = cover_pattern
		if kind == ObjectMoss.GROUND_KIND: patch.preview_moss_details(_cover_mesh_detail_preview)
		if detail_kind == LeafCover.KIND: patch.preview_leaf_details(_cover_mesh_detail_preview)
		if detail_kind == 2:
			patch.detail_preset = pattern_preset; patch.detail_variant = variant; patch.detail_mixed = pattern_variant < 0
		patch.transform = _parent.global_transform.affine_inverse() * _map.global_transform * Transform3D(Basis.IDENTITY, Vector3(address.x * Detail.PATCH_M * _tile_size, 0, address.y * Detail.PATCH_M * _tile_size))
		_parent.add_child(patch,true)
		_created.append(patch)
		_patch_lookup[slot] = patch
	return patch

func _append(point: Vector3) -> void:
	if _is_surface_brush():
		if active and not _moss_hit.is_empty():
			_append_moss_footprint(point)
		return
	if _native_cover_only:
		if active: _append_ground(point)
		return
	if not active or not is_instance_valid(_map) or not is_instance_valid(_map._visual_surface_projection): return
	if detail_kind == 2 and not _pattern_ready: return
	var surface: Dictionary = _map.surface_floor_sample(point)
	if not surface.get("solid", false): return
	if surface.has("object") and detail_kind not in [0,3]:return
	if detail_kind in [0,3] and surface.get("material_role") not in ["grass", "soil"]: return
	if detail_kind == 1 and surface.get("material_role") != "sand": return
	if surface.get("submerged",false):return
	_append_ground(point)


func _append_ground(point: Vector3) -> void:
	if _native_cover_only:
		var surface := _map.native_cover_surface()
		if surface == null: return
		var water: Dictionary = surface.water_surface_sample(point)
		if water.get("wet", false) and water.position.y > point.y: return
	# Names remain stable after west/north growth; addresses follow the current frame.
	# Index once per stamp, rather than scanning scene nodes for every density cell.
	if not _native_cover_only: _index_patches()
	var local := _map.to_local(point) / _tile_size
	var center := Vector2(local.x, local.z)
	var low := Detail.cell_address(center - Vector2.ONE * radius_m)
	var high := Detail.cell_address(center + Vector2.ONE * radius_m)
	var modified := {}
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var cell := Vector2i(x, z); var p := (Vector2(cell) + Vector2(0.5,0.5)) * Detail.CELL_M
			var weight := clampf((radius_m - p.distance_to(center)) / minf(radius_m * 0.35, Detail.CELL_M), 0, 1)
			if weight <= 0: continue
			var address := Detail.patch_address(p)
			var variants: Array = range(_pattern_count) if detail_kind == 2 and pattern_variant < 0 else [maxi(0,pattern_variant)]
			for variant: int in variants:
				var patch := _patch(address,variant)
				if patch == null: continue
				var key := cell - address * Detail.CELLS
				var cells: Dictionary = _drafts[patch] if _drafts.has(patch) else patch.density_cells.duplicate()
				var density := 0 if erase else clampi(roundi(maxf(float(cells.get(key,0.0)), density_per_m2 * weight)), 0, 200)
				if is_equal_approx(float(cells.get(key,0.0)),density): continue
				if not _before.has(patch): _before[patch] = _snapshot(patch)
				if density == 0: cells.erase(key)
				else: cells[key] = density
				_drafts[patch] = cells
				modified[patch] = true
	for patch in modified:
		if SurfaceCover.is_elemental(detail_kind): continue
		patch._detail_preview = {"cells":_drafts[patch],"size":size_value,"seed":seed_value,"jitter":jitter,"variation":variation,"yaw":yaw_range}
		patch._dirty = true
	if _status != null: _status.text = "Предпросмотр · %d плиток" % _drafts.size()

func cancel_stroke() -> void:
	super.cancel_stroke()
	_moss_drafts.clear()
	for patch in _drafts:
		if is_instance_valid(patch): patch._detail_preview = {}; patch._dirty = true
	_drafts.clear(); _before.clear()
	for patch in _created:
		if is_instance_valid(patch): patch.free()
	_created.clear()
	_patch_lookup.clear()

func commit_stroke() -> int:
	_dragging = false
	if _is_surface_brush():
		return _commit_moss()
	if _drafts.is_empty(): cancel_stroke(); return 0
	if _undo is EditorUndoRedoManager: _undo.create_action("Мазок кисти деталей", UndoRedo.MERGE_DISABLE, _scene)
	else: _undo.create_action("Мазок кисти деталей")
	var count := _record_ground_drafts()
	_undo.commit_action()
	if _status != null: _status.text = "Мазок применён · Ctrl+Z отменяет целиком"
	stroke_committed.emit(count); return count


func _record_ground_drafts() -> int:
	var count := 0
	for patch in _drafts:
		var after := {"cells":_drafts[patch].duplicate(),"size":size_value,"seed":seed_value,"jitter":jitter,"variation":variation,"yaw":yaw_range}
		if _undo is EditorUndoRedoManager:
			_undo.add_do_method(self,"_apply",patch,after,true,_parent,_scene)
			_undo.add_undo_method(self,"_apply",patch,_before[patch],not _created.has(patch),_parent,_scene)
		else:
			_undo.add_do_method(_apply.bind(patch,after,true,_parent,_scene))
			_undo.add_undo_method(_apply.bind(patch,_before[patch],not _created.has(patch),_parent,_scene))
		if patch in _created: _undo.add_do_reference(patch)
		count += _drafts[patch].size()
	for patch in _created:
		if not _drafts.has(patch): patch.free()
	_created.clear(); _drafts.clear(); _before.clear()
	_patch_lookup.clear()
	return count


func _append_moss_footprint(point: Vector3) -> void:
	var radius := radius_m * _tile_size
	var normal: Vector3 = _moss_hit.normal
	var basis := Basis(Quaternion(Vector3.UP, normal))
	var hits: Array[Dictionary] = [_moss_hit]
	var extent := Vector3.ONE * radius * 2.0
	var region := AABB(point - extent, extent * 2.0)
	var candidates := _moss_meshes(RenderingServer.instances_cull_aabb(region, _scene.get_world_3d().scenario))
	var offset := _moss_ray * radius
	for ring: float in [0.45, 0.82, 0.97]:
		for spoke in 8:
			var angle := float(spoke) * TAU / 8.0
			var sample := point + basis * Vector3(cos(angle), 0, sin(angle)) * radius * ring
			var hit := _pick_moss_surface(sample - offset, sample + offset, candidates)
			if not hit.is_empty() and point.distance_to(hit.position) <= radius * 1.15:
				hits.append(hit)
	var normals_by_target := {}
	for hit in hits:
		var target := hit.get("target") as Node3D
		var surface_normal: Vector3 = hit.normal
		var normals: Array = normals_by_target.get(target, [])
		if normals.any(func(other: Vector3) -> bool: return other.dot(surface_normal) > 0.95): continue
		normals.append(surface_normal)
		normals_by_target[target] = normals
		var center := Plane(surface_normal, Vector3(hit.position)).project(point)
		if target == null:
			if surface_normal.y > 0.05: _append_ground(center)
		else:
			_append_moss(target, center, surface_normal)


func _mesh_moss_data(visual: MeshInstance3D, anchor: Node3D) -> Node3D:
	for child in anchor.get_children():
		if child is MeshMossTarget and child.cover_kind == (ObjectMoss.GROUND_KIND if detail_kind == MOSS_KIND else detail_kind) and child.get_node_or_null(child.visual_path) == visual:
			return child
	return null


func _append_moss(target: Node3D, point: Vector3, normal: Vector3) -> void:
	var visual := target as MeshInstance3D
	var bounds: AABB
	var stored := target
	var depth := INF
	if visual != null:
		var anchor := _moss_owner(visual)
		if anchor == null: return
		stored = _mesh_moss_data(visual, anchor)
		bounds = MeshMossTarget.paint_bounds(visual)
		var size := bounds.size * visual.global_basis.get_scale().abs()
		depth = minf(size.x, minf(size.y, size.z)) * 0.5
	else:
		visual = target.get_node("Mesh") as MeshInstance3D
		bounds = target.moss_paint_bounds()
	var before: PackedByteArray = stored.moss_mask if stored != null else PackedByteArray()
	var mask: PackedByteArray = _moss_drafts.get(target, before)
	var painted := ObjectMoss.dab(mask, bounds, visual.global_transform, point, normal, radius_m * _tile_size, density_per_m2 / 200.0, erase, depth)
	if painted != mask:
		_moss_drafts[target] = painted


func _attach_mesh_moss(data: Node3D, anchor: Node3D, scene: Node3D) -> void:
	anchor.add_child(data, true)
	data.owner = scene


func _record_mesh_moss(target: MeshInstance3D, mask: PackedByteArray) -> Node3D:
	var anchor := _moss_owner(target)
	if anchor == null: return null
	var data := _mesh_moss_data(target, anchor)
	if data == null:
		if mask.is_empty(): return null
		data = MeshMossTarget.new()
		data.cover_kind = ObjectMoss.GROUND_KIND if detail_kind == MOSS_KIND else detail_kind
		data.name = {
			SurfaceCover.WET: "SurfaceWet",
			SurfaceCover.ICE: "SurfaceIce",
			SurfaceCover.FIRE: "SurfaceFire",
			SurfaceCover.CRYSTAL: "SurfaceCrystal",
			SurfaceCover.SMOLDER: "SurfaceSmolder",
			SurfaceCover.SMOLDER_SOIL: "SurfaceSmolderSoil",
			SurfaceCover.SNOW: "SurfaceSnow",
		}.get(data.cover_kind, "SurfaceMoss")
		# Paths are resolved from the paint node when the scene is instantiated.
		var path := anchor.get_path_to(target)
		data.visual_path = NodePath(".." if path == NodePath(".") else "../" + str(path))
		if _undo is EditorUndoRedoManager:
			_undo.add_do_method(self, "_attach_mesh_moss", data, anchor, _scene)
			_undo.add_undo_method(anchor, "remove_child", data)
		else:
			_undo.add_do_method(_attach_mesh_moss.bind(data, anchor, _scene))
			_undo.add_undo_method(anchor.remove_child.bind(data))
		_undo.add_do_reference(data)
	return data

func _commit_moss() -> int:
	var edited := {}
	for target in _moss_drafts:
		if not is_instance_valid(target): continue
		var mask: PackedByteArray = _moss_drafts[target]
		if mask.count(0) == mask.size(): mask = PackedByteArray()
		if target is MeshInstance3D:
			var anchor := _moss_owner(target)
			if anchor == null: continue
			var stored := _mesh_moss_data(target, anchor)
			if mask != (stored.moss_mask if stored != null else PackedByteArray()):
				edited[target] = mask
		elif mask != target.moss_mask: edited[target] = mask
	_moss_drafts.clear()
	if edited.is_empty() and _drafts.is_empty(): cancel_stroke(); return 0
	if _undo is EditorUndoRedoManager:
		_undo.create_action("Мазок покрытия", UndoRedo.MERGE_DISABLE, _scene)
	else:
		_undo.create_action("Мазок покрытия")
	var painted := []
	for target in edited:
		var data: Node3D = _record_mesh_moss(target, edited[target]) if target is MeshInstance3D else target
		if data == null: continue
		_undo.add_do_property(data, &"moss_mask", edited[target])
		_undo.add_undo_property(data, &"moss_mask", data.moss_mask)
		painted.append(data)
	var count := _record_ground_drafts() + painted.size()
	_undo.commit_action()
	if _status != null: _status.text = "Мазок применён. Ctrl+Z отменяет, Ctrl+S сохраняет сцену."
	if _cover_mesh_detail_preview.x > 0.0:
		for data in painted: data.preview_moss_details(_cover_mesh_detail_preview)
	stroke_committed.emit(count)
	return count

func _apply(patch: Node3D, snapshot: Dictionary, attached: bool, parent: Node3D, scene: Node3D) -> void:
	if not is_instance_valid(parent) or not is_instance_valid(scene): return
	if attached:
		if patch.get_parent() == null: parent.add_child(patch)
		patch.owner = scene
	else:
		if patch.get_parent() != null: patch.get_parent().remove_child(patch)
	patch._detail_preview = {}; patch.density_cells = snapshot.cells.duplicate()
	patch.tuft_size = snapshot.size; patch.scatter_seed = snapshot.seed; patch.detail_jitter = snapshot.jitter; patch.detail_variation = snapshot.variation
	patch.detail_yaw = snapshot.yaw
	patch._dirty = true
	if Engine.is_editor_hint() and EditorInterface.get_edited_scene_root() == scene: EditorInterface.mark_scene_as_unsaved()

func _edit_cover() -> void:
	cancel_stroke()
	if cover_pattern == null: cover_pattern = load(Cover.PATTERN_PATH)
	if _cover_window == null:
		_cover_window=Window.new();_cover_window.title="Цветущая трава · рисунок";_cover_window.size=Vector2i(1020,650)
		_cover_window.transient=true;_cover_window.exclusive=true;add_child(_cover_window)
		var margin:=MarginContainer.new();margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);_cover_window.add_child(margin)
		for side in ["left","top","right","bottom"]:margin.add_theme_constant_override("margin_"+side,12)
		var row:=HBoxContainer.new();margin.add_child(row)
		_cover_dialog=preload("res://addons/ember_import/ember_compact_material_pattern_dialog.gd").new();row.add_child(_cover_dialog)
		_cover_dialog.parameters_panel.custom_minimum_size.x=310
		row.move_child(_cover_dialog,0);row.add_child(_cover_dialog.parameters_panel);row.move_child(_cover_dialog.parameters_panel,0)
		_cover_dialog.configure_texture_cover();_cover_dialog.additional_validation=Cover.validation_errors
		_cover_dialog.light_profile_previewed.connect(func(pattern,_id): _preview_cover(pattern))
		_cover_dialog.pattern_saved.connect(func(_pattern,_id): _reload_cover())
		_cover_dialog.edit_closed.connect(func(): _reload_cover();_cover_window.hide())
		_cover_window.close_requested.connect(func(): _cover_dialog.cancel_edit())
	_cover_dialog.pattern_path_override=cover_pattern.resource_path
	if _cover_dialog.open_variant(cover_pattern.resource_path.get_file().get_basename(),"grass"):
		_cover_window.popup_centered()

func _preview_cover(pattern: EmberCompactTerrainPattern) -> void:
	if get_tree()==null:return
	for patch in get_tree().get_nodes_in_group(&"ember_grass_patches"):
		if patch.detail_kind==3 and patch.cover_pattern==cover_pattern:patch.preview_cover(pattern)

func _reload_cover() -> void:
	if cover_pattern==null:return
	var path:=cover_pattern.resource_path
	cover_pattern=ResourceLoader.load(path,"",ResourceLoader.CACHE_MODE_REPLACE)
	_preview_cover(null)
	cover_pattern.emit_changed()
