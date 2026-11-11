@tool
class_name EmberCompactMaterialPatternDialog
extends VBoxContainer
## Uses the existing Surface Canvas pattern grid; writes only on Save.

signal pattern_saved(pattern: Resource, id: String)
signal pattern_created(id: String, role: String)
signal edit_closed
signal variant_opened(id: String, role: String)
signal light_profile_previewed(pattern: Resource, id: String)
signal pattern_scale_previewed(pattern: Resource, id: String)
const EDIT_FIELDS := ["role_id", "base_color", "light_color", "shadow_color", "pixels", "side_pixels", "gloss", "sheen", "pixel_relief", "micro_relief", "micro_size_m", "micro_roughness", "relief_pixels", "side_relief_pixels", "roughness_pixels", "side_roughness_pixels", "pattern_size_m", "roughness_variation", "albedo_texture", "albedo_relief_enabled", "albedo_periodic", "grass_light_enabled", "grass_light_low", "grass_light_tint_strength", "grass_light_cool", "grass_light_warm", "grass_light_shadow_color", "grass_light_shadow_fill", "style_rim_custom", "style_rim_enabled", "style_rim_strength", "style_rim_width_mm", "depth_texture", "depth_mm", "depth_softness", "depth_sharpness", "form_pull_mm", "flower_shape", "stone_edges_enabled", "stone_weathering_enabled", "stone_edge_width_mm", "stone_edge_strength", "stone_faces_enabled", "stone_face_pattern_variation", "stone_face_tint_variation"]

const Materials = preload("res://scripts/ember_voxel_surface_materials.gd")
const Pattern = preload("res://scripts/ember_compact_terrain_pattern.gd")
const PatternGrid = preload("res://addons/ember_import/ember_voxel_pattern_editor.gd")

var _stone_groups:Array[Control]=[]
var _stone_switches:Dictionary={}
var _stone_sliders:Dictionary={}
var _stone_values:Dictionary={}

var _draft: Pattern
var _history := UndoRedo.new()
var _grid: Control
var _tones: Array[ColorPickerButton] = []
var _finish_sliders: Dictionary = {}
var _finish_values: Dictionary = {}
var _ink_choice: OptionButton
var _channel_choice: OptionButton
var _channel := "color"
var _stroke_channel := "color"
var _face_choice: OptionButton
var _editing_side := false
var _stroke_side := false
var _message: Label
var _loading := false
var _id := ""
var _opened_hash := ""
var _stroke_before := PackedByteArray()
var pattern_path_override := "" # Test fixture.
var variant_directory_override := "" # Test fixture.
var additional_validation: Callable # Consumer-specific requirement, e.g. the flower cover needs an atlas.
var _cover_mode := false
var _cover_texture_preview: TextureRect
var _cover_shape: OptionButton
var parameters_panel: VBoxContainer
var _title: Label
var _canvas_title: Label
var _parameter_scroll: ScrollContainer
var _variant_choice: OptionButton
var _choices: Array[Dictionary] = []
var _switch_box: VBoxContainer
var _pending_variant := {}
var _baseline := {}
var _opened_path := ""
var _new_variant_box: VBoxContainer
var _save_button: Button
var _zoom: SpinBox
var _canvas_scroll: ScrollContainer
var _name_input: LineEdit
var _file_dialog: FileDialog
var _file_import := false
var _texture_dialog: FileDialog
var _texture_label: Label
var _depth_texture_label: Label
var _depth_texture_buttons: Array[Button] = []
var _texture_field := "albedo_texture"
var _texture_options: Dictionary={}
var _style_rim_switch: CheckBox
var _style_rim_slider: HSlider
var _style_rim_label: Label
var _style_rim_width_slider: HSlider
var _style_rim_width_label: Label
var _depth_sliders := {}
var _depth_labels := {}
var _depth_dragging := false
var _grass_light_switch: CheckBox
var _grass_light_rows: VBoxContainer
var _grass_light_pickers: Dictionary={}
var cheap_ground_profile := false
var _ground_profile_notice: Label


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_history):
		_history.clear_history()
		_history.free()
	if what == NOTIFICATION_PREDELETE and is_instance_valid(parameters_panel): parameters_panel.free()


func _ready() -> void:
	parameters_panel = VBoxContainer.new(); parameters_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_title = Label.new(); _title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; parameters_panel.add_child(_title)
	_ground_profile_notice=Label.new()
	_ground_profile_notice.text="Для земли дополнительный рельеф материала выключен; форма поверхности сохраняется. Сохранённые настройки рельефа доступны для объектов."
	_ground_profile_notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parameters_panel.add_child(_ground_profile_notice)
	_ground_profile_notice.visible=cheap_ground_profile
	_parameter_scroll = ScrollContainer.new(); _parameter_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_parameter_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; parameters_panel.add_child(_parameter_scroll)
	var column := VBoxContainer.new(); column.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _parameter_scroll.add_child(column)
	_variant_choice = OptionButton.new(); _variant_choice.clip_text = true
	_variant_choice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_variant_choice.item_selected.connect(func(index): open_variant(_choices[index].id, _choices[index].role))
	column.add_child(_variant_choice); _variant_choice.hide()
	var hint := Label.new(); hint.text = "Общий вариант: сохранение изменит все карты, где он выбран."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; column.add_child(hint)
	_add_finish_slider(column, ["pattern_size_m", "Размер рисунка на земле · м", 16.0, 0.125])
	_texture_label=Label.new();_texture_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;column.add_child(_texture_label)
	for item in [["Выбрать текстуру PNG/SVG…",_choose_texture],["Убрать текстуру · использовать рисунок",_remove_texture]]:
		var button:=Button.new();button.text=item[0];button.tooltip_text=item[0]
		button.clip_text=true;button.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(item[1]);column.add_child(button)
	_texture_dialog=FileDialog.new();_texture_dialog.access=FileDialog.ACCESS_RESOURCES
	_texture_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE;_texture_dialog.add_filter("*.png","Текстура PNG")
	_texture_dialog.add_filter("*.svg","Векторная текстура SVG")
	_texture_dialog.file_selected.connect(_load_texture);add_child(_texture_dialog)
	for option in [["albedo_periodic","Бесшовная текстура PNG"],["albedo_relief_enabled","Световой рельеф из цвета PNG"]]:
		var toggle:=CheckBox.new();toggle.text=option[1];toggle.clip_text=true;toggle.tooltip_text=option[1]
		toggle.toggled.connect(_change_texture_option.bind(option[0]));column.add_child(toggle);_texture_options[option[0]]=toggle
	for tone_index in 3:
		var label := Label.new(); label.text = ["Основной", "Светлый", "Тёмный"][tone_index]; column.add_child(label)
		var picker := ColorPickerButton.new(); picker.custom_minimum_size.y = 28
		picker.edit_alpha = false; picker.color_changed.connect(_change_tone.bind(tone_index)); column.add_child(picker); _tones.append(picker)
	for setting in [["gloss", "Глянец", 1.0, 0.0], ["sheen", "Сила блика", 1.0, 0.0], ["pixel_relief", "Рельеф рисунка", 0.3, 0.0],
		["micro_relief", "Сила мелкой фактуры", 0.3, 0.0], ["micro_size_m", "Размер фактуры · м", 1.0, 0.03], ["micro_roughness", "Неоднородность мелкого блика", 0.5, 0.0], ["roughness_variation", "Сила рисунка матовости", 0.5, 0.0]]:
		_add_finish_slider(column, setting)
	_create_style_rim_controls(column)
	_create_grass_light_controls(column)
	_channel_choice=OptionButton.new()
	for caption in ["Цвет","Световой рельеф","Матовость"]: _channel_choice.add_item(caption)
	_channel_choice.item_selected.connect(_select_channel); column.add_child(_channel_choice)
	_face_choice = OptionButton.new(); _face_choice.add_item("Верх"); _face_choice.add_item("Боковые грани")
	_face_choice.tooltip_text = "Пока бока не нарисованы, они повторяют верх."
	_face_choice.item_selected.connect(_select_face); column.add_child(_face_choice)
	_ink_choice = OptionButton.new()
	for label in ["Основной", "Светлый", "Тёмный"]: _ink_choice.add_item(label)
	_ink_choice.item_selected.connect(func(index): _grid.current_tone = index); column.add_child(_ink_choice)
	var history_row := HBoxContainer.new(); column.add_child(history_row)
	for config in [["Отменить", true], ["Повторить", false]]:
		var action := Button.new(); action.text = config[0]; action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action.pressed.connect(undo_edit if config[1] else redo_edit); history_row.add_child(action)
	var canvas_header := HBoxContainer.new(); add_child(canvas_header)
	_canvas_title = Label.new(); _canvas_title.text = "Рисунок материала · 16×16"; _canvas_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; canvas_header.add_child(_canvas_title)
	var zoom_label := Label.new(); zoom_label.text = "Масштаб"; canvas_header.add_child(zoom_label)
	_zoom = SpinBox.new(); _zoom.min_value = 100; _zoom.max_value = 200; _zoom.step = 25; _zoom.value = 100; _zoom.suffix = "%"; canvas_header.add_child(_zoom)
	var canvas_scroll := ScrollContainer.new(); _canvas_scroll = canvas_scroll
	canvas_scroll.custom_minimum_size.y = 280
	canvas_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL; add_child(canvas_scroll)
	var center := CenterContainer.new(); center.size_flags_horizontal = Control.SIZE_EXPAND_FILL; center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas_scroll.add_child(center)
	_grid = PatternGrid.new(); _grid.custom_minimum_size = Vector2(256, 256); _grid.focus_mode = Control.FOCUS_ALL
	_grid.pattern_changed.connect(_on_grid_changed); _grid.stroke_started.connect(_begin_stroke)
	_grid.stroke_finished.connect(_finish_stroke); _grid.tone_picked.connect(_pick_tone); center.add_child(_grid)
	_grid.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed: _grid.grab_focus()
	)
	_zoom.value_changed.connect(func(value): _grid.custom_minimum_size = Vector2.ONE * (256.0 * value / 100.0))
	var canvas_hint := Label.new(); canvas_hint.text = "ЛКМ — рисовать · ПКМ — взять тон · Ctrl+Z / Ctrl+Y — история рисунка"
	canvas_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(canvas_hint)
	for config in [["Новый вариант…", _show_new_variant], ["Экспорт PNG…", _show_export], ["Импорт PNG…", _show_import]]:
		var button := Button.new(); button.text = config[0]; button.pressed.connect(config[1]); column.add_child(button)
	_new_variant_box = VBoxContainer.new(); column.add_child(_new_variant_box); _new_variant_box.hide()
	_name_input = LineEdit.new(); _name_input.placeholder_text = "Имя: grass_autumn"; _new_variant_box.add_child(_name_input)
	var create := Button.new(); create.text = "Создать вариант"; create.pressed.connect(_create_variant); _new_variant_box.add_child(create)
	_switch_box = VBoxContainer.new(); parameters_panel.add_child(_switch_box); _switch_box.hide()
	for config in [["Сохранить и перейти", true], ["Отбросить и перейти", false]]:
		var button := Button.new(); button.text = config[0]; button.pressed.connect(_resolve_variant_switch.bind(config[1])); _switch_box.add_child(button)
	var stay := Button.new(); stay.text = "Остаться"; stay.pressed.connect(func(): _pending_variant.clear(); _switch_box.hide(); _sync_variant_choice()); _switch_box.add_child(stay)
	_message = Label.new(); _message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; parameters_panel.add_child(_message)
	var actions := HBoxContainer.new(); parameters_panel.add_child(actions)
	_save_button = Button.new(); _save_button.text = "Сохранить"; _save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_button.pressed.connect(func(): _save()); actions.add_child(_save_button)
	var cancel := Button.new(); cancel.text = "Отмена"; cancel.pressed.connect(cancel_edit); actions.add_child(cancel)
	_file_dialog = FileDialog.new(); _file_dialog.access = FileDialog.ACCESS_FILESYSTEM; _file_dialog.use_native_dialog = true
	_file_dialog.add_filter("*.png", "PNG 16×16"); _file_dialog.file_selected.connect(_on_file_selected); add_child(_file_dialog)
	set_process_input(true)


func _choose_texture() -> void:
	_texture_field = "albedo_texture"
	if _draft==null:return
	_texture_dialog.popup_centered_ratio(0.65)

func _remove_texture() -> void:
	_change_texture(null)

func _load_texture(path: String) -> void:
	var texture:=load(path) as Texture2D
	if texture==null:_message.text="Не удалось открыть PNG из проекта.";return
	_change_texture(texture, _texture_field)

func _change_texture(value: Texture2D, field := "albedo_texture") -> void:
	if _draft==null or _draft.get(field)==value:return
	if value!=null and (value.get_width()>4096 or value.get_height()>4096):
		_message.text="Максимальный размер текстуры — 4096 × 4096.";return
	_history.create_action("Текстура материала")
	_history.add_do_method(_set_texture.bind(value,field));_history.add_undo_method(_set_texture.bind(_draft.get(field),field));_history.commit_action()

func _set_texture(value: Texture2D, field := "albedo_texture") -> void:
	_draft.set(field,value);_refresh_grid()
	light_profile_previewed.emit(_draft,_id)

func _change_texture_option(value: bool,key: String) -> void:
	if _loading or _draft==null or _draft.get(key)==value:return
	_history.create_action("Настройка PNG материала")
	_history.add_do_method(_set_texture_option.bind(key,value));_history.add_undo_method(_set_texture_option.bind(key,_draft.get(key)));_history.commit_action()

func _set_texture_option(key: String,value: bool) -> void:
	_draft.set(key,value);_refresh_grid()

func _input(event: InputEvent) -> void:
	if _draft == null or not event is InputEventKey or not event.pressed or event.echo: return
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit: return
	if focused == _grid or (is_instance_valid(focused) and parameters_panel.is_ancestor_of(focused)):
		if handle_history_key(event): get_viewport().set_input_as_handled()

func handle_history_key(event: InputEventKey) -> bool:
	if event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]:
		if event.keycode == KEY_Y or event.shift_pressed: redo_edit()
		else: undo_edit()
		return true
	return false


func open_role(role: String) -> bool:
	return open_variant(role, role)


func set_variant_choices(choices: Array[Dictionary]) -> void:
	_choices = choices.duplicate(true); _variant_choice.clear()
	for choice in _choices: _variant_choice.add_item("%s · %s" % [EmberTerrainPilotResource.surface_role_name(choice.role), choice.id])
	_variant_choice.visible = _choices.size() > 1
	_sync_variant_choice()

func _sync_variant_choice() -> void:
	if _cover_mode: _variant_choice.hide(); return
	for index in _choices.size():
		if _choices[index].id == _id: _variant_choice.select(index); break

func is_dirty() -> bool:
	if _draft == null: return false
	for key in EDIT_FIELDS:
		if _draft.get(key) != _baseline.get(key): return true
	return false

func open_variant(id: String, role: String) -> bool:
	var path := pattern_path_override if not pattern_path_override.is_empty() else Materials.variant_path(id)
	var source := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Pattern if not path.is_empty() else null
	if source == null or source.role_id != role or not source.validation_errors().is_empty():
		_sync_variant_choice(); _message.text = "Выбранный материал не найден или повреждён."; return false
	if _draft != null and _id == id and _opened_path == path:
		show(); _sync_variant_choice(); return true
	if is_dirty():
		_pending_variant = {"id": id, "role": role, "path": path}
		_switch_box.show(); _sync_variant_choice()
		_message.text = "В рисунке есть правки. Выберите, как перейти к %s." % id
		return true
	return _load_variant(id, role, path)

func _load_variant(id: String, role: String, path: String) -> bool:
	var source := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Pattern
	if source == null or source.role_id != role or not source.validation_errors().is_empty(): return false
	_restore_grass_light_preview()
	_id = id; _opened_path = path; _opened_hash = FileAccess.get_sha256(path)
	_draft = source.duplicate(true) as Pattern
	_baseline.clear()
	for key in EDIT_FIELDS: _baseline[key] = _draft.get(key).duplicate() if _draft.get(key) is PackedByteArray else _draft.get(key)
	_editing_side = false; _face_choice.select(0); _channel="color"; _channel_choice.select(0); _history.clear_history(); _grid._painting = false
	_loading = true
	for index in 3: _tones[index].color = [_draft.base_color, _draft.light_color, _draft.shadow_color][index]
	for key in _finish_sliders:
		_set_finish(key, _draft.get(key))
		if key.begins_with("micro_"):
			_finish_sliders[key].editable = _draft.role_id in ["grass","soil"]
			_finish_sliders[key].tooltip_text = "Мелкая фактура травы и грунта; цветной рисунок сохраняется." if _finish_sliders[key].editable else "Эта проба фактуры доступна для травы и грунта."
	_loading = false; _grid.current_tone = 0; _ink_choice.select(0); _refresh_grid()
	_title.text = "Цветущая трава · рисунок" if _cover_mode else "%s · %s" % [EmberTerrainPilotResource.surface_role_name(role), id]
	_canvas_title.text = _title.text + " · 16×16"
	_message.text = "Правки пока в черновике. Сохранение изменит общий вариант."
	_pending_variant.clear(); _switch_box.hide(); _new_variant_box.hide(); _parameter_scroll.scroll_vertical = 0
	show(); _sync_variant_choice(); variant_opened.emit(id, role)
	return true

func _resolve_variant_switch(save_changes: bool) -> void:
	if _pending_variant.is_empty(): return
	var next := _pending_variant.duplicate()
	if save_changes and not _save(true): return
	if not _load_variant(next.id, next.role, next.path): _message.text = "Следующий материал был изменён или удалён. Текущий черновик сохранён в панели."

func cancel_edit() -> void:
	_restore_grass_light_preview()
	_draft = null; _baseline.clear(); _pending_variant.clear(); _history.clear_history()
	_grid._painting = false; _switch_box.hide(); _new_variant_box.hide(); _file_dialog.hide(); hide()
	edit_closed.emit()


func undo_edit() -> void:
	if _history.has_undo(): _history.undo()


func redo_edit() -> void:
	if _history.has_redo(): _history.redo()


func _select_face(index: int) -> void:
	_face_choice.select(index)
	_editing_side = index == 1
	_refresh_grid()


func _refresh_grid() -> void:
	if _draft!=null and is_instance_valid(_texture_label):
		_texture_label.text="PNG: "+_draft.albedo_texture.resource_path.get_file()+" · рисунок ниже сохранён как запасной" if _draft.albedo_texture!=null else "Текстура PNG не выбрана · используется рисунок 16×16"
	if _draft == null: return
	if _cover_mode:
		_texture_label.text = "Атлас: " + _draft.albedo_texture.resource_path.get_file() if _draft.albedo_texture != null else "Выберите атлас растения."
		_cover_texture_preview.texture = _draft.albedo_texture
		_cover_texture_preview.modulate = _draft.base_color
		_cover_shape.select(_draft.flower_shape)
	if is_instance_valid(_depth_texture_label):
		_depth_texture_label.text = "Рельеф: " + _draft.depth_texture.resource_path.get_file() if _draft.depth_texture != null else "Рельеф выводится из рисунка"
	for key in _texture_options:
		_texture_options[key].set_pressed_no_signal(_draft.get(key))
		_texture_options[key].disabled=_draft.albedo_texture==null
	_refresh_grass_light_controls()
	_refresh_style_rim_controls()
	_grid.set_tones(_draft.surface_pixels(_channel,_editing_side), _channel_colors())
	for picker in _tones: picker.disabled=_channel!="color"
	_ink_choice.clear()
	var names=["Основной","Светлый","Тёмный"] if _channel=="color" else ["Средний","Выше","Ниже"] if _channel=="relief" else ["Средняя","Матовая","Гладкая"]
	for caption in names: _ink_choice.add_item(caption)
	_ink_choice.select(_grid.current_tone)


func configure_texture_cover() -> void:
	# Reuse texture import, tint, history and Save; don't offer unused terrain/16x16 controls.
	_cover_mode = true
	for child in get_children():
		if child is Control: child.hide()
	var column := _parameter_scroll.get_child(0)
	var tint_label: Control = _tones[0].get_parent().get_child(_tones[0].get_index() - 1)
	for child: Control in column.get_children():
		var keep: bool = child == _texture_label or child == _tones[0] or child == tint_label
		if child is Button and child.text == "Выбрать текстуру PNG/SVG…": keep = true
		if child is HBoxContainer and child.get_child_count()>0 and child.get_child(0) is Button and child.get_child(0).text == "Отменить": keep = true
		if child is Label and child.text.begins_with("Общий вариант"):
			child.text = "Рисунок растения. Слева в атласе — лист, справа — цветок или колос. Сохранение обновит этот вид на карте."
			keep = true
		child.visible = keep
	tint_label.text = "Оттенок рисунка"
	var shape_label:=Label.new();shape_label.text="Форма растения";column.add_child(shape_label)
	_cover_shape=OptionButton.new();column.add_child(_cover_shape)
	for label in preload("res://scripts/ember_flowered_grass.gd").SHAPE_LABELS:_cover_shape.add_item(label)
	_cover_shape.item_selected.connect(_change_cover_shape)
	_cover_texture_preview = TextureRect.new()
	_cover_texture_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cover_texture_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cover_texture_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cover_texture_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cover_texture_preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_cover_texture_preview)


func _change_cover_shape(value: int) -> void:
	if _loading or _draft==null or _draft.flower_shape==value:return
	_history.create_action("Форма цветущей травы")
	_history.add_do_method(_set_cover_shape.bind(value))
	_history.add_undo_method(_set_cover_shape.bind(_draft.flower_shape))
	_history.commit_action()

func _set_cover_shape(value: int) -> void:
	_draft.flower_shape=value;_refresh_grid();light_profile_previewed.emit(_draft,_id)


func _on_grid_changed() -> void:
	if _draft != null and _grid.tone_mode:
		_draft.set(_art_field(_channel,_editing_side),_grid.tones())


func _begin_stroke() -> void:
	if _draft != null:
		_stroke_side = _editing_side; _stroke_channel=_channel
		_stroke_before = _draft.get(_art_field(_stroke_channel,_stroke_side)).duplicate()


func _finish_stroke() -> void:
	if _draft == null: return
	var after: PackedByteArray = _draft.get(_art_field(_stroke_channel,_stroke_side)).duplicate()
	if _stroke_before == after: return
	var before := _stroke_before.duplicate()
	_history.create_action("Штрих паттерна")
	_history.add_do_method(Callable(self, "_set_pixels").bind(after, _stroke_side, _stroke_channel))
	_history.add_undo_method(Callable(self, "_set_pixels").bind(before, _stroke_side, _stroke_channel))
	_history.commit_action()


func _set_pixels(value: PackedByteArray, side := false, channel := "color") -> void:
	_draft.set(_art_field(channel,side),value.duplicate())
	_refresh_grid()


func _pick_tone(tone: int) -> void:
	_grid.current_tone = tone
	_ink_choice.select(tone)


func _change_tone(color: Color, tone_index: int) -> void:
	if _loading or _draft == null: return
	color.a = 1.0
	var before := _tone(tone_index)
	if before == color: return
	_history.create_action("Тон материала", UndoRedo.MERGE_ENDS)
	_history.add_do_method(Callable(self, "_set_tone").bind(tone_index, color))
	_history.add_undo_method(Callable(self, "_set_tone").bind(tone_index, before))
	_history.commit_action()


func _tone(index: int) -> Color:
	return [_draft.base_color, _draft.light_color, _draft.shadow_color][index]


func _set_tone(index: int, color: Color) -> void:
	match index:
		0: _draft.base_color = color
		1: _draft.light_color = color
		2: _draft.shadow_color = color
	_loading = true
	_tones[index].color = color
	_loading = false
	_refresh_grid()
	if _cover_mode: light_profile_previewed.emit(_draft,_id)


func _add_finish_slider(column: VBoxContainer, setting: Array) -> void:
	var label := Label.new()
	label.text = setting[1]
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(label)
	var row := HBoxContainer.new()
	column.add_child(row)
	var slider := HSlider.new()
	slider.min_value = setting[3]
	slider.max_value = setting[2]
	slider.step = 0.025 if setting[0] == "pattern_size_m" else 0.01
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(_change_finish.bind(setting[0]))
	row.add_child(slider)
	var value_label := Label.new()
	value_label.custom_minimum_size.x = 44
	row.add_child(value_label)
	_finish_sliders[setting[0]] = slider
	_finish_values[setting[0]] = value_label


func _change_finish(value: float, key: String) -> void:
	if _loading or _draft == null: return
	var before := float(_draft.get(key))
	if is_equal_approx(before, value): return
	_history.create_action("Поверхность материала: " + key, UndoRedo.MERGE_ENDS)
	_history.add_do_method(Callable(self, "_set_finish").bind(key, value))
	_history.add_undo_method(Callable(self, "_set_finish").bind(key, before))
	_history.commit_action()


func _set_finish(key: String, value: float) -> void:
	var initializing := _loading
	_draft.set(key, value)
	_loading = true
	(_finish_sliders[key] as HSlider).value = value
	(_finish_values[key] as Label).text = "%.2f" % value if key in ["micro_size_m","pattern_size_m"] else "%d%%" % roundi(value / (0.3 if key in ["pixel_relief","micro_relief"] else 0.5 if key in ["micro_roughness","roughness_variation"] else 1.0) * 100.0)
	_loading = initializing
	if not initializing and key.begins_with("grass_light_"):
		light_profile_previewed.emit(_draft, _id)
	elif not initializing and key == "pattern_size_m":
		if _cover_mode or _draft.role_id == "grass":
			light_profile_previewed.emit(_draft, _id)
		else:
			pattern_scale_previewed.emit(_draft, _id)


func _create_grass_light_controls(column: VBoxContainer) -> void:
	_grass_light_switch=CheckBox.new();_grass_light_switch.text="Свет травы · цельные мазки"
	_grass_light_switch.toggled.connect(func(value):_change_grass_light({"grass_light_enabled":value}))
	column.add_child(_grass_light_switch)
	_grass_light_rows=VBoxContainer.new();column.add_child(_grass_light_rows)
	var hint:=Label.new();hint.text="Оттенки света относительно основной краски. Рисунок и рельеф сохраняются."
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;_grass_light_rows.add_child(hint)
	for spec in [["grass_light_low","Яркость тёмного мазка",0.52,0.85,0.01],["grass_light_tint_strength","Сила дополнительных оттенков",0.0,1.0,0.01],["grass_light_shadow_fill","Мягкий цвет настоящей тени",0.0,0.15,0.005]]:
		var label:=Label.new();label.text=spec[1];label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;_grass_light_rows.add_child(label)
		var row:=HBoxContainer.new();_grass_light_rows.add_child(row)
		var slider:=HSlider.new();slider.min_value=spec[2];slider.max_value=spec[3];slider.step=spec[4];slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		slider.value_changed.connect(_change_finish.bind(spec[0]));row.add_child(slider)
		var readout:=Label.new();readout.custom_minimum_size.x=44;row.add_child(readout)
		_finish_sliders[spec[0]]=slider;_finish_values[spec[0]]=readout
	for spec in [["grass_light_cool","Оттенок нижней ступени"],["grass_light_warm","Оттенок верхней ступени"],["grass_light_shadow_color","Оттенок настоящей тени"]]:
		var label:=Label.new();label.text=spec[1];label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;_grass_light_rows.add_child(label)
		var picker:=ColorPickerButton.new();picker.edit_alpha=false;picker.custom_minimum_size.y=28
		picker.tooltip_text="Относительная тонировка света: белый сохраняет основную краску."
		picker.color_changed.connect(func(color):color.a=1.0;_change_grass_light({spec[0]:color}))
		_grass_light_rows.add_child(picker);_grass_light_pickers[spec[0]]=picker
	var button:=Button.new();button.text="Подобрать к основной траве";button.clip_text=true
	button.tooltip_text="Предложить близкие оттенки света. Действие можно отменить; основная краска и рисунок сохраняются."
	button.pressed.connect(_suggest_grass_light_tones)
	_grass_light_rows.add_child(button)
	_refresh_grass_light_controls()
	_refresh_style_rim_controls()


func _refresh_grass_light_controls() -> void:
	if not is_instance_valid(_grass_light_switch):return
	var available:=not _cover_mode and _draft!=null and _draft.role_id=="grass"
	_grass_light_switch.visible=available;_grass_light_rows.visible=available and _draft.grass_light_enabled
	if not available:return
	var loading_before:=_loading;_loading=true
	_grass_light_switch.set_pressed_no_signal(_draft.grass_light_enabled)
	for field in _grass_light_pickers:_grass_light_pickers[field].color=_draft.get(field)
	_loading=loading_before


func _change_grass_light(values: Dictionary) -> void:
	if _loading or _draft==null:return
	var before: Dictionary={};var after: Dictionary={}
	for field in values:
		if _draft.get(field)!=values[field]:before[field]=_draft.get(field);after[field]=values[field]
	if after.is_empty():return
	var single_color:=values.size()==1 and after.size()==1 and after.values()[0] is Color
	_history.create_action("Свет травы: "+str(after.keys()[0]) if after.size()==1 else "Подобрать оттенки травы",UndoRedo.MERGE_ENDS if single_color else UndoRedo.MERGE_DISABLE)
	_history.add_do_method(_set_grass_light.bind(after));_history.add_undo_method(_set_grass_light.bind(before));_history.commit_action()

func _suggest_grass_light_tones() -> void:
	if _draft!=null:_change_grass_light(_draft.suggested_grass_light_tones())


func _set_grass_light(values: Dictionary) -> void:
	for field in values:_draft.set(field,values[field])
	_refresh_grass_light_controls()
	_refresh_style_rim_controls()
	light_profile_previewed.emit(_draft,_id)

func _restore_grass_light_preview() -> void:
	if _draft==null or _baseline.is_empty():return
	var original: Pattern=_draft.duplicate(true)
	for field in EDIT_FIELDS:
		if field.begins_with("grass_light_") or field.begins_with("style_rim_") or field.begins_with("depth_") or field.begins_with("stone_") or field in ["form_pull_mm","pattern_size_m"]:original.set(field,_baseline[field])
	if original.role_id != "grass" and not is_equal_approx(original.pattern_size_m, _draft.pattern_size_m):
		pattern_scale_previewed.emit(original, _id)
	light_profile_previewed.emit(original,_id)


func _show_new_variant() -> void:
	_name_input.text = "%s_new" % _id
	_new_variant_box.show(); _name_input.grab_focus()


func _create_variant() -> void:
	if _draft == null: return
	var id := _name_input.text.strip_edges()
	var path := _variant_path(id)
	if path.is_empty() or FileAccess.file_exists(path):
		_message.text = "Название: буквы, цифры и _. Оно не должно повторять существующее."
		return
	if ResourceSaver.save(_draft.duplicate(true), path) != OK:
		_message.text = "Не удалось сохранить новый вариант."
		return
	pattern_created.emit(id, _draft.role_id)
	cancel_edit()


func _variant_path(id: String) -> String:
	if not id.is_valid_identifier(): return ""
	return variant_directory_override.path_join(id + ".tres") if not variant_directory_override.is_empty() else Materials.variant_path(id)


func _show_export() -> void:
	_file_import = false
	_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_file_dialog.current_file = "%s%s.png" % [_id, "_sides" if _editing_side else ""]
	_file_dialog.popup_centered(Vector2i(700, 500))


func _show_import() -> void:
	_file_import = true
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.popup_centered(Vector2i(700, 500))


func _on_file_selected(path: String) -> void:
	if _draft == null: return
	if not _file_import:
		var image := _draft.surface_image(_channel,_editing_side)
		_message.text = "PNG сохранён: %s" % path if image != null and image.save_png(path) == OK else "Не удалось сохранить PNG."
		return
	var image := Image.new()
	if image.load(path) != OK or image.get_size() != Vector2i(16, 16):
		_message.text = "Нужен PNG размером ровно 16×16."
		return
	var next := PackedByteArray()
	# PNG/RGBA8 rounds picker floats. Match the actual exported bytes, not float hex.
	var palette_image := Image.create(3, 1, false, Image.FORMAT_RGBA8)
	var tones: Array[String] = []
	var colors := _channel_colors()
	for index in 3:
		palette_image.set_pixel(index, 0, colors[index])
		tones.append(palette_image.get_pixel(index, 0).to_html(false))
	for y in 16:
		for x in 16:
			var color := image.get_pixel(x, y)
			var tone := tones.find(color.to_html(false)) if is_equal_approx(color.a, 1.0) else -1
			if tone < 0:
				_message.text = "В PNG есть цвет вне трёх тонов выбранного слоя. Цвет использует палитру, рельеф/матовость — серый128, белый и чёрный."
				return
			next.append(tone)
	var before: PackedByteArray = _draft.get(_art_field(_channel,_editing_side)).duplicate()
	_history.create_action("Импорт PNG")
	_history.add_do_method(Callable(self, "_set_pixels").bind(next, _editing_side, _channel))
	_history.add_undo_method(Callable(self, "_set_pixels").bind(before, _editing_side, _channel))
	_history.commit_action()
	_message.text = "PNG загружен в черновик. Нажмите «Сохранить», чтобы применить."


func _save(keep_open := false) -> bool:
	if _draft == null: return false
	if _grid._painting: _grid._painting = false; _finish_stroke()
	var errors := _draft.validation_errors()
	if additional_validation.is_valid(): errors.append_array(additional_validation.call(_draft))
	if not errors.is_empty(): _message.text = errors[0]; return false
	if FileAccess.get_sha256(_opened_path) != _opened_hash:
		_message.text = "Файл изменился после открытия. Сохраните правки новым вариантом или отмените и откройте заново."
		return false
	if ResourceSaver.save(_draft, _opened_path) != OK: _message.text = "Не удалось сохранить рисунок."; return false
	_opened_hash = FileAccess.get_sha256(_opened_path)
	_baseline.clear()
	for key in EDIT_FIELDS: _baseline[key] = _draft.get(key).duplicate() if _draft.get(key) is PackedByteArray else _draft.get(key)
	pattern_saved.emit(_draft, _id)
	if not keep_open: cancel_edit()
	return true


func _art_field(channel: String, side: bool) -> String:
	if channel=="color": return "side_pixels" if side else "pixels"
	return ("side_" if side else "")+channel+"_pixels"

func _channel_colors() -> Array:
	return [_draft.base_color,_draft.light_color,_draft.shadow_color] if _channel=="color" else [Color(0.5,0.5,0.5),Color.WHITE,Color.BLACK]

func _select_channel(index: int) -> void:
	if _grid._painting: _grid._painting=false; _finish_stroke()
	_channel=["color","relief","roughness"][clampi(index,0,2)]
	_channel_choice.select(index); _grid.current_tone=0; _refresh_grid()


func _create_style_rim_controls(column: VBoxContainer) -> void:
	_style_rim_switch=CheckBox.new();_style_rim_switch.text="Световая кромка материала"
	_style_rim_switch.toggled.connect(func(value: bool):_change_style_rim({"style_rim_enabled":value}))
	column.add_child(_style_rim_switch)
	var row:=HBoxContainer.new();column.add_child(row)
	_style_rim_slider=HSlider.new();_style_rim_slider.min_value=0;_style_rim_slider.max_value=1;_style_rim_slider.step=0.01
	_style_rim_slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(_style_rim_slider)
	_style_rim_label=Label.new();_style_rim_label.custom_minimum_size.x=40;row.add_child(_style_rim_label)
	_style_rim_slider.value_changed.connect(func(value: float):_change_style_rim({"style_rim_strength":value}))
	var width_caption:=Label.new();width_caption.text="Ширина рамки на камнях (0 — без ограничения)";column.add_child(width_caption)
	var width_row:=HBoxContainer.new();column.add_child(width_row)
	_style_rim_width_slider=HSlider.new();_style_rim_width_slider.min_value=0;_style_rim_width_slider.max_value=30;_style_rim_width_slider.step=0.5
	_style_rim_width_slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL;width_row.add_child(_style_rim_width_slider)
	_style_rim_width_label=Label.new();_style_rim_width_label.custom_minimum_size.x=56;width_row.add_child(_style_rim_width_label)
	_style_rim_width_slider.value_changed.connect(func(value: float):_change_style_rim({"style_rim_width_mm":value}))
	_create_depth_controls(column)
	_create_stone_controls(column)

func _create_depth_controls(column: VBoxContainer) -> void:
	# Detailed look: depth derived from the painted colour (EmberMaterialHeight).
	var caption:=Label.new();caption.text="Глубина материала · без изменения коллизии";column.add_child(caption)
	_depth_texture_label = Label.new();column.add_child(_depth_texture_label)
	var select := Button.new();select.text="Выбрать PNG рельефа…";column.add_child(select)
	_depth_texture_buttons.append(select)
	select.pressed.connect(func():
		_texture_field="depth_texture"
		_texture_dialog.popup_centered_ratio(0.65))
	var clear := Button.new();clear.text="Выводить рельеф из рисунка";column.add_child(clear)
	_depth_texture_buttons.append(clear)
	clear.pressed.connect(func():_change_texture(null,"depth_texture"))
	for entry in [["depth_mm","Глубина, мм (0 — нет)",0.0,30.0,0.5],["depth_softness","Плавность рельефа, px",0.5,6.0,0.1],["depth_sharpness","Резкость изломов",0.0,1.0,0.01],["form_pull_mm","Подтяжка граней к вокселям, мм (0 — плоские)",0.0,60.0,1.0]]:
		var title:=Label.new();title.text=entry[1];column.add_child(title)
		var row:=HBoxContainer.new();column.add_child(row)
		var slider:=HSlider.new();slider.min_value=entry[2];slider.max_value=entry[3];slider.step=entry[4]
		slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(slider)
		var label:=Label.new();label.custom_minimum_size.x=56;row.add_child(label)
		_depth_sliders[entry[0]]=slider;_depth_labels[entry[0]]=label
		var field:String=entry[0]
		slider.value_changed.connect(func(value: float):_change_depth({field:value}))
		# Re-deriving the height map or the faces is heavier: softness, sharpness and the face pull apply on release, depth is live.
		slider.drag_started.connect(func():_depth_dragging=true)
		slider.drag_ended.connect(func(_changed: bool):
			_depth_dragging=false
			if _draft!=null:light_profile_previewed.emit(_draft,_id))

func _create_stone_controls(column:VBoxContainer)->void:
	for spec in [["stone_edges_enabled","Рёбра и стыки",[["stone_edge_width_mm","Ширина рёбер, мм",80.0,0.5],["stone_edge_strength","Выраженность",1.0,0.01]]],["stone_faces_enabled","Оформление граней",[["stone_face_pattern_variation","Разброс рисунка",1.0,0.01],["stone_face_tint_variation","Разброс оттенка",1.0,0.01]]]]:
		var group:=VBoxContainer.new();column.add_child(group);_stone_groups.append(group)
		var toggle:=CheckButton.new();toggle.text=spec[1];group.add_child(toggle);_stone_switches[spec[0]]=toggle
		toggle.tooltip_text="Слой материала камня в детальном мире. Исходная форма сохраняется."
		var enabled_field:String=spec[0]
		toggle.toggled.connect(func(value):_change_stone_layers({enabled_field:value}))
		if enabled_field=="stone_edges_enabled":
			var weathering:=CheckButton.new();weathering.text="Неровная фактура стыков";group.add_child(weathering)
			weathering.tooltip_text="Светлые потёртые участки и местные углубления. Выключение возвращает прежние рёбра. Только детальный облик."
			_stone_switches["stone_weathering_enabled"]=weathering
			weathering.toggled.connect(func(value):_change_stone_layers({"stone_weathering_enabled":value}))

		for setting in spec[2]:
			var label:=Label.new();label.text=setting[1];group.add_child(label)
			var row:=HBoxContainer.new();group.add_child(row)
			var slider:=HSlider.new();slider.min_value=0;slider.max_value=setting[2];slider.step=setting[3];slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(slider)
			var number:=Label.new();number.custom_minimum_size.x=60;row.add_child(number)
			var field:String=setting[0];_stone_sliders[field]=slider;_stone_values[field]=number
			slider.value_changed.connect(func(value):_change_stone_layers({field:value}))

func _refresh_stone_layers()->void:
	var available:bool=not _cover_mode and _draft!=null and _draft.role_id=="stone"
	for group in _stone_groups:group.visible=available
	if not available:return
	for field in _stone_switches:_stone_switches[field].set_pressed_no_signal(_draft.get(field))
	for field in _stone_sliders:
		var value:float=_draft.get(field)
		_stone_sliders[field].set_value_no_signal(value)
		_stone_values[field].text="%.1f мм"%value if field=="stone_edge_width_mm" else "%.0f%%"%(value*100.0)
		_stone_sliders[field].editable=_draft.stone_edges_enabled if field in ["stone_edge_width_mm","stone_edge_strength"] else _draft.stone_faces_enabled

func _change_stone_layers(values:Dictionary)->void:
	if _loading or _draft==null:return
	var before:Dictionary={};var after:Dictionary={}
	for field in values:
		if _draft.get(field)!=values[field]:before[field]=_draft.get(field);after[field]=values[field]
	if after.is_empty():return
	var toggle:bool=after.has("stone_edges_enabled") or after.has("stone_faces_enabled") or after.has("stone_weathering_enabled")
	_history.create_action("Материал камня · "+("включение слоя" if toggle else "ширина рёбер" if after.has("stone_edge_width_mm") else "выраженность рёбер" if after.has("stone_edge_strength") else "разброс рисунка" if after.has("stone_face_pattern_variation") else "разброс оттенка"),UndoRedo.MERGE_DISABLE if toggle else UndoRedo.MERGE_ENDS)
	_history.add_do_method(_set_stone_layers.bind(after));_history.add_undo_method(_set_stone_layers.bind(before));_history.commit_action()

func _set_stone_layers(values:Dictionary)->void:
	for field in values:_draft.set(field,values[field])
	_refresh_stone_layers();light_profile_previewed.emit(_draft,_id)

func _refresh_depth_controls() -> void:
	_refresh_stone_layers()
	if _draft==null or _depth_sliders.is_empty():return
	_ground_profile_notice.visible=cheap_ground_profile
	for button in _depth_texture_buttons: button.disabled = cheap_ground_profile
	for field in ["pixel_relief","micro_relief"]:
		_finish_sliders[field].editable=not cheap_ground_profile
		_finish_sliders[field].tooltip_text=_ground_profile_notice.text if cheap_ground_profile else ""
	_texture_options.albedo_relief_enabled.disabled=cheap_ground_profile
	_texture_options.albedo_relief_enabled.tooltip_text=_ground_profile_notice.text if cheap_ground_profile else "Световой рельеф из цвета PNG"
	_channel_choice.set_item_disabled(1,cheap_ground_profile)
	if cheap_ground_profile and _channel=="relief":_select_channel(0);_channel_choice.select(0)
	for field in _depth_sliders:
		var grass_form: bool = _draft.role_id == "grass" and field == "form_pull_mm"
		_depth_sliders[field].editable = not cheap_ground_profile and not grass_form
		_depth_sliders[field].tooltip_text = _ground_profile_notice.text if cheap_ground_profile else "Подтяжка граней не меняет травяной покров; глубина покрытия регулируется выше." if grass_form else ""
		_depth_sliders[field].set_value_no_signal(_draft.get(field))
		_depth_labels[field].text="%.1f"%_draft.get(field) if field!="depth_sharpness" else "%.2f"%_draft.get(field)

func _change_depth(values: Dictionary) -> void:
	if _loading or _draft==null:return
	var before:={"depth_mm":_draft.depth_mm,"depth_softness":_draft.depth_softness,"depth_sharpness":_draft.depth_sharpness,"form_pull_mm":_draft.form_pull_mm}
	var after:=before.duplicate();after.merge(values,true)
	if after==before:return
	_history.create_action("Подтяжка граней подробного облика" if values.has("form_pull_mm") else "Глубина подробного облика",UndoRedo.MERGE_ENDS)
	_history.add_do_method(_set_depth.bind(after,values.has("depth_mm")));_history.add_undo_method(_set_depth.bind(before,true));_history.commit_action()

func _set_depth(values: Dictionary,live: bool) -> void:
	for field in values:_draft.set(field,values[field])
	_refresh_depth_controls()
	# Dragging softness/sharpness must not re-derive the height map on every pixel of the slider.
	if live or not _depth_dragging:light_profile_previewed.emit(_draft,_id)

func _refresh_style_rim_controls() -> void:
	if _style_rim_switch==null or _draft==null:return
	_style_rim_switch.set_pressed_no_signal(_draft.style_rim_enabled if _draft.style_rim_custom else _draft.role_id=="stone")
	_style_rim_slider.set_value_no_signal(_draft.style_rim_strength)
	_style_rim_label.text="%.2f"%_draft.style_rim_strength
	_style_rim_width_slider.set_value_no_signal(_draft.style_rim_width_mm)
	_style_rim_width_label.text="%.1f мм"%_draft.style_rim_width_mm
	_refresh_depth_controls()

func _change_style_rim(values: Dictionary) -> void:
	if _loading or _draft==null:return
	var before:={"style_rim_custom":_draft.style_rim_custom,"style_rim_enabled":_draft.style_rim_enabled,"style_rim_strength":_draft.style_rim_strength,"style_rim_width_mm":_draft.style_rim_width_mm}
	var after:=before.duplicate()
	if not _draft.style_rim_custom:after.style_rim_enabled=_draft.role_id=="stone"
	after.style_rim_custom=true;after.merge(values,true)
	if after==before:return
	var ranged:=values.has("style_rim_strength") or values.has("style_rim_width_mm")
	_history.create_action("Ширина рамки кромки" if values.has("style_rim_width_mm") else "Сила кромки материала" if values.has("style_rim_strength") else "Включение кромки материала",UndoRedo.MERGE_ENDS if ranged else UndoRedo.MERGE_DISABLE)
	_history.add_do_method(_set_style_rim.bind(after));_history.add_undo_method(_set_style_rim.bind(before));_history.commit_action()

func _set_style_rim(values: Dictionary) -> void:
	for field in values:_draft.set(field,values[field])
	_refresh_style_rim_controls();light_profile_previewed.emit(_draft,_id)
