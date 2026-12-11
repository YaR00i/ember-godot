@tool
extends "res://addons/animation_workshop/catalog.gd"
## Ember entry to the portable assignment catalog and the game's native clips.

const HOLD_CURRENT_FRAME := 4
const COPY_AUTHORED_POSE := 5
const ActorAnimations = preload("res://scripts/ember_actor_animations.gd")
const SeriesPreview = preload("res://addons/ember_animation/primary_series_preview.gd")
const ActorDesk = preload("res://addons/ember_animation/actor_animation_desk.gd")
const ClipPose = preload("res://addons/animation_workshop/clip_pose.gd")
const GAME_CLIPS := "res://content/animation_workshop/review/mira.tres"
const NativeExchange = preload("res://addons/ember_animation/native_blender_exchange.gd")
const MiraSlots = preload("res://scripts/ember_mira_locomotion_slots.gd")
const Clavicles = preload("res://addons/animation_workshop/humanoid_clavicles.gd")
const WristVolume = preload("res://scripts/ember_mira_wrist_volume.gd")
const MiraStopPose = preload("res://scripts/ember_mira_stop_pose.gd")
const MotionControls = preload("res://scripts/ember_mira_motion_controls.gd")
const ClipAdjustments = preload("res://addons/animation_workshop/clip_adjustments.gd")
const MIRA_FIT_LIBRARY := "mira_fitted_variants"
const FIT_VARIANT := &"ember_clip_fit_source"
const FIT_LIBRARY := &"clip_adjustment"
const FIT_PREVIEW_ID := &"clip_adjustment/clip"
const FIT_DEFAULTS := {"start": 0.0, "end": 100.0, "tempo": 100.0, "stride": 100.0}
const ClipTimeline = preload("res://addons/ember_animation/clip_timeline.gd")
const ReviewSet = preload("res://addons/animation_workshop/review_set.gd")
const ActPreview = preload("res://addons/ember_animation/act_preview_bridge.gd")
const Characters = preload("res://scripts/ember_character_library.gd")
const REVIEW_DIR := "res://content/animation_workshop/review"
const MODEL_DIR := "res://content/animation_workshop/models"
const MIRA_REVIEW := REVIEW_DIR + "/mira.tres"
const NEUTRAL_STOPS := MiraStopPose.CLIP_LIBRARY
const SLOT_COMPARE_TITLES := {"current": "Текущий", "stock": "Штатный", "candidate": "Из списка"}
const SLOT_STOCK_LOOPS := {"idle": &"idle_stowed", "walk": &"walk_adventure_stowed", "jog": &"jog_stowed", "run": &"run_stowed"}
const SLOT_PREVIEW_ID := &"slot_comparison/clip"

signal review_requested(set_path: String, model_id: String)
signal actor_game_requested(actor: String)
signal mira_slots_game_requested
signal native_clip_requested(scene: String, clip: StringName)
signal native_blender_requested(scene: String, clip: StringName, returning: bool)

const ActorItemRuntime = preload("res://addons/animation_workshop/runtime.gd")
var _actor_item_runtime: ActorItemRuntime
const FishingPreview = preload("res://scripts/ember_fishing_visual.gd")
const PreviewHerring = preload("res://content/items/fishing_herring.tres")
var _preview_catch: FishingPreview
var _actor_item_source := ""
var _actor_item_revision := ""
var _preview_starting_item := false
var _actor_source_model: PackedScene
var _actor_desk: ActorDesk
var _actor_reference: Dictionary
var _actor_library: VBoxContainer
var _actor_mode := false
var _preview_actor_id := ""
var _character_directory_state := ""
var _character_poll := 0.0
var _legacy_left: Array[Node]
var _legacy_right: Array[Node]
var _model_choice := ""
var _portable_preview: Preview
var _preview_error := ""
var _review_path := ""
var _review: ReviewSet
var _review_source: AnimationLibrary
var _review_stage: Node3D
var _review_motion: AnimationPlayer
var _review_skeleton: Skeleton3D
var _review_models: OptionButton
var _review_clip: StringName
var _catalog_scope: Button
var _catalog_all: Button
var _catalog_pack: OptionButton
var _catalog_clip_source: Label
var _catalog_empty: Label
var _catalog_cached: Dictionary = {}
var _clip_blender: Button
var _clip_return: Button
var _pose_menu: MenuButton
var _copied_pose: Animation
var _pose_source: Dictionary
var _pose_label := ""
const ReturnSelection = preload("res://addons/animation_workshop/return_selection.gd")
const ReturnPicker = preload("res://addons/ember_animation/return_body_picker.gd")
var _return_picker: ReturnPicker

var _pose_preview := {}
var _pose_confirmation: HFlowContainer
var _pose_summary: Label
var _queue_add: Button
var _queue_blender: Button
var _queue_return: Button
var _inspector_open := false
var _inspector_button: Button
var _transition_example: Button
var _inspector_children: Array[Node]
var _menu_commands: Array[Callable] = []
var _timeline: ClipTimeline
var _shown_clip: Animation
var _clip_heading: Label
var _time_label: Label
var _frame_label: Label
var _play_button: Button
var _transport_buttons: Array[Button] = []
var _raw_preview := false
var _orbit_pitch := 0.13
var _camera_pan := Vector3.ZERO
var _mouse_in_view := false
var _review_model_id: String
var _portable_clip: String
var _model_editors := {}
var _clip_exchange_jobs := {}
var _return_in_progress := false
var _slots_panel: VBoxContainer
var _slots_picker: ItemList
var _slots_blend: SpinBox
var _slots_phase: SpinBox
var _slots_phase_label: Label
var _slots_detail: Label
var _slots_pending: Label
var _slots_help: Label
var _slots_assign: Button
var _slots_restore: Button
var _slots_shared: Button
var _slots_save: Button
var _slots_off: Button
var _slots_compare_link: Button
var _slots_history := UndoRedo.new()
var _slots_saved: AnimationLibrary
var _slots_draft: AnimationLibrary
var _slot_compare_bar: HFlowContainer
var _slot_compare_tabs: Dictionary = {}
var _slot_compare_mode := ""
var _slot_compare_title := ""
var _slot_choice: Dictionary = {}
var _slot_compare_phase := 0.0
var _slot_reference: StringName
var _slot_stage: Node3D
var _slot_motion: AnimationPlayer
var _slot_skeleton: Skeleton3D
var _arm_fit_button: Button
var _arm_fit_bar: VBoxContainer
const ActorArmSpacing = preload("res://scripts/ember_actor_arm_spacing.gd")
var _actor_fit_row: HFlowContainer
var _actor_fit_angle: SpinBox
var _held_fit_row: Container
var _held_choice: OptionButton
var _held_lift: SpinBox
var _held_spread: SpinBox
var _held_stability: SpinBox
var _held_slot := &""
var _held_library: AnimationLibrary
var _arm_fit_angle: SpinBox
var _arm_fit_original: CheckBox
var _arm_fit_copy: Button
var _fit_fields: Dictionary = {}
var _fit_reverse: CheckBox
var _fit_mirror: CheckBox
var _fit_in_place: CheckBox
var _fit_refresh: Timer
var _fit_source_id: StringName
var _fit_motion: AnimationPlayer
var _fit_time_map := Vector2(0.0, 1.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_slots_history):
		_slots_history.free()


func _ready() -> void:
	var skin = preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")
	theme = skin.build(EditorInterface.get_editor_theme() if Engine.is_editor_hint() else null)
	if Engine.is_editor_hint():
		ui_scale = EditorInterface.get_editor_scale()
	super._ready()
	var background := ColorRect.new()
	background.color = Color("212226")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	move_child(background, 0)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content.add_theme_constant_override("separation", 8)
	var preview_settings := VBoxContainer.new()
	_assignment_panel.add_child(preview_settings)
	_assignment_panel.move_child(preview_settings, 0)
	for control in _profile_preview_controls:
		control.reparent(preview_settings, false)
	status.reparent(preview_settings, false)
	_inspector_children.assign(_assignment_panel.get_children())
	_build_mira_slots()
	_build_workbench()
	for control in sequence.transport.get_children():
		if control is Button and control.text == "Добавить клип":
			control.hide()
		elif control is Button and control.text == "Заменить строку":
			control.text = "Заменить из списка"
	_transition_example = button(sequence.transport, "Пример Миры", open_mira_transitions)
	_transition_example.tooltip_text = "Бег Миры → остановка Mixamo → ожидание."
	sequence.clips.custom_minimum_size.y = 92 * ui_scale
	var floor_controls := _preview_pin.get_parent() as Control
	var floor_button := button(sequence, "Пол и опора", func(): floor_controls.visible = not floor_controls.visible)
	sequence.move_child(floor_button, floor_controls.get_index())
	floor_controls.hide()
	_apply_button.theme_type_variation = &"WorkshopPrimaryButton"
	_save_button.theme_type_variation = &"WorkshopPrimaryButton"
	get_viewport().size_changed.connect(_queue_layout)
	visibility_changed.connect(_catalog_visibility_changed)
	_reset_view()
	refresh_libraries()
	_start_raw_clip(0.0, false)
	_update_transport()
	_sync_arm_fit()
	_install_actor_desk()


func _build_workbench() -> void:
	var header := _workspace_header
	var heading := header.get_child(0) as Label
	heading.text = "Анимации"
	heading.custom_minimum_size.x = 100 * ui_scale
	header.get_child(1).hide()
	_character_import_button.hide()
	var library_panel := clips.get_parent() as VBoxContainer
	library_panel.add_theme_constant_override("separation", 8)
	library_panel.get_child(0).hide()
	libraries.hide()
	library_panel.custom_minimum_size.x = 220 * ui_scale
	_clip_panel.name = "Каталог"
	clip_filter.placeholder_text = "Поиск по всем пакам…"
	var sections := row(library_panel)
	library_panel.move_child(sections, clip_filter.get_index())
	var group := ButtonGroup.new()
	_catalog_all = button(sections, "Все клипы", _filter_catalog.bind(false))
	_catalog_scope = button(sections, "Мои варианты", _filter_catalog.bind(true))
	for tab: Button in [_catalog_all, _catalog_scope]:
		tab.toggle_mode = true
		tab.button_group = group
		tab.theme_type_variation = &"WorkshopSegmentButton"
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
	_catalog_all.button_pressed = true
	clips.clear()
	_catalog_pack = option(library_panel, [])
	_catalog_pack.clip_text = true
	library_panel.move_child(_catalog_pack, clip_filter.get_index() + 1)
	_catalog_pack.item_selected.connect(func(_index): _refresh_clip_list())
	_catalog_empty = label(library_panel, "")
	_catalog_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	library_panel.move_child(_catalog_empty, clips.get_index())
	_catalog_empty.hide()
	_catalog_clip_source = label(library_panel, "")
	_catalog_clip_source.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	library_panel.move_child(_catalog_clip_source, clips.get_index() + 1)
	_clip_commands.hide()
	_library_commands.hide()
	caption.hide()

	var fill := Control.new()
	fill.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(fill)
	_review_models = option(header, [])
	_review_models.size_flags_horizontal = SIZE_SHRINK_END
	_review_models.custom_minimum_size.x = 176 * ui_scale
	_review_models.tooltip_text = "Модель в окне просмотра"
	_review_models.item_selected.connect(_select_model)
	_inspector_button = button(header, "Свойства", func():
		_inspector_open = not _inspector_open
		_update_assignment_visibility()
		_queue_layout()
		if _compact and _inspector_open: _show_compact_panel(_assignment_panel))
	_inspector_button.focus_mode = Control.FOCUS_NONE
	var appearance := MenuButton.new()
	appearance.text = "Внешность ▾"
	header.add_child(appearance)
	var appearance_menu := appearance.get_popup()
	appearance_menu.add_item("Редактировать модель в Blender", 0)
	appearance_menu.add_item("Обновить модель из Blender", 1)
	appearance_menu.add_item("Настройки персонажа в Godot", 2)
	appearance_menu.add_item("Открыть сцену модели", 3)
	appearance_menu.id_pressed.connect(_appearance_command)
	var play_island := button(header, "Остров · тест", func(): _preview_game() if _actor_mode else _preview_mira_slots())
	play_island.tooltip_text = "Открыть остров с Мирой и сохранёнными слотами. Игровое сохранение не используется."
	var tools := MenuButton.new()
	tools.text = "⋯"
	tools.tooltip_text = "Команды библиотеки и предпросмотра"
	tools.custom_minimum_size.x = 38 * ui_scale
	header.add_child(tools)
	tools.about_to_popup.connect(_fill_tools_menu.bind(tools.get_popup()))
	tools.get_popup().id_pressed.connect(func(id: int): _menu_commands[id].call())

	_camera_commands.hide()
	_viewport_box.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_viewport_box.gui_input.connect(_view_input)
	_viewport_box.mouse_exited.connect(func(): _mouse_in_view = false)
	_viewport_box.mouse_entered.connect(func(): _mouse_in_view = true)
	var view_bar := row(_preview_panel)
	_preview_panel.move_child(view_bar, 0)
	_clip_heading = label(view_bar, "")
	_clip_heading.size_flags_horizontal = SIZE_EXPAND_FILL
	_clip_heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var frame_view := button(view_bar, "Кадрировать", _reset_view)
	frame_view.focus_mode = Control.FOCUS_NONE
	frame_view.tooltip_text = "Вернуть исходный ракурс"
	var hint := label(_preview_panel, "ЛКМ — вращать    СКМ — сдвигать    Колесо — приблизить")
	hint.add_theme_color_override("font_color", Color("aaa6aa"))
	hint.add_theme_font_size_override("font_size", roundi(12 * ui_scale))
	_preview_panel.move_child(hint, _viewport_box.get_index() + 1)
	_build_transport()
	_build_slot_comparison()
	var actions := flow(_preview_panel)
	_preview_panel.move_child(actions, _slot_compare_bar.get_index() + 1)
	_clip_blender = button(actions, "Перейти в Blender", _exchange_library_clip.bind(false))
	_clip_blender.tooltip_text = "Открыть в Blender исходный клип, выбранный в библиотеке."
	_clip_return = button(actions, "Вернуть из Blender", _exchange_library_clip.bind(true))
	_pose_menu = MenuButton.new()
	_pose_menu.text = "Перенос позы ▾"
	actions.add_child(_pose_menu)
	_pose_menu.get_popup().about_to_popup.connect(_build_pose_menu)
	_pose_menu.get_popup().id_pressed.connect(_choose_pose_command)
	_queue_add = button(actions, "В очередь", _add_preview_to_queue)
	_build_arm_fit(actions)

	_pose_confirmation = flow(_preview_panel)
	_preview_panel.move_child(_pose_confirmation, actions.get_index() + 1)
	_pose_summary = label(_pose_confirmation, "")
	button(_pose_confirmation, "Применить", _finish_pose_preview.bind(true))
	button(_pose_confirmation, "Отмена", _finish_pose_preview.bind(false))
	_pose_confirmation.hide()

	var queue_header := flow(_preview_panel)
	_preview_panel.move_child(queue_header, sequence.get_index())
	transition_mode.reparent(queue_header, false)
	transition_mode.text = "Очередь переходов"
	transition_mode.tooltip_text = "Показать очередь под просмотром, рядом со слотами."
	var queue_edit := flow(sequence)
	sequence.move_child(queue_edit, sequence.clips.get_index() + 1)
	_queue_blender = button(queue_edit, "Строку в Blender", _exchange_queue_clip.bind(false))
	_queue_return = button(queue_edit, "Вернуть в строку", _exchange_queue_clip.bind(true))
	_queue_blender.tooltip_text = "Редактировать копию клипа этой строки. Переходы и назначение слота сохранятся."
	_update_workspace()


func _fill_tools_menu(popup: PopupMenu) -> void:
	popup.clear()
	_menu_commands.clear()
	_add_menu_action(popup, "Создать персонажа", open_new_act_character)
	var mode_label := "Подгонка и переходы" if _actor_mode else "Существа и слоты"
	_add_menu_action(popup, mode_label, func(): _set_actor_mode(not _actor_mode))
	popup.add_separator()
	_add_menu_action(popup, "Путь к Blender…", func(): _file("blender_path"))
	if _review == null:
		for control in _library_commands.get_children() + _clip_commands.get_children():
			if not control is Button or control.text.contains("Blender"): continue
			_add_menu_action(popup, control.text, func(): control.pressed.emit(), control.disabled)
		_add_menu_action(popup, _character_import_button.text, func(): _character_import_button.pressed.emit())
	else:
		_add_menu_action(popup, "Проверить в игре", _preview_game, _review_motion == null)
		_add_menu_action(popup, "Открыть на шкале Godot", func(): native_clip_requested.emit(_review.editor_scene, _review_clip), _review_motion == null)
	popup.add_separator()
	_add_menu_action(popup, "Добавить клип в очередь", _queue_selected_clip, not has_source())
	if _review == null:
		_add_menu_action(popup, "Воспроизвести назначение", func():
			_raw_preview = false
			play_selected(), not has_source())


func _add_menu_action(popup: PopupMenu, title: String, callback: Callable, disabled := false) -> void:
	var id := _menu_commands.size()
	_menu_commands.append(callback)
	popup.add_item(title, id)
	popup.set_item_disabled(popup.get_item_index(id), disabled)


func _show_compact_panel(panel: Control) -> void:
	if panel.get_parent() != _compact_tabs: return
	var tab := _compact_tabs.get_tab_idx_from_control(panel)
	if tab >= 0: _compact_tabs.current_tab = tab


func _update_workspace() -> void:
	_inspector_button.visible = not _actor_mode and _review == null
	_update_assignment_visibility()


func _apply_transition_layout(_restore := false) -> void:
	_update_assignment_visibility()


func _workspace_padding() -> float:
	return 12.0


func _compact_threshold() -> float:
	return 1090.0


func _build_transport() -> void:
	var controls := row(_preview_panel)
	_preview_panel.move_child(controls, _viewport_box.get_index() + 2)
	var time := label(controls, "")
	time.custom_minimum_size.x = 105 * ui_scale
	_time_label = time
	var group := row(controls)
	group.size_flags_horizontal = SIZE_EXPAND_FILL
	group.alignment = BoxContainer.ALIGNMENT_CENTER
	_transport_button(group, "|◀", "В начало · Home", _seek_boundary.bind(false))
	_transport_button(group, "‹", "Назад на кадр · ←", _step_clip.bind(-1))
	_play_button = _transport_button(group, "▶", "Воспроизвести / пауза · Пробел", _toggle_transport)
	_play_button.theme_type_variation = &"WorkshopPrimaryButton"
	_transport_button(group, "›", "Вперёд на кадр · →", _step_clip.bind(1))
	_transport_button(group, "▶|", "В конец · End", _seek_boundary.bind(true))
	_frame_label = label(controls, "")
	_frame_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_frame_label.custom_minimum_size.x = 105 * ui_scale
	_timeline = ClipTimeline.new()
	_timeline.seek_requested.connect(_seek_clip)
	_preview_panel.add_child(_timeline)
	_preview_panel.move_child(_timeline, controls.get_index() + 1)


func _transport_button(group: Control, title: String, help: String, callback: Callable) -> Button:
	var control := Button.new()
	control.text = title
	control.tooltip_text = help
	control.focus_mode = Control.FOCUS_NONE
	control.custom_minimum_size = Vector2(38, 29) * ui_scale
	control.pressed.connect(callback)
	group.add_child(control)
	_transport_buttons.append(control)
	return control


func _build_arm_fit(view_bar: Control) -> void:
	_arm_fit_button = button(view_bar, "Подогнать клип", _toggle_arm_fit)
	_arm_fit_button.focus_mode = Control.FOCUS_NONE
	_arm_fit_bar = VBoxContainer.new()
	_fit_refresh = Timer.new()
	_fit_refresh.wait_time = 0.06
	_fit_refresh.one_shot = true
	_fit_refresh.timeout.connect(_sync_arm_fit)
	_arm_fit_bar.add_child(_fit_refresh)
	_preview_panel.add_child(_arm_fit_bar)
	_preview_panel.move_child(_arm_fit_bar, _slot_compare_bar.get_index() + 1)
	_actor_fit_row = flow(_arm_fit_bar)
	label(_actor_fit_row, "Развод рук персонажа, °")
	_actor_fit_angle = spin(_actor_fit_row, 0.0, 30.0, 1.0)
	_actor_fit_angle.min_value = -30.0
	_actor_fit_angle.tooltip_text = "Поправка для свободных рук выбранного персонажа во всех движениях. Записывается кнопкой «Сохранить назначения»."
	_actor_fit_angle.value_changed.connect(func(degrees: float): _actor_desk.edit_arm_spacing(degrees))
	_actor_fit_row.hide()
	_held_fit_row = flow(_arm_fit_bar)
	label(_held_fit_row, "Хват в движении")
	_held_choice = OptionButton.new()
	_held_fit_row.add_child(_held_choice)
	_held_choice.item_selected.connect(func(index: int):
		_held_slot = StringName(_held_choice.get_item_metadata(index))
		_sync_held_fit())
	label(_held_fit_row, "Подъём вперёд, °")
	_held_lift = spin(_held_fit_row, 0.0, 45.0, 1.0)
	label(_held_fit_row, "Отведение вбок, °")
	_held_spread = spin(_held_fit_row, 0.0, 45.0, 1.0)
	label(_held_fit_row, "Стабилизация, %")
	_held_stability = spin(_held_fit_row, 0.0, 100.0, 1.0)
	_held_stability.tooltip_text = "Насколько удерживать направление руки из стойки, когда корпус наклоняется и раскачивается."
	_held_stability.value_changed.connect(_edit_held_fit)
	for field in [_held_lift, _held_spread]:
		field.min_value = -45.0
		field.tooltip_text = "Поправка ведущей руки для этого персонажа и предмета. Для ходьбы и бега сохраняется раздельно через «Сохранить назначения»."
		field.value_changed.connect(_edit_held_fit)
	_held_fit_row.hide()
	var time_bar := flow(_arm_fit_bar)
	_fit_fields.start = _fit_spin(time_bar, "Начало, %", 0.0, 0.0, 99.0, "Начало сохраняемого участка клипа.")
	_fit_fields.end = _fit_spin(time_bar, "Конец, %", 100.0, 1.0, 100.0, "Конец сохраняемого участка клипа.")
	_fit_fields.tempo = _fit_spin(time_bar, "Темп, %", 100.0, 50.0, 150.0, "100% — исходная скорость анимации.")
	_fit_fields.stride = _fit_spin(time_bar, "Длина шага, %", 100.0, 75.0, 125.0, "Длина шага вперёд и назад с сохранением высоты стоп. Для ходьбы и бега.")
	var pose_bar := flow(_arm_fit_bar)
	_arm_fit_angle = _fit_spin(pose_bar, "Развод рук, °", 0.0, -30.0, 30.0, "Только для варианта этого клипа. Минус приближает руки к бокам, плюс разводит.")
	_fit_reverse = check(pose_bar, "В обратную сторону")
	_fit_reverse.tooltip_text = "Сохранить движение от конца к началу. Взятие предмета становится отпусканием."
	_fit_reverse.toggled.connect(func(_value): _sync_arm_fit())
	_fit_mirror = check(pose_bar, "Зеркало")
	_fit_mirror.tooltip_text = "Поменять левую и правую стороны скелета."
	_fit_mirror.toggled.connect(func(_value): _sync_arm_fit())
	_fit_in_place = check(pose_bar, "На месте")
	_fit_in_place.tooltip_text = "Убрать суммарный ход по земле. Вертикальное движение сохраняется."
	_fit_in_place.toggled.connect(func(_value): _sync_arm_fit())
	_arm_fit_original = check(pose_bar, "Показать без подгонки")
	_arm_fit_original.tooltip_text = "Сравнить с исходным клипом в том же месте шкалы."
	_arm_fit_original.toggled.connect(func(_value): _sync_arm_fit())
	_arm_fit_copy = button(pose_bar, "Сохранить вариант", _save_arm_fit_variant)
	_arm_fit_copy.theme_type_variation = &"WorkshopPrimaryButton"
	_arm_fit_bar.hide()


func _sync_actor_arm_spacing() -> void:
	if not is_instance_valid(_actor_fit_row): return
	_actor_fit_row.visible = _actor_mode and is_instance_valid(_actor_desk) and _actor_desk.draft != null and _actor_desk.entity.get("family") == "vroid"
	if not _actor_fit_row.visible: return
	var degrees: float = _actor_desk.draft.arm_spacing_for(_actor_desk.entity.id)
	_actor_fit_angle.set_value_no_signal(degrees)
	if _actor_desk.entity.id == _preview_actor_id and is_instance_valid(_review_skeleton):
		ActorArmSpacing.configure(_review_skeleton, _review_motion, degrees)


func _held_context() -> String:
	return "walk" if _actor_desk.slot == "walk" else "run"


func _edit_held_fit(_value: float) -> void:
	if _held_fit_row.visible and not _held_slot.is_empty():
		_actor_desk.edit_held_fit(_held_slot, _held_context(), Vector3(_held_lift.value, _held_spread.value, _held_stability.value))


func _sync_held_fit() -> void:
	if not is_instance_valid(_held_fit_row): return
	var rt := _actor_item_runtime
	_held_fit_row.visible = _actor_mode and _preview_starting_item and is_instance_valid(rt) and _actor_desk.slot in ["walk", "jog", "run"]
	if not _held_fit_row.visible:
		if is_instance_valid(rt): rt.preview_motion_stance(&"")
		_held_library = null
		return
	if _held_library != rt.library:
		_held_library = rt.library
		_held_choice.clear()
		_held_choice.add_item("В ножнах")
		_held_choice.set_item_metadata(0, "")
		for id in rt.library.get_animation_list():
			var data := Action.settings(rt.library.get_animation(id))
			if data.get("slot") != "held": continue
			_held_choice.add_item(String(data.get("title", id)))
			var index := _held_choice.item_count - 1
			_held_choice.set_item_metadata(index, id)
			if id == _held_slot: _held_choice.select(index)
		_held_slot = StringName(_held_choice.get_item_metadata(_held_choice.selected))
	var ctx := _held_context()
	rt.held_motion_fits = _actor_desk.draft.held_fits_for(_actor_desk.entity.id)
	rt.set_context(ctx)
	rt.preview_motion_stance(_held_slot)
	var angles: Vector3 = rt.held_motion_fits.get(String(_held_slot), {}).get(ctx, Vector3.ZERO)
	_held_lift.set_value_no_signal(angles.x)
	_held_spread.set_value_no_signal(angles.y)
	_held_stability.set_value_no_signal(angles.z)
	_held_stability.editable = not _held_slot.is_empty()
	_held_lift.editable = not _held_slot.is_empty()
	_held_spread.editable = not _held_slot.is_empty()


func _fit_spin(parent: Control, caption: String, value: float, minimum: float, maximum: float, help: String) -> SpinBox:
	label(parent, caption)
	var field := spin(parent, value, maximum, 1.0)
	field.min_value = minimum
	field.tooltip_text = help
	field.value_changed.connect(func(_value): _queue_clip_fit())
	return field


func _queue_clip_fit() -> void:
	_fit_refresh.start()


func _toggle_arm_fit() -> void:
	_sync_held_fit()
	_arm_fit_bar.visible = not _arm_fit_bar.visible
	_sync_arm_fit()


func _clear_arm_fit() -> void:
	if is_instance_valid(_fit_motion) and _fit_motion.has_animation_library(FIT_LIBRARY):
		if _fit_motion.assigned_animation == FIT_PREVIEW_ID:
			_fit_motion.stop()
			if _fit_motion.has_animation(_fit_source_id): _fit_motion.assigned_animation = _fit_source_id
		_fit_motion.remove_animation_library(FIT_LIBRARY)
	_fit_motion = null
	_fit_time_map = Vector2(0.0, 1.0)


func _reset_arm_fit() -> void:
	_sync_actor_arm_spacing()
	if not is_instance_valid(_arm_fit_angle): return
	_fit_refresh.stop()
	_clear_arm_fit()
	for id in FIT_DEFAULTS:
		_fit_fields[id].set_value_no_signal(FIT_DEFAULTS[id])
		_fit_fields[id].get_line_edit().text = str(FIT_DEFAULTS[id])
	_arm_fit_angle.set_value_no_signal(0.0)
	_arm_fit_angle.get_line_edit().text = "0"
	_fit_reverse.set_pressed_no_signal(false)
	_fit_mirror.set_pressed_no_signal(false)
	_fit_in_place.set_pressed_no_signal(false)
	_arm_fit_original.set_pressed_no_signal(false)
	_update_fit_assignment(false)


func _fit_options() -> Dictionary:
	return {"start": _fit_fields.start.value, "end": _fit_fields.end.value,
		"tempo": _fit_fields.tempo.value, "stride": _fit_fields.stride.value,
		"arms": _arm_fit_angle.value, "reverse": _fit_reverse.button_pressed, "mirror": _fit_mirror.button_pressed, "in_place": _fit_in_place.button_pressed}


func _fit_has_changes(options: Dictionary) -> bool:
	return options.start > 0.0 or options.end < 100.0 or options.tempo != 100.0 or options.stride != 100.0 or not is_zero_approx(options.arms) or options.get("reverse", false) or options.mirror or options.in_place


func _flush_fit_fields() -> void:
	for control: SpinBox in _fit_fields.values() + [_arm_fit_angle]:
		control.apply()


func _update_fit_assignment(fitted: bool) -> void:
	_slots_assign.text = "Назначить подгонку" if fitted else "Назначить этот клип"
	_slots_assign.tooltip_text = "Перенести текущую подгонку в слот. Затем нажми «Сохранить слоты»." if fitted else ""


func _fit_source() -> Dictionary:
	if is_instance_valid(sequence.playing): return {}
	if not _slot_compare_mode.is_empty():
		if not is_instance_valid(_slot_motion) or not _slot_motion.has_animation(SLOT_PREVIEW_ID): return {}
		return {"motion": _slot_motion, "id": SLOT_PREVIEW_ID, "clip": _slot_motion.get_animation(SLOT_PREVIEW_ID),
			"skeleton": _slot_skeleton, "avatar": _slot_stage, "title": _slot_choice.title,
			"library": _slot_choice.get("library", "Мира"), "model": "Мира"}
	var preview := _playback_stage()
	var motion := _review_motion if _review != null else preview.motion
	var id := _review_clip if _review != null else StringName(picked)
	if not is_instance_valid(motion) or not motion.has_animation(id) or not _preview_error.is_empty(): return {}
	var clip := motion.get_animation(id)
	var pack := _review.title if _review != null else String(Profile.read(library).get("title", ""))
	var model := _review_model_id if _review != null else (_review_models.get_item_text(_review_models.selected) if not _model_choice.is_empty() else pack)
	return {"motion": motion, "id": id, "clip": clip, "title": clip_title(clip, id), "library": pack,
		"model": model, "skeleton": _review_skeleton if _review != null else preview.skeleton,
		"avatar": _review_stage if _review != null else preview.avatar}


func _fit_build(source: Dictionary, options: Dictionary) -> Dictionary:
	var motion := source.motion as AnimationPlayer
	var skeleton := source.skeleton as Skeleton3D
	var path := motion.get_node(motion.root_node).get_path_to(skeleton)
	return ClipAdjustments.build(source.clip, skeleton, path, options)


func _sync_arm_fit() -> void:
	if not is_instance_valid(_arm_fit_bar): return
	_fit_refresh.stop()
	var source := _fit_source()
	var options := _fit_options()
	var changed := _fit_has_changes(options)
	_arm_fit_button.disabled = source.is_empty()
	_arm_fit_copy.disabled = source.is_empty()
	_arm_fit_copy.tooltip_text = "Записать подгонку показанного клипа в «Мои варианты»."
	_update_fit_assignment(_arm_fit_bar.visible and changed and not source.is_empty())
	var showing := is_instance_valid(_fit_motion) and _fit_motion.assigned_animation == FIT_PREVIEW_ID
	var motion := source.get("motion") as AnimationPlayer
	var play := is_instance_valid(motion) and motion.is_playing()
	var source_time := motion.current_animation_position if is_instance_valid(motion) else 0.0
	var was_reversed := showing and _fit_time_map.y < 0.0
	var at_start := is_zero_approx(source_time)
	if showing: source_time = _fit_time_map.x + source_time * _fit_time_map.y
	var wanted := _arm_fit_bar.visible and changed and not _arm_fit_original.button_pressed and not source.is_empty()
	if not wanted:
		_clear_arm_fit()
		if showing and not source.is_empty(): _start_raw_clip(source_time, play)
		return
	var result := _fit_build(source, options)
	_clear_arm_fit()
	if result.get("clip") == null:
		_feedback(result.error)
		if showing: _start_raw_clip(source_time, play)
		return
	var temporary := AnimationLibrary.new()
	if _review != null and _slot_compare_mode.is_empty():
		result.clip.set_meta(MotionControls.NATIVE_PREVIEW_CLIP, _review_clip)
	temporary.add_animation(&"clip", result.clip)
	_fit_motion = motion
	_fit_source_id = source.id
	_fit_time_map = Vector2(result.start, result.tempo)
	_fit_motion.add_animation_library(FIT_LIBRARY, temporary)
	var at := clampf((source_time - result.start) / result.tempo, 0.0, result.clip.length)
	if at_start and was_reversed != bool(options.reverse): at = 0.0
	_start_raw_clip(at, play)


func _save_arm_fit_variant() -> void:
	_flush_fit_fields()
	var options := _fit_options()
	if not _fit_has_changes(options):
		_feedback("Измени параметры подгонки, чтобы сохранить вариант.")
		return
	var portable := _review == null and _slot_compare_mode.is_empty()
	if portable and form_dirty and not apply_fields(): return
	var source := _fit_source()
	if source.is_empty(): return
	var result := _fit_build(source, options)
	var fitted := result.get("clip") as Animation
	if fitted == null:
		_feedback(result.error)
		return
	if _actor_mode:
		_actor_desk.create_variant(fitted, _model_choice, options.reverse)
		return
	if not portable:
		_save_mira_fit_variant(source, fitted, options)
		return
	if _playback_stage() != stage:
		var root := stage.motion.get_node(stage.motion.root_node)
		var source_root: Node = source.motion.get_node(source.motion.root_node)
		fitted = ReviewSet._adapt_clip(fitted, source.skeleton, stage.skeleton, source_root.get_path_to(source.skeleton), root.get_path_to(stage.skeleton))
	if fitted == null:
		_feedback(result.error if not result.error.is_empty() else "Клип не удалось связать со скелетом библиотеки.")
		return
	var next := library.duplicate() as AnimationLibrary
	var id := _add_fitted_variant(next, fitted, picked, source, options)
	if not _write_library(next): return
	_reset_arm_fit()
	picked = id
	_commit(next, "Добавить вариант клипа")
	_mark_library_saved()
	_reveal_fitted_variant(fitted.resource_name)


func _add_fitted_variant(target: AnimationLibrary, fitted: Animation, key: String, source: Dictionary, options: Dictionary) -> String:
	var adjustment := "руки %d°" % roundi(options.arms) if not is_zero_approx(options.arms) else "вариант"
	if options.get("reverse", false): adjustment += " · обратно"
	var title := "%s · %s · %s" % [source.title, adjustment, source.model]
	var id := key + "_variant"
	var unique_id := id
	var suffix := 2
	var same_library: bool = library != null and Profile.read(library).get("id") == Profile.read(target).get("id")
	while target.has_animation(unique_id) or (same_library and library.has_animation(unique_id)):
		unique_id = "%s_%d" % [id, suffix]
		suffix += 1
	if suffix > 2: title += " " + str(suffix - 1)
	fitted.resource_name = title
	fitted.set_meta(FIT_VARIANT, source.title)
	var settings := Action.settings(fitted).duplicate()
	if not settings.is_empty():
		settings.title = title
		fitted.set_meta(Action.META, settings)
	target.add_animation(unique_id, fitted)
	return unique_id


func _save_mira_fit_variant(source: Dictionary, fitted: Animation, options: Dictionary) -> void:
	var path := Profile.USER_DIR.path_join(MIRA_FIT_LIBRARY + ".tres")
	var target := ResourceLoader.load(path, "AnimationLibrary", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary if FileAccess.file_exists(path) else null
	if target == null:
		var template := load(NEUTRAL_STOPS) as AnimationLibrary
		if template == null:
			_feedback("Не найдена библиотека скелета Миры.")
			return
		target = AnimationLibrary.new()
		var profile := Profile.read(template).duplicate(true)
		profile.id = MIRA_FIT_LIBRARY
		profile.title = "Мира · варианты подгонки"
		for id in profile.contexts.values():
			if template.has_animation(id) and not target.has_animation(id):
				target.add_animation(id, template.get_animation(id))
		target.set_meta(Profile.META, profile)
	var extra_stage := not is_instance_valid(_slot_stage)
	if not _open_slot_comparison():
		_feedback("Игровая модель Миры недоступна.")
		return
	var source_root: Node = source.motion.get_node(source.motion.root_node)
	var target_root := _slot_motion.get_node(_slot_motion.root_node)
	var adapted := ReviewSet._adapt_clip(fitted, source.skeleton, _slot_skeleton,
		source_root.get_path_to(source.skeleton), target_root.get_path_to(_slot_skeleton))
	var saved_id := ""
	if adapted != null:
		# Native equipment controllers are added only in the game preview.
		for track in range(adapted.get_track_count() - 1, -1, -1):
			if not NativeExchange.Exchange.bone_track(adapted, track, _slot_skeleton, target_root):
				adapted.remove_track(track)
		if adapted.has_meta(Action.META): adapted.remove_meta(Action.META)
		if adapted.has_meta(&"ember_action"): adapted.remove_meta(&"ember_action")
		var key := String(source.title).strip_edges().validate_node_name().replace(" ", "_")
		var id := _add_fitted_variant(target, adapted, key, source, options)
		if _write_library(target, _slot_skeleton):
			saved_id = id
	else:
		_feedback("Не удалось перенести вариант на игровой скелет Миры.")
	if extra_stage: _close_slot_comparison()
	if saved_id.is_empty(): return
	_catalog_cached.erase(path)
	if library_file == path:
		# The variant is already on disk. Preserve any other draft edits.
		library.add_animation(saved_id, adapted)
		baseline.add_animation(saved_id, adapted)
		_refresh_portable_preview()
	refresh_libraries()
	_reveal_fitted_variant(adapted.resource_name, path, saved_id)


func _reveal_fitted_variant(title: String, path := "", id := "") -> void:
	clip_filter.clear()
	_catalog_pack.select(0)
	_filter_catalog(true)
	if path.is_empty():
		clips.ensure_current_is_visible()
	else:
		for index in clips.item_count:
			var entry: Dictionary = clips.get_item_metadata(index)
			if entry.id == id and entry.path == path:
				clips.get_v_scroll_bar().value = clips.get_item_rect(index).position.y
				break
	_feedback("«%s» сохранён в «Моих вариантах»." % title)


func _ground_preview(motion: AnimationPlayer, id: StringName, avatar: Node3D, skeleton: Skeleton3D) -> void:
	if not is_instance_valid(avatar) or not is_instance_valid(skeleton): return
	var clip := motion.get_animation(id)
	if avatar.get_meta(&"_opening_pose_clip", 0) == clip.get_instance_id(): return
	motion.seek(0.0, true)
	skeleton.force_update_all_bone_transforms()
	preview_surface.ground_opening_pose(avatar, skeleton)
	avatar.set_meta(&"_opening_pose_clip", clip.get_instance_id())


func _timeline_motion() -> AnimationPlayer:
	if is_instance_valid(_fit_motion): return _fit_motion
	if is_instance_valid(_slot_motion): return _slot_motion
	if is_instance_valid(sequence.playing): return sequence.playing
	if not _preview_error.is_empty(): return null
	return _review_motion if _review != null else _playback_stage().motion


func _timeline_clip_id() -> StringName:
	if is_instance_valid(_fit_motion): return FIT_PREVIEW_ID
	if is_instance_valid(_slot_motion): return SLOT_PREVIEW_ID
	return sequence.playing.assigned_animation if is_instance_valid(sequence.playing) else _review_clip if _review != null else StringName(picked)


func _selected_animation() -> Animation:
	var motion := _timeline_motion()
	var id := _timeline_clip_id()
	return motion.get_animation(id) if is_instance_valid(motion) and motion.has_animation(id) else null


func _start_raw_clip(at: float, play: bool) -> void:
	if is_instance_valid(_fit_motion):
		var source := _fit_source()
		_fit_motion.play(FIT_PREVIEW_ID)
		_ground_preview(_fit_motion, FIT_PREVIEW_ID, source.avatar, source.skeleton)
		_fit_motion.seek(at, true)
		if not play: _fit_motion.pause()
		_update_transport()
		return
	if is_instance_valid(_slot_motion):
		if not _slot_motion.has_animation(SLOT_PREVIEW_ID): return
		_slot_motion.play(SLOT_PREVIEW_ID)
		_ground_preview(_slot_motion, SLOT_PREVIEW_ID, _slot_stage, _slot_skeleton)
		_slot_motion.seek(at, true)
		if not play: _slot_motion.pause()
		_update_transport()
		return
	if _review != null:
		if not is_instance_valid(_review_motion): return
		if _review_motion.assigned_animation == _review_clip: _apply_review_pose(at, play)
		else: _start_review_clip(at, play)
		return
	var playback := _playback_stage()
	var motion := playback.motion
	var id := StringName(picked)
	if not is_instance_valid(motion) or not motion.has_animation(id): return
	if not _raw_preview or motion.assigned_animation != id:
		playback.assignments.cancel()
		motion.stop()
	_raw_preview = true
	motion.play(id)
	_ground_preview(motion, id, playback.avatar, playback.skeleton)
	motion.seek(clampf(at, 0.0, motion.get_animation(id).length), true)
	if not play: motion.pause()
	_update_transport()


func _toggle_transport() -> void:
	if is_instance_valid(sequence.playing):
		sequence.toggle_pause()
		_update_transport()
		return
	var motion := _timeline_motion()
	var clip := _selected_animation()
	if clip == null: return
	var active := motion.assigned_animation == _timeline_clip_id() and (_review != null or _raw_preview or is_instance_valid(_slot_motion) or is_instance_valid(_fit_motion))
	if active and motion.is_playing():
		motion.pause()
	else:
		var time := motion.current_animation_position if active else 0.0
		_start_raw_clip(0.0 if time >= clip.length - 0.0001 else time, true)
	_update_transport()


func _seek_clip(time: float) -> void:
	var clip := _selected_animation()
	if clip == null: return
	# AnimationPlayer wraps an exact end seek on looped clips.
	if clip.loop_mode != Animation.LOOP_NONE:
		time = minf(time, maxf(0.0, clip.length - 0.000001))
	if is_instance_valid(sequence.playing):
		sequence.scrub(time)
	else:
		_start_raw_clip(time, false)
	_update_transport()


func _seek_boundary(end: bool) -> void:
	var clip := _selected_animation()
	if clip != null: _seek_clip(clip.length if end else 0.0)


func _step_clip(direction: int) -> void:
	var clip := _selected_animation()
	if clip == null: return
	var at := _timeline.playhead
	var step := _timeline.frame_step
	var frame := floorf(at / step + 0.0001) if direction > 0 else ceilf(at / step - 0.0001)
	_seek_clip(clampf((frame + direction) * step, 0.0, clip.length))


func _update_transport() -> void:
	if not is_instance_valid(_timeline): return
	var motion := _timeline_motion()
	var clip := _selected_animation()
	if clip != _shown_clip:
		_shown_clip = clip
		_timeline.set_clip(clip)
	for control in _transport_buttons: control.disabled = clip == null
	var displayed := clip != null and motion.assigned_animation == _timeline_clip_id()
	var at := motion.current_animation_position if displayed else 0.0
	_timeline.set_time(at)
	_time_label.text = "%.2f / %.2f с" % [at, _timeline.duration] if clip != null else ""
	_frame_label.text = "Кадр %d / %d" % [roundi(at / _timeline.frame_step), ceili(_timeline.duration / _timeline.frame_step)] if clip != null else ""
	_play_button.text = "Ⅱ" if displayed and motion.is_playing() else "▶"
	var title := String(_timeline_clip_id()).replace("_", " ")
	if is_instance_valid(_slot_motion):
		title = _slot_compare_title + (" · предпросмотр подгонки" if is_instance_valid(_fit_motion) else "")
	elif is_instance_valid(_fit_motion):
		title = clip_title(_fit_motion.get_animation(_fit_source_id), _fit_source_id) + " · подгонка"
	elif is_instance_valid(sequence.playing) and sequence.current_index >= 0:
		title = sequence._active_entries[sequence.current_index].title
	elif clip != null and _review == null:
		title = clip_title(clip, picked)
	_clip_heading.text = title if clip != null or is_instance_valid(_slot_motion) else "Выбери клип"
	_clip_heading.tooltip_text = _clip_heading.text
	var raw := is_instance_valid(_review_motion) and _review_motion.has_animation(_review_clip) if _review != null else library != null and library.has_animation(picked)
	var queue_playing := is_instance_valid(sequence.playing)
	for mode: String in _slot_compare_tabs:
		_slot_compare_tabs[mode].set_pressed_no_signal(not queue_playing and mode == _slot_compare_mode)
	var previewing_pose := not _pose_preview.is_empty()
	var editable := raw and _slot_compare_mode in ["", "candidate"] and not queue_playing and not previewing_pose
	_arm_fit_button.disabled = clip == null or queue_playing or previewing_pose or (_actor_mode and _actor_desk.entity.get("family") != "vroid")
	_clip_blender.disabled = not editable
	_clip_return.disabled = not editable
	_pose_menu.visible = _actor_mode
	_pose_menu.disabled = not editable or not _slot_compare_mode.is_empty() or is_instance_valid(_fit_motion) or _actor_reference.is_empty()
	_queue_add.disabled = clip == null or queue_playing or previewing_pose
	var queue_index := sequence._index()
	_queue_blender.disabled = queue_index < 0
	_queue_return.disabled = queue_index < 0 or not sequence.entries[queue_index].has("blender")


func _reset_view() -> void:
	yaw = 0.35
	_orbit_pitch = 0.13
	distance = 3.8
	_camera_pan = Vector3.ZERO
	_camera()


func _view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var delta := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			distance = clampf(distance * exp(0.14 * delta * maxf(1.0, event.factor)), 0.7, 18.0)
			_camera()
			_viewport_box.accept_event()
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			var focus := get_viewport().gui_get_focus_owner()
			if is_instance_valid(focus): focus.release_focus()
			_viewport_box.accept_event()
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			_camera_pan += (-camera.basis.x * event.relative.x + camera.basis.y * event.relative.y) * distance * 0.0016
		elif event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
			yaw -= event.relative.x * 0.008
			_orbit_pitch = clampf(_orbit_pitch + event.relative.y * 0.008, -1.38, 1.38)
		else:
			return
		_camera()
		_viewport_box.accept_event()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not is_instance_valid(_timeline) or not event is InputEventKey or not event.pressed:
		return
	if event.alt_pressed or event.ctrl_pressed or event.meta_pressed or event.shift_pressed:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit or (is_instance_valid(focus) and not is_ancestor_of(focus)):
		return
	if not _mouse_in_view and focus == null and not get_global_rect().has_point(get_global_mouse_position()):
		return
	for child in get_children():
		if child is Window and child.visible: return
	if _selected_animation() == null: return
	match event.keycode:
		KEY_SPACE:
			if event.echo: return
			_toggle_transport()
		KEY_LEFT: _step_clip(-1)
		KEY_RIGHT: _step_clip(1)
		KEY_HOME: _seek_boundary(false)
		KEY_END: _seek_boundary(true)
		_: return
	get_viewport().set_input_as_handled()


func _build_slot_comparison() -> void:
	_slot_compare_bar = flow(_preview_panel)
	_preview_panel.move_child(_slot_compare_bar, 1)
	var raw := button(_slot_compare_bar, "Клип", _show_library_clip)
	raw.toggle_mode = true
	raw.button_pressed = true
	raw.focus_mode = Control.FOCUS_NONE
	raw.theme_type_variation = &"WorkshopSegmentButton"
	raw.tooltip_text = "Клип из библиотеки на выбранной модели."
	_slot_compare_tabs[""] = raw
	for mode: String in ["current", "stock", "candidate"]:
		var tab := button(_slot_compare_bar, SLOT_COMPARE_TITLES[mode], _show_slot_clip.bind(mode))
		tab.toggle_mode = true
		tab.focus_mode = Control.FOCUS_NONE
		tab.theme_type_variation = &"WorkshopSegmentButton"
		_slot_compare_tabs[mode] = tab
	_slot_compare_tabs["current"].tooltip_text = "Последний сохранённый вариант слота."
	_slot_compare_tabs["stock"].tooltip_text = "Посмотреть штатный вариант, сохранив назначение."
	_slot_compare_tabs["candidate"].tooltip_text = "Посмотреть выбранный клип на персонаже."


func _show_library_clip() -> void:
	_stop_sequence()
	if not _slot_compare_mode.is_empty():
		_arm_fit_bar.hide()
		_reset_arm_fit()
	_close_slot_comparison()
	_sync_arm_fit()
	_start_raw_clip(0.0, false)
	_update_transport()


func _open_slot_comparison() -> bool:
	if is_instance_valid(_slot_stage): return true
	var review := load(MIRA_REVIEW) as ReviewSet
	var library := review.load_library() if review != null else null
	if library == null: return false
	var reference := AnimationLibrary.new()
	if library.has_animation(review.reference_pose):
		reference.add_animation(review.reference_pose, library.get_animation(review.reference_pose))
	var next := _build_review_stage(review, reference, review.default_model)
	if next.is_empty(): return false
	_slot_stage = next.stage
	_slot_motion = next.motion
	_slot_skeleton = next.skeleton
	_slot_reference = review.reference_pose
	_slot_motion.add_animation_library(&"slot_comparison", AnimationLibrary.new())
	_update_preview_visibility()
	_camera()
	return true


func _close_slot_comparison() -> void:
	if not is_instance_valid(_slot_stage): return
	if _fit_motion == _slot_motion:
		_clear_arm_fit()
	_slot_stage.hide()
	_slot_stage.queue_free()
	_slot_stage = null
	_slot_motion = null
	_slot_skeleton = null
	for mode: String in _slot_compare_tabs:
		_slot_compare_tabs[mode].set_pressed_no_signal(mode.is_empty())
	_slot_compare_mode = ""
	_slot_choice = {}
	_slot_compare_phase = 0.0
	_update_preview_visibility()
	var motion := _timeline_motion()
	if is_instance_valid(motion) and motion.assigned_animation != _timeline_clip_id():
		_start_raw_clip(0.0, false)
	_camera()


func _stock_slot_clip(slot: String) -> Dictionary:
	if slot == "start":
		return {"title": "Прямой переход к движению · отдельного клипа нет"}
	var review := load(MIRA_REVIEW) as ReviewSet
	var source := review.load_library() if review != null else null
	var id: StringName = SLOT_STOCK_LOOPS.get(slot, &"")
	if slot == "stop":
		source = load(MiraStopPose.CLIP_LIBRARY) as AnimationLibrary if ResourceLoader.exists(MiraStopPose.CLIP_LIBRARY) else null
		id = MiraStopPose.CLIP_ID
	var title := String(id).replace("_", " ")
	if source == null or not source.has_animation(id):
		return {"title": "Штатный клип недоступен"}
	var animation := source.get_animation(id)
	if slot == "stop":
		var comparison := animation.duplicate() as Animation
		var root := _slot_motion.get_node(_slot_motion.root_node)
		if MiraSlots.prepare(comparison, _slot_skeleton, root.get_path_to(_slot_skeleton), slot):
			animation = comparison
	return {"clip": animation, "title": title, "library": "Mixamo · Action Adventure Pack" if slot == "stop" else review.title}


func _slot_comparison_clip(mode: String, slot: String) -> Dictionary:
	match mode:
		"current":
			var assigned := ActorAnimations.human_choice(ActorAnimations.read(), "mira", slot)
			if not assigned.is_empty():
				var shared := ActorAnimations.clip_for(assigned, _slot_motion, _slot_skeleton)
				if shared != null:
					shared.loop_mode = Animation.LOOP_LINEAR
					return {"clip":shared, "title":clip_title(shared, assigned.clip), "library":"Назначения Миры"}
			var saved := MiraSlots.settings(_slots_saved, slot)
			if saved.get("mode") == "off":
				return {"title": "Переход без отдельного клипа"}
			var animation := MiraSlots.clip(_slots_saved, slot)
			if animation != null:
				return {"clip": animation, "title": saved.get("title", MiraSlots.TITLES[slot]), "library": saved.get("source", "Мира")}
		"candidate":
			var source := _selected_slot_source()
			if source.is_empty():
				return {"title": "Выбери клип слева"}
			var adapted := _adapt_slot_source(source, _slot_motion, _slot_skeleton, slot)
			return {"clip": adapted, "title": source.title if adapted != null else "Клип несовместим с этим слотом", "library": source.library}
	return _stock_slot_clip(slot)


func _show_slot_clip(mode: String) -> void:
	if _actor_mode:
		var desk := _actor_desk
		var reference := {}
		match mode:
			"stock": reference = ActorAnimations.default_clip(desk.entity, desk.slot)
			"current": reference = desk._effective(desk.saved, desk.slot)
			"candidate": reference = desk.selection
		if not reference.is_empty():
			desk._show(reference)
			for key in _slot_compare_tabs: _slot_compare_tabs[key].set_pressed_no_signal(key == mode)
		else:
			_slot_compare_tabs[mode].set_pressed_no_signal(false)
			_feedback("Выбери клип в списке справа.")
		return
	_stop_sequence()
	var play := false
	if is_instance_valid(_slot_motion) and _slot_motion.has_animation(SLOT_PREVIEW_ID):
		var previous := _slot_motion.get_animation(SLOT_PREVIEW_ID)
		var at := _slot_motion.current_animation_position
		if _fit_motion == _slot_motion: at = _fit_time_map.x + at * _fit_time_map.y
		_slot_compare_phase = clampf(at / previous.length, 0.0, 1.0)
		play = _slot_motion.is_playing()
	_arm_fit_bar.hide()
	_reset_arm_fit()
	if not _open_slot_comparison():
		_slot_compare_tabs[mode].set_pressed_no_signal(false)
		_feedback("Игровая модель Миры недоступна.")
		return
	_slot_compare_mode = mode
	_slot_choice = _slot_comparison_clip(mode, _slot_id())
	_slot_compare_title = "%s · %s" % [SLOT_COMPARE_TITLES[mode], _slot_choice.title]
	for key: String in _slot_compare_tabs:
		_slot_compare_tabs[key].set_pressed_no_signal(key == mode)
	_slot_motion.stop()
	if _slot_motion.has_animation(_slot_reference):
		_slot_motion.play(_slot_reference)
		_slot_motion.seek(0.0, true)
		_slot_motion.pause()
	var temporary := _slot_motion.get_animation_library(&"slot_comparison")
	if temporary.has_animation(&"clip"): temporary.remove_animation(&"clip")
	var animation := _slot_choice.get("clip") as Animation
	if animation != null:
		temporary.add_animation(&"clip", animation)
		_start_raw_clip(minf(_slot_compare_phase, 0.999999) * animation.length, play)
	elif _slot_motion.has_animation(_slot_reference):
		_ground_preview(_slot_motion, _slot_reference, _slot_stage, _slot_skeleton)
	_sync_arm_fit()
	_update_transport()


func _refresh_slot_candidate() -> void:
	if _slot_compare_mode == "candidate":
		_show_slot_clip("candidate")


func _build_mira_slots() -> void:
	_slots_panel = VBoxContainer.new()
	_slots_panel.size_flags_vertical = SIZE_EXPAND_FILL
	_slots_panel.add_theme_constant_override("separation", 9)
	_assignment_panel.add_child(_slots_panel)
	var header := row(_slots_panel)
	var title := label(header, "Слоты локомоции")
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	var menu := MenuButton.new()
	menu.text = "⋯"
	menu.tooltip_text = "Правки слотов"
	menu.custom_minimum_size.x = 36 * ui_scale
	header.add_child(menu)
	var changes := menu.get_popup()
	for text: String in ["Отменить", "Повторить", "Вернуть сохранённые"]:
		changes.add_item(text)
	changes.id_pressed.connect(_slot_menu_action)
	_slots_picker = ItemList.new()
	_slots_picker.custom_minimum_size.y = 178 * ui_scale
	_slots_picker.item_selected.connect(func(_index):
		_sync_mira_slot()
		_show_slot_clip("current" if _slot_compare_mode.is_empty() else _slot_compare_mode))
	_slots_panel.add_child(_slots_picker)
	_slots_compare_link = button(_slots_panel, "К сравнению клипов", _show_compact_panel.bind(_preview_panel))
	_slots_compare_link.hide()
	_slots_detail = label(_slots_panel, "")
	_slots_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_slots_pending = label(_slots_panel, "")
	_slots_pending.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var timings := row(_slots_panel)
	label(timings, "Смешивание, с")
	_slots_blend = spin(timings, 0.12, 0.4, 0.01)
	_slots_blend.size_flags_horizontal = SIZE_EXPAND_FILL
	_slots_blend.value_changed.connect(func(_value): _edit_mira_timing())
	var phases := row(_slots_panel)
	_slots_phase_label = label(phases, "Вход в клип, %")
	_slots_phase = spin(phases, 0.0, 85, 1)
	_slots_phase.size_flags_horizontal = SIZE_EXPAND_FILL
	_slots_phase.value_changed.connect(func(_value): _edit_mira_timing())
	_slots_assign = button(_slots_panel, "Назначить выбранный клип", _assign_mira_clip)
	_slots_shared = button(_slots_panel, "Назначения существа", func(): _set_actor_mode(true))
	var reset := flow(_slots_panel)
	_slots_restore = button(reset, "Вернуть штатный", func(): _change_mira_slot({}, null, "Штатная анимация"))
	_slots_restore.tooltip_text = "Сбросить назначение в черновике. Применится после сохранения слотов."
	_slots_off = button(reset, "Отключить переход", func(): _change_mira_slot({"mode": "off"}, null, "Отключить переход"))
	_slots_help = label(_slots_panel, "")
	_slots_save = button(_slots_panel, "Сохранить слоты", _save_mira_slots)
	_slots_save.theme_type_variation = &"WorkshopPrimaryButton"
	_reload_mira_slots()
	_slots_panel.hide()


func _slot_menu_action(id: int) -> void:
	match id:
		0: _slots_history.undo()
		1: _slots_history.redo()
		2: _reload_mira_slots()


func _reload_mira_slots() -> void:
	_slots_history.clear_history()
	_slots_saved = MiraSlots.read()
	_set_mira_slots(_slots_saved)
	if _slot_compare_mode == "current": _show_slot_clip("current")


func _slot_id() -> String:
	var selected := _slots_picker.get_selected_items()
	return String(_slots_picker.get_item_metadata(selected[0])) if not selected.is_empty() else "idle"


func _set_mira_slots(value: AnimationLibrary) -> void:
	var current := _slot_id()
	_slots_draft = value
	_slots_picker.clear()
	for slot: String in MiraSlots.TITLES:
		var saved := MiraSlots.settings(_slots_saved, slot)
		var state := _assigned_slot_title(slot, saved)
		_slots_picker.add_item("%s · %s" % [MiraSlots.TITLES[slot], state])
		var i := _slots_picker.item_count - 1
		_slots_picker.set_item_metadata(i, slot)
		if current == slot: _slots_picker.select(i)
	_sync_mira_slot()


func _sync_mira_slot() -> void:
	var slot := _slot_id()
	var values := MiraSlots.settings(_slots_draft, slot)
	var transition := slot in ["start", "stop"]
	var custom: bool = values.get("mode") == "custom"
	_slots_off.visible = transition
	_slots_assign.visible = transition
	_slots_restore.visible = transition
	_slots_shared.visible = not transition
	_slots_blend.get_parent().visible = transition
	_slots_blend.editable = custom
	_slots_phase_label.visible = transition
	_slots_phase.visible = transition
	_slots_phase.editable = custom
	_slots_blend.set_value_no_signal(values.get("blend", 0.12))
	_slots_phase.set_value_no_signal(float(values.get("phase", 0.0)) * 100.0)
	_slots_blend.get_line_edit().text = str(_slots_blend.value)
	_slots_phase.get_line_edit().text = str(_slots_phase.value)
	var saved := MiraSlots.settings(_slots_saved, slot)
	var shared := ActorAnimations.human_choice(ActorAnimations.read(), "mira", slot)
	var active_title := _assigned_slot_title(slot, saved)
	if not shared.is_empty():
		active_title = _actor_desk._title(shared) if is_instance_valid(_actor_desk) else str(shared.clip)
	_slots_detail.text = "Сохранено для игры\n" + active_title
	var pack := String(saved.get("source", ""))
	if not pack.is_empty():
		_slots_detail.text += "\n" + pack
	_slots_detail.tooltip_text = _slots_detail.text
	var pending := values != saved or MiraSlots.clip(_slots_draft, slot) != MiraSlots.clip(_slots_saved, slot)
	_slots_pending.visible = pending
	_slots_pending.text = "После сохранения слотов\n" + _assigned_slot_title(slot, values)
	_slots_save.disabled = _slots_draft == _slots_saved
	var help := "" if transition else "Ходьбу, бег и ожидание можно назначить в общих слотах Миры."
	if slot == "start": help = "Клип старта срабатывает на ровной земле."
	if slot == "stop": help = "Клип остановки задаёт позу ног. Торможением и опорой управляет игра."
	_slots_help.text = help
	_slots_help.visible = not help.is_empty()


func _assigned_slot_title(slot: String, values: Dictionary) -> String:
	if values.get("mode") == "off": return "Переход отключён"
	if values.has("title"): return String(values.title)
	if slot == "start": return "Прямой переход"
	if slot == "stop": return "run to stop · штатный"
	return String(SLOT_STOCK_LOOPS.get(slot, &"")).replace("_", " ") + " · штатный"


func _edit_mira_timing() -> void:
	var slot := _slot_id()
	var current := MiraSlots.settings(_slots_draft, slot)
	if current.get("mode") != "custom": return
	var values := current.duplicate()
	values.blend = _slots_blend.value
	values.phase = _slots_phase.value / 100.0
	_change_mira_slot(values, MiraSlots.clip(_slots_draft, slot), "Настроить переход")


func _change_mira_slot(values: Dictionary, animation: Animation, action: String) -> void:
	var slot := _slot_id()
	if values == MiraSlots.settings(_slots_draft, slot) and animation == MiraSlots.clip(_slots_draft, slot): return
	var updated := MiraSlots.edit(_slots_draft, slot, values, animation)
	_slots_history.create_action(action)
	_slots_history.add_do_method(_set_mira_slots.bind(updated))
	_slots_history.add_undo_method(_set_mira_slots.bind(_slots_draft))
	_slots_history.commit_action()


func _selected_slot_source() -> Dictionary:
	if _review_path == MIRA_REVIEW and _review_source.has_animation(_review_clip) and is_instance_valid(_slot_skeleton):
		return {"clip": _review_source.get_animation(_review_clip), "skeleton": _slot_skeleton,
			"motion": _slot_motion, "title": String(_review_clip), "library": _review.title}
	if _review != null and is_instance_valid(_review_motion) and _review_motion.has_animation(_review_clip):
		return {"clip": _review_motion.get_animation(_review_clip), "skeleton": _review_skeleton,
			"motion": _review_motion, "title": String(_review_clip), "library": _review.title}
	if _review == null and library != null and library.has_animation(picked):
		var animation := library.get_animation(picked)
		return {"clip": animation, "skeleton": stage.skeleton, "motion": stage.motion,
			"title": clip_title(animation, picked), "library": Profile.read(library).get("title", library_file.get_file())}
	return {}


func _adapt_slot_source(source: Dictionary, player: AnimationPlayer, target: Skeleton3D, slot: String) -> Animation:
	var source_player := source.motion as AnimationPlayer
	var source_skeleton := source.skeleton as Skeleton3D
	if player == null or target == null or source_player == null or source_skeleton == null: return null
	var source_root := source_player.get_node_or_null(source_player.root_node)
	var target_root := player.get_node_or_null(player.root_node)
	if source_root == null or target_root == null: return null
	var target_path := target_root.get_path_to(target)
	var adapted := ReviewSet._adapt_clip(source.clip, source_skeleton, target, source_root.get_path_to(source_skeleton), target_path)
	if adapted == null or not MiraSlots.prepare(adapted, target, target_path, slot): return null
	if slot == "stop" and not MiraStopPose.new().prepare(target, target_root, adapted): return null
	return adapted


func _assign_mira_clip() -> void:
	var source := _selected_slot_source() if _slot_compare_mode.is_empty() else _fit_source()
	if _arm_fit_bar.visible:
		_flush_fit_fields()
		var options := _fit_options()
		if _fit_has_changes(options):
			var fitted_source := _fit_source()
			if fitted_source.is_empty():
				_feedback("Подгонка недоступна на выбранной модели.")
				return
			var result := _fit_build(fitted_source, options)
			if result.get("clip") == null:
				_feedback(result.error)
				return
			fitted_source.clip = result.clip
			fitted_source.title = String(fitted_source.title).trim_suffix(" · подгонка") + " · подгонка"
			source = fitted_source
	if source.is_empty():
		_feedback("Выбери клип в списке движений.")
		return
	if not _open_slot_comparison():
		_feedback("Игровая модель Миры недоступна.")
		return
	var slot := _slot_id()
	var adapted := _adapt_slot_source(source, _slot_motion, _slot_skeleton, slot)
	if _slot_compare_mode.is_empty(): _close_slot_comparison()
	if adapted == null:
		_feedback("Клип не подходит к скелету Миры или в нём нет нужных для этого слота костей.")
		return
	var old := MiraSlots.settings(_slots_draft, slot)
	_change_mira_slot({"mode": "custom", "title": source.title, "source": source.library,
		"blend": old.get("blend", 0.12), "phase": old.get("phase", 0.0)}, adapted, "Назначить клип")
	_feedback("Клип назначен. Сохрани слоты и заново запусти игру для проверки.")


func _save_mira_slots(path := MiraSlots.PATH) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus == _slots_blend.get_line_edit(): _slots_blend.apply()
	elif focus == _slots_phase.get_line_edit(): _slots_phase.apply()
	var error := MiraSlots.save(_slots_draft, path)
	if error != OK:
		_feedback("Не удалось сохранить слоты Миры. " + error_string(error))
		return
	_slots_saved = _slots_draft
	_set_mira_slots(_slots_saved)
	if _slot_compare_mode == "current": _show_slot_clip("current")
	_feedback("Слоты сохранены. Мира применит их при следующем запуске игры.")


func _preview_mira_slots() -> void:
	if has_unsaved_mira_slots():
		_feedback("Сохрани слоты Миры перед проверкой на острове.")
		return
	mira_slots_game_requested.emit()


func has_unsaved_mira_slots() -> bool:
	return _slots_draft != _slots_saved


func _install_actor_desk() -> void:
	var left := clips.get_parent()
	_legacy_left = left.get_children()
	_legacy_right = _assignment_panel.get_children()
	_actor_desk = ActorDesk.new()
	left.add_child(_actor_desk)
	_actor_library = VBoxContainer.new()
	_actor_library.size_flags_vertical = SIZE_EXPAND_FILL
	_assignment_panel.add_child(_actor_library)
	_actor_desk.mount_library(_actor_library)
	_actor_desk.preview_requested.connect(_preview_actor_clip)
	_actor_desk.primary_preview_requested.connect(_preview_primary_series)
	_actor_desk.native_entity_selected.connect(_preview_native_actor)
	_actor_desk.status_changed.connect(_feedback)
	_actor_desk.starting_item_changed.connect(func():
		if _actor_mode and _preview_starting_item and _review != null and is_instance_valid(_review_motion):
			_refresh_native_preview(_review_motion.current_animation_position, _review_motion.is_playing()))
	_actor_desk.arm_spacing_changed.connect(_sync_actor_arm_spacing)
	_actor_desk.arm_spacing_changed.connect(_sync_held_fit)
	_set_actor_mode(true)
	_actor_desk.start.call_deferred()


func _preview_primary_series() -> void:
	var desk := _actor_desk
	var dialog := SeriesPreview.new()
	add_child(dialog)
	dialog.title = "%s · %s" % [desk.entity.name, desk.primary_label.text]
	dialog.build(camera, preview_light)
	var view := (load(GAME_CLIPS) as ReviewSet).duplicate() as ReviewSet
	view.model_catalog = view.model_catalog.duplicate()
	view.default_model = desk.entity.name
	view.model_catalog.entries[view.default_model] = desk.entity.model
	view.preview_setup = null
	var parts := _build_review_stage(view, AnimationLibrary.new(), view.default_model, dialog.world)
	if parts.is_empty():
		dialog.queue_free()
		return
	var motion: AnimationPlayer = parts.motion
	var rig: Skeleton3D = parts.skeleton
	var actor := str(desk.entity.id)
	var weapon := desk.primary_weapon
	var lib := _actor_equipment_library(preload(ActorAnimations.EQUIPMENT_LIBRARY), motion, rig, desk.entity.model)
	var idle := ActorAnimations.clip_for(desk._effective(desk.draft, "idle"), motion, rig)
	if lib != null and idle == null:
		var stand := StringName(Profile.read(lib).contexts.get("stand", ""))
		if lib.has_animation(stand): idle = lib.get_animation(stand)
	var error := "Не удалось подготовить скелет или стойку для серии."
	if lib != null and idle != null:
		dialog.transitions = desk.draft.primary_transitions_for(actor).get(weapon, {}).duplicate(true)
		dialog.transition_changed.connect(desk.edit_primary_transition.bind(actor, weapon))
		dialog.continue_window.set_value_no_signal(desk.draft.primary_windows_for(actor).get(weapon, ActorAnimations.PrimarySeries.DEFAULT_WINDOW))
		dialog.continue_window.value_changed.connect(desk.edit_primary_window.bind(actor, weapon))
		error = dialog.setup(parts, lib, idle, weapon, desk._primary_sequence(), desk.draft.starting_action_for(actor))
	if not error.is_empty():
		dialog.queue_free()
		_feedback(error)
		return
	dialog.popup_centered_clamped(Vector2i(760, 600))


func _set_actor_mode(enabled: bool) -> void:
	_actor_mode = enabled
	for child in _legacy_left: child.visible = not enabled
	for child in _legacy_right: child.visible = not enabled
	_actor_desk.visible = enabled
	_actor_library.visible = enabled
	_review_models.visible = not enabled
	_inspector_button.visible = not enabled and _review == null
	_clip_panel.name = "Существо" if enabled else "Каталог"
	_close_slot_comparison()
	_reset_arm_fit()
	if not enabled:
		_actor_reference.clear()
		_preview_actor_id = ""
		_model_choice = ""
		_close_review()
		refresh_libraries()
	elif not _actor_desk.entity.is_empty():
		_actor_desk.show_assigned()
	_update_assignment_visibility()


func _preview_actor_clip(entity: Dictionary, reference: Dictionary) -> void:
	if not _pose_preview.is_empty(): _finish_pose_preview(false)
	if not _actor_mode: return
	if reference.is_empty():
		_actor_reference.clear()
		_review = null
		_clear_native_stage()
		_set_review_controls(false)
		_report_preview("Выбери клип из библиотеки для этого слота.")
		return
	for key in _slot_compare_tabs: _slot_compare_tabs[key].set_pressed_no_signal(key == "")
	var library_path: String = reference.get("library", "")
	var revision := FileAccess.get_sha256(library_path) if not library_path.is_empty() else ""
	var same_equipment := not revision.is_empty() and _actor_item_source == library_path and _actor_item_revision == revision and _review != null and _review.library_path == library_path
	var source := _review_source if same_equipment else ActorAnimations.library_for(reference, not library_path.is_empty())
	var id := StringName(reference.clip)
	if source == null or not source.has_animation(id):
		_clear_native_stage()
		_actor_desk.assign_button.disabled = true
		_feedback("Клип больше недоступен. Выбери другой из библиотеки.")
		return
	var original := load(GAME_CLIPS) as ReviewSet
	if original == null: return
	var view := original.duplicate() as ReviewSet
	view.model_catalog = original.model_catalog.duplicate()
	var model_name := view.model_catalog.title_for(entity.model)
	if model_name.is_empty():
		model_name = entity.name
		view.model_catalog.entries[model_name] = entity.model
	var source_name := view.model_catalog.title_for(reference.model)
	if source_name.is_empty():
		source_name = "Исходный риг"
		view.model_catalog.entries[source_name] = reference.model
	view.default_model = source_name
	view.library_path = reference.library
	view.default_clip = id
	var item_source := ""
	var action := Action.settings(source.get_animation(id))
	var definition := _actor_desk.selected_definition()
	if not str(definition.get("weapon", action.get("weapon", ""))).is_empty():
		var own_profile := Profile.read(source)
		item_source = reference.library if own_profile.get("items", {}).has(definition.get("weapon", action.get("weapon", ""))) else ActorAnimations.EQUIPMENT_LIBRARY
	var show_carry: bool = entity.family == "vroid" and item_source.is_empty() and _actor_desk.slot in ActorAnimations.HUMAN_SLOTS
	if show_carry: item_source = ActorAnimations.EQUIPMENT_LIBRARY
	if not item_source.is_empty(): view.reference_pose = &"equipment_reference_pose"
	if entity.id != "mira" or not item_source.is_empty(): view.preview_setup = null
	_stop_sequence()
	_reset_arm_fit()
	if _review == null: _portable_clip = picked
	var item_revision := revision if item_source == library_path else (FileAccess.get_sha256(item_source) if not item_source.is_empty() else "")
	var reuse: bool = item_revision == _actor_item_revision and _preview_starting_item == show_carry and _actor_item_source == item_source and _preview_actor_id == entity.id and not _actor_reference.is_empty() and _model_choice == entity.model and is_instance_valid(_review_motion) and is_instance_valid(_review_skeleton)
	_preview_starting_item = show_carry
	_actor_item_revision = item_revision
	_actor_item_source = item_source
	_preview_actor_id = entity.id
	_actor_reference = reference.duplicate()
	_model_choice = entity.model
	_review = view
	_review_path = GAME_CLIPS
	_review_source = source
	_review_clip = id
	if reuse:
		var animation := _actor_preview_animation(_review_motion, _review_skeleton)
		if animation != null:
			_review_motion.stop()
			var loaded := _review_motion.get_animation_library(&"")
			loaded.add_animation(id, animation)
			_review_motion.assigned_animation = id
			for key in loaded.get_animation_list():
				if key != id and key != view.reference_pose: loaded.remove_animation(key)
			_start_review_clip(0.0, false)
			_report_preview("")
		else:
			_clear_native_stage()
			_report_preview("Скелет выбранного клипа несовместим.")
	else:
		_refresh_native_preview(0.0, false)
	_set_review_controls(true)
	_actor_desk.assign_button.disabled = _review_motion == null
	_update_state()


func _preview_native_actor(entity: Dictionary) -> void:
	if not _actor_mode: return
	_actor_reference.clear()
	_clear_native_stage()
	_review = null
	_model_choice = entity.model
	_set_review_controls(false)
	if not _model_choice.is_empty() and ResourceLoader.exists(_model_choice, "PackedScene"):
		var snapshot := load(_model_choice) as PackedScene
		if snapshot != null:
			_review_stage = snapshot.instantiate() as Node3D
			if _review_stage != null:
				ActPreview.apply_native(_review_stage, _model_choice)
				stage.add_child(_review_stage)
	_report_preview("Настройки персонажа и его модель доступны через меню «Внешность».")


func _appearance_command(id: int) -> void:
	match id:
		0: _open_act_model()
		1: _update_act_model()
		2, 3: _open_native_actor(id == 3)


func _open_native_actor(model_only: bool) -> void:
	if not _actor_mode or not Engine.is_editor_hint(): return
	var entry := _actor_desk.entity
	var path: String = entry.get("display_model", entry.model) if model_only else entry.get("definition", "")
	if path.is_empty() or not ResourceLoader.exists(path):
		_feedback("У выбранного персонажа пока нет такого ресурса.")
		return
	var resource := load(path)
	if resource is PackedScene:
		var selected_path := NodePath(_actor_desk.entity.get("node", "") if not model_only else "")
		EditorInterface.open_scene_from_path(path)
		EditorInterface.set_main_screen_editor("3D")
		if selected_path.is_empty(): return
		for frame in 8:
			await get_tree().process_frame
			var scene := EditorInterface.get_edited_scene_root()
			if scene == null or scene.scene_file_path != path: continue
			var node := scene.get_node_or_null(selected_path)
			if node != null:
				var selected := EditorInterface.get_selection()
				selected.clear()
				selected.add_node(node)
				EditorInterface.edit_node(node)
			return
	else:
		EditorInterface.inspect_object(resource)


func _actor_preview_animation(motion: AnimationPlayer, skeleton: Skeleton3D, original: Animation = null, include_base := true) -> Animation:
	if original == null and _review_source != null and _review_source.has_animation(_review_clip):
		original = _review_source.get_animation(_review_clip)
	var clip := ActorAnimations.clip_for(_actor_reference, motion, skeleton, original)
	if clip == null: return null
	var definition := _actor_desk.selected_definition()
	if not definition.is_empty():
		var error := ActorAnimations.configure_authored_clip(clip, definition, Profile.read(preload(ActorAnimations.EQUIPMENT_LIBRARY)), skeleton)
		if not error.is_empty():
			_feedback(error)
			return null
	if not _actor_item_source.is_empty():
		var equipment := _review_source if _review.library_path == _actor_item_source else load(_actor_item_source) as AnimationLibrary
		var key := ActorItemRuntime.StanceBoundaries.held_slot(equipment, Action.settings(clip))
		var idle_ref := _actor_desk._effective(_actor_desk.saved, "idle")
		var idle := ActorAnimations.clip_for(idle_ref, motion, skeleton) if not idle_ref.is_empty() else null
		if not key.is_empty():
			var held_ref := _actor_desk._effective(_actor_desk.saved, key)
			if held_ref.is_empty() or (_actor_item_source != ActorAnimations.EQUIPMENT_LIBRARY and held_ref.library == ActorAnimations.EQUIPMENT_LIBRARY):
				held_ref = {"library": _actor_item_source, "clip": key, "model": Profile.read(equipment).scene}
			var held_source := equipment.get_animation(held_ref.clip) if held_ref.get("library") == _actor_item_source and equipment.has_animation(held_ref.clip) else null
			var held := ActorAnimations.clip_for(held_ref, motion, skeleton, held_source)
			clip = ActorItemRuntime.StanceBoundaries.resolve(clip, held, idle)
		return ActorItemRuntime.StanceBoundaries.preview(clip, idle, skeleton) if include_base else clip
	if not definition.is_empty() or _actor_desk.entity.id != "mira": return clip
	if _actor_reference.library == ActorAnimations.MIRA_LIBRARY:
		return ActorAnimations._with_game_tracks(clip, original if original != null else _review_source.get_animation(_review_clip), motion, skeleton)
	clip.set_meta(&"ember_preview_staff_stowed", true)
	return clip



func has_source() -> bool:
	return _review != null or super.has_source()

func refresh_libraries() -> void:
	super.refresh_libraries()
	if not is_instance_valid(_review_models):
		return
	for filename in DirAccess.get_files_at(REVIEW_DIR):
		var path := REVIEW_DIR.path_join(filename)
		if not filename.ends_with(".tres"):
			continue
		var review_set := load(path) as ReviewSet
		if review_set != null and ResourceLoader.exists(review_set.library_path):
			paths.append(path)
			libraries.add_item(review_set.title)
	_refresh_models()
	_refresh_catalog_packs()
	_refresh_clip_list()
	_restore_choices()

func _refresh_models() -> void:
	var entries := {}
	for filename in DirAccess.get_files_at(MODEL_DIR):
		if not filename.ends_with(".tres"): continue
		var model_catalog := load(MODEL_DIR.path_join(filename)) as ReviewSet.PreviewModels
		if model_catalog == null: continue
		for title in model_catalog.entries:
			entries[model_catalog.entries[title]] = title
	for entry in Profile.library_entries():
		if not entry.scene.is_empty() and not entries.has(entry.scene):
			entries[entry.scene] = entry.title
	var own := Profile.read(library)
	if not own.is_empty() and not entries.has(own.scene): entries[own.scene] = own.title
	_review_models.clear()
	_review_models.add_item("Автоматически · модель библиотеки")
	_review_models.set_item_metadata(0, "")
	for path: String in entries:
		if not ResourceLoader.exists(path): continue
		_review_models.add_item(entries[path])
		var index := _review_models.item_count - 1
		_review_models.set_item_metadata(index, path)
		if path == _model_choice: _review_models.select(index)

func _choose_library(index: int) -> void:
	if index < 0 or index >= paths.size():
		return
	var path := paths[index]
	if path.get_base_dir() == REVIEW_DIR:
		if path != _review_path: _request_navigation(_open_review.bind(path))
	elif _review != null:
		_close_review()
		if library_file == path and library != null:
			_refresh()
			_refresh_portable_preview()
			_restore_choices()
			_update_state()
		else:
			super._choose_library(index)
	else:
		super._choose_library(index)

func _adopt_library_resource(candidate: AnimationLibrary, origin: String, clip: String) -> void:
	_close_review()
	super._adopt_library_resource(candidate, origin, clip)

func _restore_choices() -> void:
	if not is_instance_valid(_catalog_scope):
		super._restore_choices()
		return
	var active := _active_catalog_path()
	var id := String(_review_clip) if _review != null else picked
	var library_index := paths.find(active)
	if library_index >= 0: libraries.select(library_index)
	clips.deselect_all()
	for index in clips.item_count:
		var entry: Dictionary = clips.get_item_metadata(index)
		if entry.path == active and entry.id == id:
			clips.select(index)
			clips.ensure_current_is_visible()
			break
	var pack := libraries.get_item_text(library_index) if library_index >= 0 else ""
	_catalog_clip_source.text = pack
	_catalog_clip_source.tooltip_text = pack
	_catalog_clip_source.visible = not pack.is_empty() and not clips.get_selected_items().is_empty()


func _active_catalog_path() -> String:
	return _review_path if _review != null else library_file


func _mark_library_saved() -> void:
	_catalog_cached.erase(Profile.USER_DIR.path_join(String(Profile.read(library).id) + ".tres"))
	super._mark_library_saved()


func _open_review(path: String) -> void:
	var review_set := load(path) as ReviewSet
	var source := review_set.load_library() if review_set != null else null
	if source == null or not source.has_animation(review_set.default_clip):
		_feedback("Не найдена библиотека игровых клипов.")
		_restore_choices()
		return
	if _review == null:
		_portable_clip = picked
	_reset_arm_fit()
	_review = review_set
	_review_path = path
	_review_source = source
	_review_clip = review_set.default_clip
	_refresh_clip_list()
	_refresh_native_preview(0.0, false)
	_set_review_controls(true)
	_sync_arm_fit()
	_refresh_slot_candidate()
	_restore_choices()
	_update_state()

func _close_review() -> void:
	if _review == null:
		return
	_review = null
	_review_path = ""
	_review_source = null
	_clear_native_stage()
	picked = _portable_clip
	_set_review_controls(false)

func _set_review_controls(_active: bool) -> void:
	_update_preview_visibility()
	_update_workspace()

func _update_preview_visibility() -> void:
	var source_visible := _review == null and (_portable_preview == null or is_instance_valid(_socket_preview)) and _preview_error.is_empty()
	var comparing := is_instance_valid(_slot_stage)
	if is_instance_valid(_review_stage):
		_review_stage.visible = not comparing
		_review_stage.process_mode = Node.PROCESS_MODE_DISABLED if comparing else Node.PROCESS_MODE_INHERIT
	source_visible = source_visible and not comparing
	if is_instance_valid(stage.avatar):
		stage.avatar.visible = source_visible
		stage.avatar.process_mode = Node.PROCESS_MODE_INHERIT if source_visible else Node.PROCESS_MODE_DISABLED
	if is_instance_valid(_portable_preview):
		var show_model := not comparing and _review == null and not source_visible and _preview_error.is_empty()
		_portable_preview.visible = show_model
		_portable_preview.process_mode = Node.PROCESS_MODE_INHERIT if show_model else Node.PROCESS_MODE_DISABLED
	for control in _profile_preview_controls:
		control.visible = _review == null and _preview_error.is_empty()
	if _review != null or not _preview_error.is_empty(): status.hide()
func _update_layout() -> void:
	var was_compact := _compact
	super._update_layout()
	_update_assignment_visibility()
	if _actor_mode and not _compact:
		_clip_panel.custom_minimum_size.x = 260 * ui_scale
		_assignment_panel.custom_minimum_size.x = 340 * ui_scale
	if _compact and not was_compact:
		_show_compact_panel(_preview_panel)

func _update_assignment_visibility() -> void:
	if not is_instance_valid(_slots_panel): return
	var inspector := _inspector_open and _review == null
	var actor_library := _actor_mode and is_instance_valid(_actor_library)
	for child: Control in _inspector_children: child.visible = not actor_library and inspector
	_slots_panel.visible = not actor_library and not inspector
	if is_instance_valid(_actor_library): _actor_library.visible = actor_library
	_slots_compare_link.visible = _compact
	_assignment_panel.name = "Библиотека" if actor_library else ("Свойства" if inspector else "Слоты Миры")
	var index := _compact_tabs.get_tab_idx_from_control(_assignment_panel) if _compact else -1
	if index >= 0:
		_compact_tabs.set_tab_hidden(index, false)
	else:
		_assignment_panel.show()

func _build_review_stage(review_set: ReviewSet, source: AnimationLibrary, model_id: String, host: Node3D = null) -> Dictionary:
	var scene := review_set.load_model(model_id)
	if scene == null:
		_feedback("Модель недоступна: " + model_id)
		return {}
	var model := scene.instantiate() as Node3D
	if model == null:
		_feedback("Сцена модели должна иметь корень Node3D.")
		return {}
	var skeleton := ReviewSet.skeleton_in(model)
	var motion := ActorAnimations.player_in(model)
	if skeleton == null or motion == null:
		model.free()
		_feedback("В сцене модели требуется один скелет и AnimationPlayer Motion.")
		return {}
	Clavicles.install(skeleton)
	WristVolume.use_on(skeleton)
	if _actor_mode and (review_set == _review or host != null) and _actor_desk.entity.get("family") == "vroid":
		ActorArmSpacing.configure(skeleton, motion, _actor_desk.draft.arm_spacing_for(_actor_desk.entity.id))
	var root_node := motion.get_node_or_null(motion.root_node)
	var adapted: AnimationLibrary
	if review_set == _review and not _actor_reference.is_empty() and root_node != null:
		var animation := _actor_preview_animation(motion, skeleton)
		if animation != null:
			adapted = AnimationLibrary.new()
			adapted.add_animation(_review_clip, animation)
			if not _actor_item_source.is_empty():
				var idle_ref := _actor_desk._effective(_actor_desk.saved, "idle")
				if not idle_ref.is_empty():
					var idle := ActorAnimations.clip_for(idle_ref, motion, skeleton)
					if idle != null: adapted.add_animation(review_set.reference_pose, idle)
	elif root_node != null:
		adapted = review_set.library_for(model_id, source, skeleton, root_node.get_path_to(skeleton))
	if adapted == null:
		model.free()
		_feedback("Для этой модели требуется соответствие костей.")
		return {}
	motion.stop()
	if motion.has_animation_library(&""): motion.remove_animation_library(&"")
	motion.add_animation_library(&"", adapted)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.skin != null: mesh.skeleton = mesh.get_path_to(skeleton)
	var scene_path: String = review_set.model_catalog.entries.get(model_id, "")
	var published := ActPreview.load_visual(_visual_path(scene_path))
	var parts: Array = _act_record(scene_path).get("appearance_parts", {}).keys()
	if published != null and not ActPreview.attach(model, published, null, [], parts):
		published.free()
	var holder := Node3D.new()
	(stage if host == null else host).add_child(holder)
	if review_set.preview_setup != null:
		review_set.preview_setup.build_preview(holder, model, skeleton, motion)
	else:
		holder.add_child(model)
	_shade_preview(model,skeleton,scene_path)
	return {"stage": holder, "motion": motion, "skeleton": skeleton}


func _selected_model_path() -> String:
	if not _model_choice.is_empty(): return _model_choice
	if _review != null: return _review.model_catalog.entries.get(_review.default_model, "")
	return Profile.read(library).get("scene", "")

func _act_dir(scene_path: String) -> String:
	return ActPreview.appearance_directory(scene_path)

func _visual_path(scene_path: String) -> String:
	if _actor_mode and not _actor_desk.entity.get("act_id", "").is_empty():
		return _actor_desk.entity.get("appearance", "")
	var record := Characters.by_model(scene_path)
	return Characters.appearance_path(record.id) if not record.is_empty() else ""

func _launch_bridge(args: PackedStringArray) -> int:
	if not FileAccess.file_exists(blender_executable):
		_feedback("Укажи установленный Blender.")
		_file("blender_path")
		return 0
	var command := PackedStringArray(["--python", ProjectSettings.globalize_path(Exchange.HELPER), "--"])
	command.append_array(args)
	var editor := OS.create_process(blender_executable, command)
	if editor <= 0:
		_feedback("Не удалось открыть Blender.")
		return 0
	return editor

func _act_record(scene_path: String) -> Dictionary:
	if _actor_mode and not _actor_desk.entity.get("act_id", "").is_empty():
		return Characters.read(_actor_desk.entity.act_id)
	return Characters.by_model(scene_path)


func _act_source(scene_path: String) -> String:
	var record := _act_record(scene_path)
	return ProjectSettings.globalize_path(Characters.source_path(record.id)) if not record.is_empty() else ""


func open_new_act_character() -> int:
	return _launch_bridge(PackedStringArray(["act-library-create"]))


func _open_act_model() -> void:
	var record := _act_record(_selected_model_path())
	if record.is_empty() and _actor_mode and _actor_desk.entity.has("native_id"):
		var entry := _actor_desk.entity
		var error := Characters.prepare_native(entry.model, entry.name)
		if error != OK:
			_feedback("У модели должен быть один игровой скелет." if error == ERR_UNAVAILABLE else "Не удалось подготовить модель: " + error_string(error))
			return
		record = Characters.read(entry.native_id)
		_refresh_character_list()
	if record.is_empty():
		_feedback("У этой модели ещё не указан исходник Blender. Открой её настройки в Godot.")
		return
	var id: String = record.id
	var source := Characters.source_path(id)
	if not FileAccess.file_exists(source) and (record.rig != "native" or not FileAccess.file_exists(Characters.native_seed_path(id))):
		_feedback("Не найден исходник Blender: " + source)
		return
	var pid := int(_model_editors.get(id, 0))
	if pid > 0 and OS.is_process_running(pid):
		_feedback("Исходник уже открыт в Blender.")
		return
	_model_editors[id] = _launch_bridge(PackedStringArray(["act-library-open", id]))


func _update_act_model() -> void:
	if _act_record(_selected_model_path()).is_empty():
		_feedback("У выбранного существа ещё нет источника Blender в библиотеке.")
		return
	_refresh_character_list()
	if _review != null and not _actor_mode: _reload_native_model()
	_feedback("В ACT нажми «Опубликовать в Ember». Внешность обновится автоматически.")


func _body_controls_path() -> String:
	var config := ConfigFile.new()
	config.load(Profile.USER_DIR.path_join("tools.cfg"))
	var default := ProjectSettings.globalize_path("res://addons/animation_workshop/pose_controls.py")
	return config.get_value("blender", "body_controls", default)

func _review_exchange_context(returning := false) -> Dictionary:
	var root := _review_motion.get_node(_review_motion.root_node)
	var source := _review_motion.get_animation(_review_clip)
	if returning and not _actor_reference.is_empty() and not _actor_item_source.is_empty():
		source = _actor_preview_animation(_review_motion, _review_skeleton, null, false)
		if source == null: return {}
	var rig := _review_skeleton
	var model := _review_motion.get_parent()
	var visual := model.get_meta("act_preview_visual") as Node3D if model.has_meta("act_preview_visual") else null
	if visual != null and (not is_instance_valid(_actor_item_runtime) or _preview_starting_item):
		var visible_rig := ReviewSet.skeleton_in(visual)
		# The visible ACT rig is additional to the rig driving the game preview.
		for candidate in root.find_children("*", "Skeleton3D", true, false):
			if candidate != visible_rig:
				rig = candidate
				break
		if root is Skeleton3D: rig = root
		if rig == null or visible_rig == null: return {}
		var clip := ReviewSet._adapt_clip(source, rig, visible_rig,
			root.get_path_to(rig), visual.get_path_to(visible_rig))
		if clip == null: return {}
		var player := AnimationPlayer.new()
		visual.add_child(player)
		player.root_node = ^".."
		return {"player":player, "rig":visible_rig, "root":visual, "clip":clip, "temporary":player}
	if root is Skeleton3D: rig = root
	if rig == null: return {}
	return {"player":_review_motion, "rig":rig, "root":root, "clip":source}

func _clip_launch_args(source:String,blend:String,output:String)->PackedStringArray:
	return NativeExchange.clip_args(source,blend,output,Characters.by_model(Profile.read(library).get("scene","")))

func _open_review_clip_blender() -> void:
	if not is_instance_valid(_review_motion): return
	if _review.library_path.get_extension() not in ["res","tres"] or not FileAccess.file_exists(_review.library_path):
		_feedback("Сохрани библиотеку клипа в .tres или .res, чтобы вернуть в неё правку из Blender.")
		return
	if _actor_mode and not _actor_item_source.is_empty() and FileAccess.get_sha256(_actor_item_source) != _actor_item_revision:
		var position := _review_motion.current_animation_position
		_preview_actor_clip(_actor_desk.entity, _actor_reference)
		if not is_instance_valid(_review_motion): return
		_apply_review_pose(position, false)
	var controls := "" if _actor_mode and _actor_desk.entity.family != "vroid" else _body_controls_path()
	if not controls.is_empty() and not FileAccess.file_exists(controls):
		_feedback("Модуль управления позой Body Follow недоступен.")
		return
	var model_path := _selected_model_path()
	var source := _act_source(model_path)
	var at := str(_review_motion.current_animation_position)
	var appearance := FileAccess.get_sha256(_visual_path(model_path))
	var signature := ActorItemRuntime.StanceBoundaries.signature(_review_motion.get_animation(_review_clip))
	var previous := NativeExchange.load_review_job(_review_job_file())
	if previous.get("act", false) and not controls.is_empty() and FileAccess.file_exists(source) and previous.get("appearance") == appearance and _review_clip_matches(previous, _review_source.get_animation(_review_clip)):
		var previous_output: String = previous.path
		var previous_input := previous_output.get_base_dir().path_join("source.glb")
		var working := NativeExchange.saved_act_scene(previous_output.get_base_dir())
		if not working.is_empty() and FileAccess.file_exists(previous_input) and FileAccess.file_exists(previous_input + ".json") and NativeExchange.resume_stance_job(previous, working, signature):
			var args := PackedStringArray(["act-clip", source, _act_dir(model_path).path_join("incoming.glb"), previous_input, previous_output, controls, at, "--resume", working])
			if is_instance_valid(_actor_item_runtime) and not _preview_starting_item:
				var assignment := _review_assignment()
				var contacts := Exchange.contact_frames(Profile.read(_actor_item_runtime.library), assignment, _review_skeleton, _review_motion.get_node(_review_motion.root_node))
				var contacts_json := JSON.stringify(contacts)
				var file := previous_output.get_base_dir().path_join("contacts-%s.json" % contacts_json.sha256_text())
				var stream := FileAccess.open(file, FileAccess.WRITE)
				if stream == null:
					_feedback("Не удалось подготовить крепления для Blender.")
					return
				stream.store_string(contacts_json)
				stream.close()
				args.append_array(["--contacts", file])
			if _launch_bridge(args) > 0:
				_feedback("Открыта сохранённая рабочая сцена клипа. После Ctrl+S нажми «Вернуть из Blender».")
			return
	var session := _act_dir(model_path).path_join("clip-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(session) != OK:
		_feedback("Не удалось подготовить обмен клипом.")
		return
	var input := session.path_join("source.glb")
	var output := session.path_join("return.glb")
	var context := _review_exchange_context()
	if context.is_empty():
		_feedback("Клип нельзя открыть на скелете выбранной модели.")
		return
	var assignment := _review_assignment()
	var profile_library := _actor_item_runtime.library as AnimationLibrary if is_instance_valid(_actor_item_runtime) and not _preview_starting_item else (_review_source if not Profile.read(_review_source).is_empty() else null)
	if not assignment.is_empty():
		context.clip = context.clip.duplicate()
		context.clip.set_meta(Action.META,assignment.duplicate(true))
	var error := Exchange.export_player_clip(context.player, context.rig, context.clip, _review_clip, input, profile_library)
	if context.has("temporary"): context.temporary.free()
	if error != OK:
		_feedback("Не удалось передать клип: " + error_string(error))
		return
	var args := PackedStringArray(["live-clip", input, output, controls, at])
	var use_act := not controls.is_empty() and FileAccess.file_exists(source) and (str(assignment.get("weapon","")).is_empty() or profile_library != null)
	if use_act:
		args = PackedStringArray(["act-clip", source, _act_dir(model_path).path_join("incoming.glb"), input, output, controls, at])
	if _launch_bridge(args) > 0:
		_clip_exchange_jobs = {"job_file":_review_job_file(), "path":output, "model":_selected_model_path(), "library":_review.library_path, "stance_signature":signature,
			"clip":_review_clip, "original":_bridge_clip_state(_review_source.get_animation(_review_clip)),
			"appearance":appearance, "act":use_act}
		if NativeExchange.store_review_job(_review_job_file(), _clip_exchange_jobs) != OK:
			_feedback("Blender открыт. Не удалось сохранить сеанс возврата на диск.")
			return
		if use_act:
			_feedback("Запиши позу и сохрани сцену в Blender (Ctrl+S). Здесь нажми «Вернуть из Blender».")
		else:
			_feedback("Blender: N → Тело → Марионетка · править позу. Затем Animation Workshop → Вернуть клип.")

func _bridge_clip_properties(clip: Animation) -> Dictionary:
	var saved := {}
	for property in clip.get_property_list():
		if int(property.usage) & PROPERTY_USAGE_STORAGE:
			saved[property.name] = clip.get(property.name)
	return saved

func _bridge_clip_state(clip: Animation) -> PackedByteArray:
	return var_to_bytes(_bridge_clip_properties(clip))

func _review_assignment() -> Dictionary:
	if _actor_mode and not _actor_desk.selected_definition().is_empty():
		return Action.settings(_review_motion.get_animation(_review_clip))
	return Action.settings(_review_source.get_animation(_review_clip))


func _review_job_file() -> String:
	var key := _review_clip
	if _actor_mode and not _actor_desk.selected_definition().is_empty():
		key = StringName("%s/%s/%s" % [_actor_desk.entity.id, _actor_desk.slot, _review_clip])
	return NativeExchange.review_job_file(_act_dir(_selected_model_path()), _review.library_path, key)

func _review_clip_matches(job: Dictionary, clip: Animation) -> bool:
	if clip == null: return false
	# Text resources can reorder nested dictionaries between the authoring session and reload.
	var current := _bridge_clip_properties(clip)
	for field in ["original", "original_on_disk"]:
		var packed: Variant = job.get(field)
		if packed is PackedByteArray and not packed.is_empty():
			var previous: Variant = bytes_to_var(packed)
			if previous is Dictionary and previous == current: return true
	return false

func _update_review_clip_blender() -> void:
	if _return_in_progress or is_instance_valid(_return_picker) or not is_instance_valid(_review_motion): return
	var job_file := _review_job_file()
	var job := NativeExchange.load_review_job(job_file)
	if job.is_empty() and _clip_exchange_jobs.get("job_file") == job_file: job = _clip_exchange_jobs
	if job.get("library") != _review.library_path or job.get("clip") != _review_clip or job.get("model") != _selected_model_path():
		_feedback("Для выбранной модели и клипа нет сохранённого сеанса Blender.")
		return
	var original := _review_source.get_animation(_review_clip)
	if not _review_clip_matches(job, original):
		_feedback("Клип изменился в Ember. Открой его в Blender заново.")
		return
	if FileAccess.get_sha256(_visual_path(_selected_model_path())) != job.get("appearance", ""):
		_feedback("Модель обновилась. Открой клип в Blender заново.")
		return
	var output: String = job.path
	var directory := output.get_base_dir()
	var blend := NativeExchange.saved_act_scene(directory) if job.get("act", false) else ""
	var revision := FileAccess.get_sha256(blend) if not blend.is_empty() else ""
	if not NativeExchange.ready_return(output, blend, revision) and not blend.is_empty():
		output = directory.path_join("return-saved.glb")
		if not NativeExchange.ready_return(output, blend, revision):
			var args := PackedStringArray(["--background","--factory-startup","--disable-autoexec",blend,
				"--python-exit-code","1","--python",ProjectSettings.globalize_path(Exchange.HELPER),
				"--","saved-act-return",directory.path_join("source.glb"),output])
			var pid := OS.create_process(blender_executable, args)
			if pid <= 0:
				_feedback("Не удалось запустить Blender для чтения сохранённой сцены.")
				return
			_return_in_progress = true
			_feedback("Возвращаю сохранённую анимацию из Blender…")
			while OS.is_process_running(pid):
				await get_tree().create_timer(0.25).timeout
			_return_in_progress = false
			if OS.get_process_exit_code(pid) > 0 or not NativeExchange.ready_return(output, blend, revision) or FileAccess.get_sha256(blend) != revision:
				_feedback("Не удалось получить клип из сохранённой сцены. Сохрани позу в Blender и повтори возврат.")
				return
			if _review == null or _review_job_file() != job_file or NativeExchange.load_review_job(job_file).get("path", job.path) != job.path:
				_feedback("Возврат подготовлен. Выбери исходный клип и нажми «Вернуть из Blender».")
				return
			original = _review_source.get_animation(_review_clip)
			if not _review_clip_matches(job, original) or FileAccess.get_sha256(_visual_path(_selected_model_path())) != job.appearance:
				_feedback("Клип или модель изменились во время возврата. Рабочая сцена Blender сохранена.")
				return
	if not NativeExchange.ready_return(output, blend, revision):
		_feedback("В Blender заверши правку и нажми «Вернуть клип» в панели Ember.")
		return
	var receipt := FileAccess.get_sha256(output) + FileAccess.get_sha256(output + ".json")
	var mesh_file := preload("res://addons/animation_workshop/returned_item_template.gd").mesh_path(output)
	if FileAccess.file_exists(mesh_file): receipt += FileAccess.get_sha256(mesh_file)
	var context := _review_exchange_context(true)
	if context.is_empty(): return
	var selected := {"directory":directory, "returned_path":output, "player":context.player, "skeleton":context.rig,
		"original":context.clip, "id":_review_clip}
	var edited := NativeExchange.returned_clip(selected)
	var sent := Exchange.import_player_clip(context.player,context.rig,Animation.new(),_review_clip,directory.path_join("source.glb"),false,true)
	if context.has("temporary"): context.temporary.free()
	if edited == null or sent == null:
		_feedback("Не удалось сравнить возвращённый клип с отправленной версией Blender.")
		return
	var authored := Exchange.authored_channels(output)
	var channels := ReturnSelection.changes(sent,edited,context.rig,authored)
	# A later Blender save can intentionally restore a previously imported channel to baseline.
	var prior_channels: Array = job.get("returned_channels",[])
	if not prior_channels.is_empty():
		var current_changes := ReturnSelection.changes(context.clip,edited,context.rig,authored)
		for key in prior_channels:
			if current_changes.has(key): channels[key] = true
	var packed := _review.load_model(_review.default_model)
	if packed == null:
		_feedback("Не найдена исходная модель библиотеки.")
		return
	var base := packed.instantiate()
	var base_rig := ReviewSet.skeleton_in(base)
	var base_motion := ActorAnimations.player_in(base)
	var base_root := base_motion.get_node_or_null(base_motion.root_node) if base_motion != null else null
	if base_rig == null or base_root == null:
		base.free()
		_feedback("Не удалось открыть исходный скелет библиотеки.")
		return
	var adapted := ReviewSet._adapt_clip(edited, context.rig, base_rig,
		context.root.get_path_to(context.rig), base_root.get_path_to(base_rig))
	var previous_profile := Profile.read(_review_source)
	if adapted == null:
		base.free()
		_feedback("Правку не удалось вернуть к исходному скелету.")
		return
	var preview_file := Profile.USER_DIR.path_join("return-preview/library.tres")
	var prop_result := Exchange.returned_item_profile(_review_source,adapted,base_rig,output,preview_file,context.rig)
	var returned_profile: Dictionary = prop_result.get("profile",{})
	var info_path := directory.path_join("source.glb.json")
	var src_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(info_path)) if FileAccess.file_exists(info_path) else {}
	if not src_data is Dictionary:
		base.free()
		_feedback("Не удалось прочитать сведения об отправленном клипе.")
		return
	var changes_item := not returned_profile.is_empty() or ReturnSelection.marker_state(sent,true) != ReturnSelection.marker_state(edited,true)
	var incoming_settings := Action.settings(edited)
	for field in ["draw_keys","regrip_keys","support_contact"]:
		var fallback: Variant = "off" if field == "support_contact" else []
		if incoming_settings.get(field,fallback) != src_data.get(field,fallback): changes_item = true
	if changes_item and not prop_result.has("error"): channels[ReturnSelection.ITEM] = true
	if not is_equal_approx(sent.length,edited.length) or ReturnSelection.marker_state(sent,false) != ReturnSelection.marker_state(edited,false):
		channels[ReturnSelection.TIMING] = true
	if channels.is_empty():
		_feedback(prop_result.get("error","В клипе нет изменений относительно отправленной версии."))
		base.free()
		return
	var rig_path := base_root.get_path_to(base_rig)
	var dialog := ReturnPicker.new()
	add_child(dialog)
	_return_picker = dialog
	var choices_file := Profile.USER_DIR.path_join("return-selection.cfg")
	var preferences := ConfigFile.new()
	preferences.load(choices_file)
	var choices_key := (_review.library_path + "::" + String(_review_clip)).sha256_text()
	var excluded: Array = preferences.get_value(choices_key,"excluded",[])
	var motion := _review_motion
	var id := _review_clip
	var loaded := motion.get_animation_library(&"")
	var prior := loaded.get_animation(id)
	var at := motion.current_animation_position
	var playing := motion.is_playing()
	var runtime := _actor_item_runtime
	var prior_profile: Dictionary = runtime.profile if is_instance_valid(runtime) else {}
	var preview_profile := prior_profile.duplicate(true)
	if not returned_profile.is_empty() and is_instance_valid(runtime):
		for section in ["items","loadout","grips","holsters"]:
			for key in returned_profile.get(section,{}):
				var value: Variant = returned_profile[section][key]
				if previous_profile.get(section,{}).get(key) == value: continue
				if section in ["grips","holsters"]:
					value = preload("res://addons/animation_workshop/character_import.gd").adapt_binding(value,base_rig,_review_skeleton)
				preview_profile[section][key] = value
	var restore_prop := func(profile: Dictionary):
		if is_instance_valid(runtime) and not is_same(runtime.profile,profile):
			runtime.clear_items()
			runtime.profile = profile
	dialog.setup("%s · %s" % [_actor_desk.entity.get("name","") if _actor_mode else _review_model_id,incoming_settings.get("title",String(id))],
		channels,base_rig,viewport.get_texture(),edited.length,at,excluded,ui_scale)
	if prop_result.has("error"): dialog.show_issue(prop_result.error)
	var preview_change := func(before: bool):
		if motion != _review_motion or not is_instance_valid(motion): return
		var time := motion.current_animation_position
		var moving := motion.is_playing()
		var preview_clip := prior
		if not before:
			var candidate := ReturnSelection.merge(original,adapted,dialog.selection)
			if not _actor_reference.is_empty():
				preview_clip = _actor_preview_animation(motion,_review_skeleton,candidate)
			else:
				preview_clip = ReviewSet._adapt_clip(candidate,base_rig,_review_skeleton,rig_path,motion.get_node(motion.root_node).get_path_to(_review_skeleton))
		if preview_clip == null: return
		restore_prop.call(preview_profile if not before and dialog.selection.get(ReturnSelection.ITEM,false) and not returned_profile.is_empty() else prior_profile)
		motion.stop()
		loaded.add_animation(id,preview_clip)
		_apply_review_pose(time,moving)
	dialog.view_input.connect(_view_input)
	dialog.preview_changed.connect(preview_change)
	dialog.seek_requested.connect(func(time): _apply_review_pose(time,false))
	dialog.play_requested.connect(func(): _apply_review_pose(0.0 if motion.current_animation_position >= motion.current_animation_length else motion.current_animation_position,not motion.is_playing()))
	dialog.frame_source = func(): return motion.current_animation_position if is_instance_valid(motion) else 0.
	var disk_revision := FileAccess.get_sha256(_review.library_path)
	dialog.popup_centered()
	motion.pause()
	preview_change.call(false)
	var apply: bool = await dialog.decision
	var chosen := dialog.selection.duplicate()
	_return_picker = null
	dialog.hide()
	dialog.queue_free()
	if is_instance_valid(motion) and motion == _review_motion and id == _review_clip:
		restore_prop.call(prior_profile)
		motion.stop()
		loaded.add_animation(id,prior)
		_apply_review_pose(at,playing)
	if not apply or not chosen.values().has(true):
		base.free()
		return
	if _review == null or _review_job_file() != job_file or FileAccess.get_sha256(_review.library_path) != disk_revision or not _review_clip_matches(job,_review_source.get_animation(id)):
		base.free()
		_feedback("Клип обновился во время просмотра. Повтори сравнение с Blender.")
		return
	var current_receipt := FileAccess.get_sha256(output) + FileAccess.get_sha256(output + ".json")
	if FileAccess.file_exists(mesh_file): current_receipt += FileAccess.get_sha256(mesh_file)
	if current_receipt != receipt or not is_instance_valid(context.rig) or FileAccess.get_sha256(_visual_path(_selected_model_path())) != job.get("appearance",""):
		base.free()
		_feedback("Исходные данные изменились во время выбора. Повтори возврат.")
		return
	returned_profile = {}
	if chosen.get(ReturnSelection.ITEM,false):
		var confirmed_prop := Exchange.returned_item_profile(_review_source,adapted,base_rig,output,_review.library_path,context.rig)
		if confirmed_prop.has("error"):
			base.free()
			_feedback(confirmed_prop.error)
			return
		returned_profile = confirmed_prop.get("profile",{})
	base.free()
	var replacement := ReturnSelection.merge(original,adapted,chosen)
	var error := NativeExchange.back_up_library(_review.library_path)
	if not error.is_empty():
		_feedback(error)
		return
	var path := _review.library_path
	var related := {}
	var previous_related := {}
	if not returned_profile.is_empty():
		var old_binding := Action.settings(original)
		var new_binding := Action.settings(replacement)
		for name in _review_source.get_animation_list():
			if name == _review_clip: continue
			var other := _review_source.get_animation(name)
			var settings := Action.settings(other)
			if settings.get("weapon", "") != new_binding.get("weapon", ""): continue
			var next := settings.duplicate(true)
			for kind: String in ["grip", "holster"]:
				var standard := "back" if kind == "holster" else "right"
				var former: String = old_binding.get(kind, standard)
				if settings.get(kind, standard) == former and new_binding.get(kind, former) != former:
					next[kind] = new_binding[kind]
			if next != settings:
				previous_related[name] = other
				related[name] = other.duplicate()
				related[name].set_meta(Action.META, next)
	if not _save_bridge_clip(_review_source, path, _review_clip, replacement, original, returned_profile, related, job): return
	var undo_profile := previous_profile if not returned_profile.is_empty() else {}
	var redo_args := [_review_source,path,id,replacement,original,returned_profile,related,job_file,job.path,receipt]
	var undo_args := [_review_source,path,id,original,replacement,undo_profile,previous_related,job_file,job.path,job.get("applied","")]
	if undo_history != null:
		undo_history.create_action("Вернуть выбранные части клипа из Blender")
		undo_history.add_do_method.callv([self,"_restore_return_clip"] + redo_args)
		undo_history.add_undo_method.callv([self,"_restore_return_clip"] + undo_args)
		undo_history.commit_action(false)
	else:
		history.create_action("Вернуть выбранные части клипа из Blender")
		history.add_do_method(_restore_return_clip.bindv(redo_args))
		history.add_undo_method(_restore_return_clip.bindv(undo_args))
		history.commit_action(false)
	for key in chosen:
		excluded.erase(key)
		if not chosen[key]: excluded.append(key)
	preferences.set_value(choices_key,"excluded",excluded)
	preferences.save(choices_file)
	job.original = _bridge_clip_state(replacement)
	# Text resources normalize animation metadata when the editor opens them again.
	var persisted := ResourceLoader.load(path, "AnimationLibrary", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
	if persisted != null and persisted.has_animation(_review_clip):
		job.original_on_disk = _bridge_clip_state(persisted.get_animation(_review_clip))
	for key in chosen:
		if chosen[key] and key not in prior_channels: prior_channels.append(key)
	job.returned_channels = prior_channels
	job.applied = receipt
	_clip_exchange_jobs = job
	if NativeExchange.store_review_job(job_file, job) != OK:
		_feedback("Клип сохранён в библиотеке. Не удалось обновить запись сеанса.")
		return
	_feedback("Клип обновлён в той же библиотеке. Текущий кадр сохранён.")

func _restore_return_clip(source: AnimationLibrary, path: String, id: StringName, clip: Animation, expected: Animation, profile: Dictionary, related: Dictionary, job_file: String, output: String, receipt: String) -> void:
	var session := NativeExchange.load_review_job(job_file)
	var same_job: bool = session.get("path","") == output
	var guard := {"original": _bridge_clip_state(expected)}
	if same_job and _review_clip_matches(session,expected): guard = session
	if not _save_bridge_clip(source,path,id,clip,expected,profile,related,guard): return
	if same_job:
		session.original = _bridge_clip_state(clip)
		var disk := ResourceLoader.load(path,"AnimationLibrary",ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
		session.original_on_disk = _bridge_clip_state(disk.get_animation(id))
		session.applied = receipt
		NativeExchange.store_review_job(job_file,session)
		if _clip_exchange_jobs.get("path","") == output: _clip_exchange_jobs = session

func _build_pose_menu() -> void:
	var menu := _pose_menu.get_popup()
	menu.clear()
	var path: String = _actor_reference.get("library", "")
	var writable := path.get_extension() in ["tres", "res"] and FileAccess.file_exists(path)
	var is_stance: bool = Action.settings(_review_source.get_animation(_review_clip)).get("role", "") == "stance"
	if is_stance:
		menu.add_item("Текущий кадр → вся стойка…", HOLD_CURRENT_FRAME)
		menu.set_item_disabled(menu.get_item_index(HOLD_CURRENT_FRAME), not writable)
	menu.add_item("Запомнить позу на этом кадре", 0)
	var source := _review_source.get_animation(_review_clip)
	if Action.settings(source).get("slot") in ["equip", "unequip"]:
		menu.add_item("Запомнить кадр исходного клипа", COPY_AUTHORED_POSE)
		menu.set_item_tooltip(menu.get_item_index(COPY_AUTHORED_POSE), "Взять авторские ключи до подгонки перехода к текущей стойке.")
	if _copied_pose != null:
		menu.add_separator(_pose_label)
		if is_stance:
			menu.add_item("Примерить на всю стойку", 1)
		menu.add_item("Примерить в начале клипа", 2)
		menu.add_item("Примерить в конце клипа", 3)
		if not writable:
			for id in [1, 2, 3]:
				var index := menu.get_item_index(id)
				if index >= 0: menu.set_item_disabled(index, true)
	if not writable and (is_stance or _copied_pose != null):
		menu.add_separator("Для записи создай отдельный вариант клипа")


func _choose_pose_command(id: int) -> void:
	if not is_instance_valid(_review_motion) or _actor_reference.is_empty() or not _pose_preview.is_empty(): return
	var sampled := _copied_pose
	var reference := _pose_source
	var label_text := _pose_label
	if id in [0, COPY_AUTHORED_POSE, HOLD_CURRENT_FRAME]:
		var seconds := _review_motion.current_animation_position
		var authored := id == COPY_AUTHORED_POSE
		var clip := _review_source.get_animation(_review_clip) if authored else _review_motion.get_animation(_review_clip)
		sampled = ClipPose.capture(clip, seconds)
		if sampled.get_track_count() == 0:
			_feedback("На этом кадре нет доступных дорожек костей.")
			return
		reference = _actor_reference.duplicate()
		if not authored: reference.model = _model_choice
		label_text = "%s · %.2f с" % [_review_clip, seconds]
		if id in [0, COPY_AUTHORED_POSE]:
			_copied_pose = sampled
			_pose_source = reference
			_pose_label = label_text
			_feedback("Поза запомнена. Выбери целевой клип и открой «Перенос позы».")
			return
	if sampled == null: return
	var scene := _review.load_model(_review.default_model)
	if scene == null: return
	var pose := sampled
	if reference.model != scene.resource_path:
		var model := scene.instantiate()
		var player := ActorAnimations.player_in(model)
		var rig := ReviewSet.skeleton_in(model)
		pose = ActorAnimations.clip_for(reference, player, rig, sampled) if player != null else null
		model.free()
	if pose == null:
		_feedback("Эта поза несовместима со скелетом выбранного клипа.")
		return
	var original := _review_source.get_animation(_review_clip)
	var placement := ClipPose.Placement.STANCE if id == HOLD_CURRENT_FRAME else (id - 1) as ClipPose.Placement
	var candidate := ClipPose.apply(original, pose, placement, Profile.read(_review_source).get("grips", {}))
	if candidate == null:
		_feedback("У позы и целевого клипа нет общих дорожек в маске костей.")
		return
	var adapted := _actor_preview_animation(_review_motion, _review_skeleton, candidate)
	if adapted == null: return
	var path: String = _review.library_path
	if path.get_extension() not in ["tres", "res"] or not FileAccess.file_exists(path):
		_feedback("Для записи создай отдельный вариант клипа.")
		return
	var loaded := _review_motion.get_animation_library(&"")
	var previous := loaded.get_animation(_review_clip)
	var at := _review_motion.current_animation_position
	var region: String = ["вся стойка", "начало клипа", "конец клипа"][placement]
	_pose_summary.text = "%s → %s · %s" % [label_text, _review_clip, region]
	_pose_summary.tooltip_text = "Изменится клип в библиотеке %s." % path.get_file()
	_pose_preview = {"motion":_review_motion, "library":loaded, "previous":previous, "at":at, "playing":_review_motion.is_playing(), "id":_review_clip,
		"path":path, "revision":FileAccess.get_sha256(path), "source":_review_source, "original":original,
		"state":_bridge_clip_state(original), "candidate":candidate}
	_review_motion.stop()
	loaded.add_animation(_review_clip, adapted)
	_apply_review_pose(original.length if placement == ClipPose.Placement.END else 0., false)
	_pose_confirmation.show()


func _finish_pose_preview(save: bool) -> void:
	if _pose_preview.is_empty(): return
	var job := _pose_preview
	_pose_preview = {}
	_pose_confirmation.hide()
	var current: bool = is_instance_valid(job.motion) and job.motion == _review_motion and _review_clip == job.id and _review_source == job.source
	if current: _review_motion.stop()
	job.library.add_animation(job.id, job.previous)
	if current: _apply_review_pose(job.at, job.playing)
	if not save: return
	if not current or FileAccess.get_sha256(job.path) != job.revision or _bridge_clip_state(_review_source.get_animation(job.id)) != job.state:
		_feedback("Клип изменился во время примерки. Примерь позу ещё раз.")
		return
	var error := NativeExchange.back_up_library(job.path)
	if not error.is_empty():
		_feedback(error)
		return
	if not _save_bridge_clip(job.source, job.path, job.id, job.candidate, job.original): return
	if undo_history != null:
		undo_history.create_action("Перенести позу в клип")
		undo_history.add_do_method(self, "_save_bridge_clip", job.source, job.path, job.id, job.candidate, job.original)
		undo_history.add_undo_method(self, "_save_bridge_clip", job.source, job.path, job.id, job.original, job.candidate)
		undo_history.commit_action(false)
	_feedback("Поза сохранена в клипе «%s»." % job.id)


func _save_bridge_clip(source: AnimationLibrary, path: String, id: StringName, edited: Animation, _fallback: Animation, profile: Dictionary = {}, related: Dictionary = {}, session: Dictionary = {}) -> bool:
	var revision := FileAccess.get_sha256(path)
	var latest := ResourceLoader.load(path, "AnimationLibrary", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
	if latest == null or not latest.has_animation(id):
		_feedback("Не удалось прочитать текущий клип из библиотеки.")
		return false
	if not session.is_empty() and not _review_clip_matches(session, latest.get_animation(id)):
		_feedback("Этот клип изменился на диске. Рабочая сцена Blender сохранена.")
		return false
	# A different item can be fitted in this library while Blender is open.
	if not profile.is_empty():
		var previous := Profile.read(source)
		var merged := Profile.read(latest).duplicate(true)
		for section in ["items","grips","holsters","loadout"]:
			var before: Dictionary = previous.get(section,{})
			var after: Dictionary = profile.get(section,{})
			var records: Dictionary = merged.get(section,{})
			var keys := before.keys()
			for key in after:
				if not before.has(key): keys.append(key)
			for key in keys:
				if before.get(key) == after.get(key): continue
				if records.get(key) != before.get(key) and records.get(key) != after.get(key):
					_feedback("Предмет или его крепление изменились в библиотеке после открытия сцены. Рабочая правка сохранена в Blender.")
					return false
				if after.has(key): records[key] = after[key]
				else: records.erase(key)
			if not records.is_empty() or merged.has(section): merged[section] = records
		profile = merged
	# Other clips can be edited while Blender is open. Merge into the on-disk library.
	var rebound := {}
	for name in related:
		if not latest.has_animation(name) or not source.has_animation(name):
			_feedback("Связанный клип удалён из библиотеки. Проверь назначение предмета.")
			return false
		var existing := latest.get_animation(name)
		var current := Action.settings(existing).duplicate(true)
		var original := Action.settings(source.get_animation(name))
		var proposed := Action.settings(related[name])
		for field in ["grip","holster"]:
			if original.get(field) == proposed.get(field): continue
			if current.get(field) != original.get(field) and current.get(field) != proposed.get(field):
				_feedback("В связанном клипе изменилось крепление. Проверь сохранённое назначение.")
				return false
			current[field] = proposed[field]
		var retained := existing.duplicate() as Animation
		retained.set_meta(Action.META,current)
		rebound[name] = retained
		latest.add_animation(name,retained)
	if not profile.is_empty(): latest.set_meta(Profile.META, profile)
	latest.add_animation(id, edited)
	var pending := path.get_basename() + ".bridge-%d-%d." % [OS.get_process_id(), Time.get_ticks_usec()] + path.get_extension()
	var error := ResourceSaver.save(latest, pending)
	if error == OK and FileAccess.get_sha256(path) != revision: error = ERR_BUSY
	if error == OK: error = DirAccess.rename_absolute(pending, path)
	if error != OK:
		DirAccess.remove_absolute(pending)
		_feedback("Не удалось сохранить клип: " + error_string(error))
		return false
	for name in rebound: source.add_animation(name, rebound[name])
	if not profile.is_empty(): source.set_meta(Profile.META, profile)
	source.add_animation(id, edited)
	if source == _review_source:
		_reload_native_model()
	return true


func _actor_equipment_library(source: AnimationLibrary, motion: AnimationPlayer, skeleton: Skeleton3D, model_path: String) -> AnimationLibrary:
	var original := (load(Profile.read(source).scene) as PackedScene).instantiate()
	var rig := ReviewSet.skeleton_in(original)
	var player := ActorAnimations.player_in(original)
	var view := ReviewSet.profile_for(source, rig, player.get_node(player.root_node).get_path_to(rig), model_path, motion.get_parent(), skeleton)
	original.free()
	if view == null: return null
	return ActorAnimations.apply_equipment(view, motion, skeleton, _actor_desk.entity.id, _actor_desk.draft)


func _install_review_stage(next: Dictionary, model_id: String) -> void:
	_clear_native_stage()
	_review_stage = next.stage
	_review_motion = next.motion
	_review_skeleton = next.skeleton
	_review_model_id = model_id
	if _actor_mode and not _actor_item_source.is_empty():
		var model := _review_motion.get_parent() as Node3D
		var source := _review_source if _review.library_path == _actor_item_source else ActorAnimations.library_for({"library":_actor_item_source}, true)
		_actor_source_model = load(Profile.read(source).scene) as PackedScene
		var library_view := _actor_equipment_library(source, _review_motion, _review_skeleton, _model_choice)
		if library_view != null:
			_actor_item_runtime = ActorItemRuntime.new()
			_review_skeleton.add_child(_actor_item_runtime)
			_actor_item_runtime.base_stance_source = func() -> Animation:
				return _review_motion.get_animation(_review.reference_pose) if _review_motion.has_animation(_review.reference_pose) else null
			var initial: StringName = _actor_desk.draft.starting_action_for(_actor_desk.entity.id) if _preview_starting_item else &""
			var error := _actor_item_runtime.configure(library_view, model, initial)
			if not error.is_empty(): _feedback(error)
			elif not _preview_starting_item:
				_review_motion.mixer_applied.connect(_sync_actor_item)
				_review_skeleton.skeleton_updated.connect(_sync_preview_catch)
	_sync_held_fit()

func _sync_actor_item() -> void:
	if not is_instance_valid(_actor_item_runtime) or not _review_motion.has_animation(_review_clip): return
	var id := _review_motion.assigned_animation
	if not _review_motion.has_animation(id): return
	var clip := _review_motion.get_animation(id)
	_actor_item_runtime.preview_attachment(clip, _review_motion.current_animation_position)


func _sync_preview_catch() -> void:
	if not is_instance_valid(_actor_item_runtime): return
	if _actor_desk.slot != "fishing_result" or _actor_item_runtime.active_id != ActorAnimations.FISHING_TOOL:
		if is_instance_valid(_preview_catch): _preview_catch.hide()
		return
	var palm := _actor_item_runtime.grip_world("fishing_left")
	var model := _actor_item_runtime.actor_root
	if not is_instance_valid(_preview_catch):
		_preview_catch = FishingPreview.new()
		model.add_child(_preview_catch)
		var fish: Dictionary = PreviewHerring.get("definition").fishing.duplicate()
		fish.id = PreviewHerring.get("item_id")
		_preview_catch.show_fish(fish, 0.30, palm.origin, Vector3.ZERO, 0.0, true)
	_preview_catch.show()
	_preview_catch.hold_fish_at(palm.origin, model.global_basis.z.normalized())


func _clear_native_stage() -> void:
	if not _pose_preview.is_empty(): _finish_pose_preview(false)
	if is_instance_valid(_return_picker): _return_picker.decision.emit(false)
	_actor_item_runtime = null
	_preview_catch = null
	if is_instance_valid(_fit_motion) and _fit_motion == _review_motion:
		_clear_arm_fit()
	if is_instance_valid(_review_motion) and sequence.playing == _review_motion: sequence.stop_playback()
	if is_instance_valid(_review_stage):
		_review_stage.hide()
		_review_stage.queue_free()
	_review_stage = null
	_review_motion = null
	_review_skeleton = null
	_review_model_id = ""

func _refresh_native_preview(at: float, playing: bool) -> void:
	var model_id := _review.default_model if _model_choice.is_empty() else _review.model_catalog.title_for(_model_choice)
	var error := "Эта модель несовместима с выбранной библиотекой. Выбери другую библиотеку или модель."
	if model_id.is_empty():
		_clear_native_stage()
		_report_preview(error)
		return
	var next := _build_review_stage(_review, _review_source, model_id)
	if next.is_empty():
		_clear_native_stage()
		_report_preview(error)
		return
	_install_review_stage(next, model_id)
	_start_review_clip(at, playing)
	_report_preview("")

func _select_model(index: int) -> void:
	sequence.stop_playback()
	preview_surface.clear()
	var path: String = _review_models.get_item_metadata(index)
	if path == _model_choice: return
	_model_choice = path
	_reset_arm_fit()
	if _review == null:
		var previous := _playback_stage().motion
		var at := previous.current_animation_position if is_instance_valid(previous) else 0.0
		var playing := is_instance_valid(previous) and previous.is_playing()
		_refresh_portable_preview(_playback_stage())
		if not is_instance_valid(_slot_stage): _start_raw_clip(at, playing)
	else:
		_reload_native_model()
	_sync_arm_fit()

func _set_library(value: AnimationLibrary) -> void:
	_reset_arm_fit()
	super._set_library(value)
	if is_instance_valid(_review_models):
		_refresh_portable_preview()
		if not is_instance_valid(_slot_stage) and is_instance_valid(_timeline): _start_raw_clip(0.0, false)
		_refresh_slot_candidate()
		_sync_arm_fit()

func _refresh_portable_preview(previous: Preview = null) -> void:
	if library == null or not is_instance_valid(stage.avatar): return
	var old := _portable_preview
	_portable_preview = null
	var source_path: String = Profile.read(library).scene
	var matches := _model_choice.is_empty() or _model_choice == source_path
	if not matches or not Characters.by_model(source_path).is_empty() or FileAccess.file_exists(_visual_path(_selected_model_path())):
		_portable_preview = _build_portable_preview()
	if matches or _portable_preview != null:
		var current := _playback_stage()
		if is_instance_valid(previous) and current != previous:
			current.copy_playback_from(previous)
		_refresh_motion_contexts(current)
		_report_preview("")
	else:
		_report_preview("Эта модель несовместима с выбранной библиотекой. Выбери другую библиотеку или модель.")
	if is_instance_valid(old):
		old.hide()
		old.queue_free()

func _build_portable_preview() -> Preview:
	var model_path := _selected_model_path()
	var scene := load(model_path) as PackedScene
	if scene == null: return null
	var model := scene.instantiate() as Node3D
	if model == null: return null
	var animation_root := stage.motion.get_node(stage.motion.root_node)
	var view := ReviewSet.profile_for(library, stage.skeleton, animation_root.get_path_to(stage.skeleton), model_path, model)
	if view == null:
		model.free()
		return null
	var target_rig := ReviewSet.skeleton_in(model)
	var player := model.get_node("Motion") as AnimationPlayer
	view = preload("res://scripts/ember_actor_animations.gd").with_running_context(view,scene,target_rig,player.get_node(player.root_node).get_path_to(target_rig))
	Clavicles.install(target_rig)
	WristVolume.use_on(ReviewSet.skeleton_in(model))
	var preview := Preview.new()
	stage.add_child(preview)
	if not preview.open(view, {"avatar":model, "error":""}).is_empty():
		preview.queue_free()
		return null
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.skin != null: mesh.skeleton = mesh.get_path_to(preview.skeleton)
	var published := ActPreview.load_visual(_visual_path(model_path))
	var parts: Array = _act_record(model_path).get("appearance_parts", {}).keys()
	if published != null and not ActPreview.attach(model, published, null, [], parts):
		published.free()
	_shade_preview(model,preview.skeleton,model_path)
	preview.assignments.diagnostic.connect(_feedback)
	return preview

func _shade_preview(model: Node3D, rig: Skeleton3D, path: String) -> void:
	const Visual = preload("res://scripts/ember_hoshi_visual.gd")
	const Hair = preload("res://scripts/ember_act_hair.gd")
	if rig.find_bone("J_Bip_C_Head") < 0: return
	var published: Node3D = model.get_meta("act_preview_visual") if model.has_meta("act_preview_visual") else null
	var finishes: Dictionary = Visual.CharacterOutline.read(path).finishes
	var roots := [model]
	if published != null: roots.append(published)
	for root: Node3D in roots:
		var meshes := []
		for mesh: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
			if not mesh.visible or (root != published and published != null and published.is_ancestor_of(mesh)): continue
			meshes.append(mesh)
		if meshes.is_empty(): continue
		var outlines := {}
		var materials: Array[ShaderMaterial] = []
		var faces := Visual.shade_surfaces(meshes,model.get_meta("hoshi_styling",{}),model.global_basis.y.length(),
			path == Visual.MIRA_AVATAR_PATH,root == published,outlines,materials)
		Visual.apply_clothing_values(materials,finishes)
		var controller := root.get_node_or_null("ActHairHighlights") as Hair
		if controller == null:
			var visual_rig := rig if root == model else ReviewSet.skeleton_in(root)
			controller = Hair.attach(root,visual_rig,path if root == model else "",outlines,materials,faces)
		else:
			controller.bind_faces(faces)
		if controller != null:
			controller.preview_sun = preview_light
			controller.refresh_light()


func _report_preview(message: String) -> void:
	_preview_error = message
	_update_preview_visibility()
	_camera()
	_feedback(message)

func _native_preview_center() -> Vector3:
	if not is_instance_valid(_review_stage) or (not transition_mode.button_pressed and not is_instance_valid(sequence.playing)):
		return Vector3.ZERO
	var sk := _review_skeleton
	if sk == null: return Vector3.ZERO
	var hip := sk.find_bone(&"J_Bip_C_Hips")
	if hip < 0: return Vector3.ZERO
	var offset := sk.global_basis * (sk.get_bone_global_pose(hip).origin - sk.get_bone_global_rest(hip).origin)
	return Vector3(offset.x, 0.0, offset.z)


func _camera() -> void:
	if not is_instance_valid(camera): return
	var model := _playback_stage().avatar if _review == null else _review_motion.get_parent() as Node3D if is_instance_valid(_review_motion) else null
	var height: float = model.get_meta("character_height", model.get_meta("hoshi_height", 1.6)) if is_instance_valid(model) else 1.6
	_preview_center = _native_preview_center() if is_instance_valid(_review_stage) else preview_focus(_playback_stage())
	var target := _preview_center + Vector3.UP * (height * 0.48) + _camera_pan
	if is_instance_valid(_slot_stage):
		target = Vector3.UP * 0.768 + _camera_pan
	elif _review != null and is_instance_valid(_review_stage):
		target += preview_surface.actor_offset(_review_stage)
	var ray := Vector3(sin(yaw) * cos(_orbit_pitch), sin(_orbit_pitch), cos(yaw) * cos(_orbit_pitch))
	camera.position = target + ray * distance * (1.0 if is_instance_valid(_slot_stage) else maxf(1.0, height / 1.6))
	camera.look_at(target)


func _playback_stage() -> Preview:
	return _portable_preview if is_instance_valid(_portable_preview) and not is_instance_valid(_socket_preview) else stage

func _socket_dialog(section: String) -> void:
	super._socket_dialog(section)
	_update_preview_visibility()
	_camera()

func _finish_socket_preview() -> void:
	super._finish_socket_preview()
	_update_preview_visibility()
	_camera()

func _filter_catalog(mine: bool) -> void:
	_catalog_scope.set_pressed_no_signal(mine)
	_catalog_all.set_pressed_no_signal(not mine)
	_refresh_clip_list()


func _refresh_catalog_packs() -> void:
	var selected: String = _catalog_pack.get_selected_metadata() if _catalog_pack.selected > 0 else ""
	_catalog_pack.clear()
	_catalog_pack.add_item("Все паки")
	_catalog_pack.select(0)
	for index in paths.size():
		var path: String = paths[index]
		_catalog_pack.add_item(libraries.get_item_text(index))
		_catalog_pack.set_item_metadata(index + 1, path)
		if path == selected: _catalog_pack.select(index + 1)


func _catalog_entries(source: AnimationLibrary, path: String, pack: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if source == null: return entries
	var personal := path.begins_with(Profile.USER_DIR + "/")
	var profile := Profile.read(source)
	var shared := preload(ActorAnimations.EQUIPMENT_LIBRARY)
	var base_profile := Profile.read(shared)
	for id in source.get_animation_list():
		var clip := source.get_animation(id)
		if id == &"RESET" or not ActorDesk._keyed(clip): continue
		var inherited := false
		if path == ActorAnimations.EQUIPMENT_LIBRARY: pack = "Общие движения"
		elif not profile.is_empty() and shared.has_animation(id):
			inherited = ActorDesk._same_pose_tracks(shared.get_animation(id), clip, base_profile.rig.rest, profile.rig.rest)
		var title := clip_title(clip, id)
		var original := String(clip.get_meta(FIT_VARIANT, ""))
		# Earlier fitted clips used an ID suffix and the word «вариант» in the title.
		var legacy := String(id).contains("_variant") and title.contains(" · вариант")
		entries.append({"path": path, "id": String(id), "title": title, "pack": pack,
			"inherited": inherited, "variant": personal and (not original.is_empty() or legacy), "original": original})
	return entries


func _catalog_pack_entries(path: String, pack: String) -> Array[Dictionary]:
	if path == _active_catalog_path():
		return _catalog_entries(_review_source if _review != null else library, path, pack)
	var stamp := FileAccess.get_modified_time(path)
	var cached: Dictionary = _catalog_cached.get(path, {})
	if not cached.is_empty() and cached.stamp == stamp:
		return cached.entries
	var source: AnimationLibrary
	if path.get_base_dir() == REVIEW_DIR:
		var review := load(path) as ReviewSet
		source = review.load_library() if review != null else null
	elif path.ends_with(".json"):
		source = Package.import_library(path)
	elif not path.is_empty():
		source = ResourceLoader.load(path, "AnimationLibrary", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
	var entries := _catalog_entries(source, path, pack)
	_catalog_cached[path] = {"stamp": stamp, "entries": entries}
	return entries


func _refresh_clip_list() -> void:
	if not is_instance_valid(_catalog_scope):
		super._refresh_clip_list()
		return
	var pack_filter: String = _catalog_pack.get_selected_metadata() if _catalog_pack.selected > 0 else ""
	var only_variants := _catalog_scope.button_pressed
	var query := clip_filter.text.to_lower().replace("_", " ").split(" ", false)
	var entries: Array[Dictionary] = []
	for index in paths.size():
		var path: String = paths[index]
		if not pack_filter.is_empty() and path != pack_filter: continue
		if only_variants and not path.begins_with(Profile.USER_DIR + "/"): continue
		for entry in _catalog_pack_entries(path, libraries.get_item_text(index)):
			if pack_filter.is_empty() and entry.inherited: continue
			if only_variants and not entry.variant: continue
			var haystack: String = ("%s %s %s %s" % [entry.title, entry.id, entry.pack, entry.original]).to_lower().replace("_", " ")
			var matches := true
			for word in query:
				if not haystack.contains(word):
					matches = false
					break
			if matches: entries.append(entry)
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var order: int = String(a.title).naturalnocasecmp_to(b.title)
		if order != 0: return order < 0
		return String(a.pack).naturalnocasecmp_to(b.pack) < 0)
	clips.clear()
	for entry in entries:
		var i := clips.add_item("%s  ·  %s" % [entry.title, String(entry.pack).trim_prefix("Mixamo · ")])
		clips.set_item_metadata(i, entry)
		var details := "%s\n%s" % [entry.title, entry.pack]
		if not String(entry.original).is_empty(): details += "\nИсходник: " + String(entry.original)
		clips.set_item_tooltip(i, details)
	_catalog_empty.visible = entries.is_empty()
	_catalog_empty.text = "Сохранённые подгонки появятся здесь." if only_variants and query.is_empty() and pack_filter.is_empty() else "Клипы не найдены."
	_restore_choices()


func _add_preview_to_queue() -> void:
	if is_instance_valid(sequence.playing): return
	if is_instance_valid(_slot_motion):
		var clip := _selected_animation()
		if clip == null: return
		var review := load(MIRA_REVIEW) as ReviewSet
		var scene: String = review.model_catalog.entries[review.default_model]
		var path := _slot_motion.get_node(_slot_motion.root_node).get_path_to(_slot_skeleton)
		sequence.append_clip(clip, _clip_heading.text, scene, path, "Слоты Миры")
	elif is_instance_valid(_fit_motion):
		var source := _fit_source()
		var scene: String = _review.model_catalog.entries[_review_model_id] if _review != null else Profile.read(_playback_stage().library).scene
		var path := _fit_motion.get_node(_fit_motion.root_node).get_path_to(source.skeleton)
		sequence.append_clip(_selected_animation(), _clip_heading.text, scene, path, "Подгонка")
	else:
		_queue_selected_clip()
	transition_mode.button_pressed = true


func _exchange_library_clip(returning: bool) -> void:
	if _actor_mode:
		if returning: _update_review_clip_blender()
		else: _open_review_clip_blender()
		return
	if _review == null:
		if library == null or not library.has_animation(picked): return
		if returning: return_blender()
		else: open_blender()
		return
	if not Engine.is_editor_hint():
		_feedback("Для правки игровой библиотеки открой вкладку «Анимации» в редакторе Godot.")
		return
	if is_instance_valid(_review_motion) and _review_motion.has_animation(_review_clip):
		if returning: _update_review_clip_blender()
		else: _open_review_clip_blender()


func _exchange_queue_clip(returning: bool) -> void:
	var index := sequence._index()
	if index < 0: return
	var entry := sequence.entries[index]
	var playback := _playback_stage()
	var motion := _review_motion if _review != null else playback.motion
	var skeleton := _review_skeleton if _review != null else playback.skeleton
	var profile := _review_source if _review != null and not Profile.read(_review_source).is_empty() else (null if _review != null else playback.library)
	if not is_instance_valid(motion) or not is_instance_valid(skeleton):
		_feedback("Сначала выбери модель для этой очереди.")
		return
	var scene: String = _review.model_catalog.entries[_review_model_id] if _review != null else Profile.read(profile).scene
	var path := motion.get_node(motion.root_node).get_path_to(skeleton)
	var job: Dictionary = entry.get("blender", {})
	if not job.is_empty() and (scene != job.scene or path != job.path):
		_feedback("Выбери модель, на которой эта строка была открыта в Blender.")
		return
	var selected := {"player": motion, "skeleton": skeleton, "id": &"queue_clip", "library": profile, "record": _act_record(scene), "model": scene,"capture":false,
		"at": motion.current_animation_position if motion.has_animation(motion.assigned_animation) else 0.0}
	if returning:
		if job.is_empty(): return
		selected.directory = job.directory
		selected.original = job.original
		var edited := NativeExchange.returned_clip(selected)
		if edited == null:
			_feedback("В Blender нажми «Вернуть клип» в панели Animation Workshop.")
			return
		_stop_sequence()
		entry.merge({"clip": edited, "scene": scene, "path": path}, true)
		_feedback("Клип обновлён в выбранной строке очереди.")
		return
	if job.is_empty():
		var clip := sequence._clip_for(entry, skeleton, scene, path)
		if clip == null:
			_feedback("Клип этой строки несовместим с выбранной моделью.")
			return
		var key := "queue-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
		var directory := ProjectSettings.globalize_path(NativeExchange.Exchange.WORK_DIR.path_join(key))
		job = {"scene": scene, "path": path, "directory": directory, "original": clip}
	selected.directory = job.directory
	selected.original = job.original
	var error := NativeExchange.start_blender(selected)
	if not error.is_empty():
		_feedback(error)
		return
	entry.blender = job
	_feedback("Открыта копия клипа строки. В Blender нажми «Вернуть клип», затем здесь «Вернуть в строку».")


func _activate_clip(index: int) -> void:
	_pick_catalog_clip(index, true)


func _put_sequence_clip(clip: Animation, title: String, scene: String, path: NodePath, source: String, replace: bool) -> bool:
	var changed := super._put_sequence_clip(clip, title, scene, path, source, replace)
	if replace and changed:
		sequence.entries[sequence._index()].erase("blender")
	return changed


func _has_clip_selection() -> bool:
	return not picked.is_empty()


func _queue_selected_clip(replace := false) -> void:
	if _review == null:
		super._queue_selected_clip(replace)
		return
	if not is_instance_valid(_review_motion) or not _review_motion.has_animation(_review_clip):
		_feedback("Выбери игровой клип в списке.")
		return
	var skeleton := _review_skeleton
	var root_node := _review_motion.get_node_or_null(_review_motion.root_node)
	if skeleton == null or root_node == null: return
	var scene: String = _review.model_catalog.entries[_review_model_id]
	var clip := _review_motion.get_animation(_review_clip).duplicate() as Animation
	clip.set_meta(MotionControls.NATIVE_PREVIEW_CLIP, _review_clip)
	var changed := _put_sequence_clip(clip, String(_review_clip), scene,
		root_node.get_path_to(skeleton), _review.title, replace)
	if changed:
		_feedback("Клип в очереди переходов.")


func open_mira_transitions() -> void:
	if not sequence.entries.is_empty():
		_feedback("Очередь уже заполнена. Твои клипы сохранены в ней.")
		return
	_request_navigation(_populate_mira_transitions)


func _populate_mira_transitions() -> void:
	var review := load(MIRA_REVIEW) as ReviewSet
	var game := review.load_library() if review != null else null
	var mixamo := load(NEUTRAL_STOPS) as AnimationLibrary
	if game == null or mixamo == null or not game.has_animation(&"run_stowed") or not game.has_animation(&"idle_stowed") or not mixamo.has_animation(&"run_to_stop"):
		_feedback("Не нашла клипы для примера Миры.")
		return
	var scene: String = review.model_catalog.entries.get(review.default_model, "")
	_close_review()
	_model_choice = ""
	clip_filter.clear()
	_load_library(NEUTRAL_STOPS)
	if library_file != NEUTRAL_STOPS or not is_instance_valid(stage.skeleton): return
	var skeleton_path := stage.motion.get_node(stage.motion.root_node).get_path_to(stage.skeleton)
	sequence.append_clip(game.get_animation(&"run_stowed"), "Бег Миры", scene, skeleton_path, "Ember")
	sequence.append_clip(mixamo.get_animation(&"run_to_stop"), "run to stop", scene, skeleton_path, "Action Adventure")
	sequence.append_clip(game.get_animation(&"idle_stowed"), "Ожидание Миры", scene, skeleton_path, "Ember")
	sequence.entries[0].exit_phase = 60.0
	sequence.entries[1].mask = "hips_legs"
	sequence.clips.select(1)
	sequence._select(1)
	_select_clip("run_to_stop")
	transition_mode.button_pressed = true
	_feedback("Проиграй пример. «Без выбранной» сравнит прямой переход при тех же фазах.")


func _pick(index: int) -> void:
	_pick_catalog_clip(index, false)


func _pick_catalog_clip(index: int, play: bool) -> void:
	if not is_instance_valid(_catalog_scope):
		super._pick(index)
		return
	if index < 0 or index >= clips.item_count: return
	var entry: Dictionary = clips.get_item_metadata(index)
	var same_pack: bool = entry.path == _active_catalog_path()
	if same_pack and not play and entry.id == (String(_review_clip) if _review != null else picked): return
	_request_navigation(_open_catalog_clip.bind(entry, play), same_pack)


func _open_catalog_clip(entry: Dictionary, play: bool) -> void:
	var path: String = entry.path
	var id: String = entry.id
	if path != _active_catalog_path():
		if path.get_base_dir() == REVIEW_DIR:
			_open_review(path)
		else:
			_close_review()
			if path == library_file and library != null:
				_refresh()
				_refresh_portable_preview()
				_update_state()
			else:
				_load_library(path)
	if path != _active_catalog_path(): return
	if _review == null:
		if library == null or not library.has_animation(id): return
		if picked != id: _select_clip(id)
	elif _review_source.has_animation(id) and _review_clip != StringName(id):
		if not _pose_preview.is_empty(): _finish_pose_preview(false)
		_reset_arm_fit()
		_review_clip = StringName(id)
		if is_instance_valid(_review_motion) and not is_instance_valid(sequence.playing):
			_start_review_clip(0.0, false)
		_refresh_slot_candidate()
		_sync_arm_fit()
	_restore_choices()
	if play:
		_show_library_clip()
		_toggle_transport()
		if _compact: _show_compact_panel(_preview_panel)


func _select_clip(id: String):
	_reset_arm_fit()
	super._select_clip(id)
	if not is_instance_valid(_slot_stage) and not is_instance_valid(sequence.playing): _start_raw_clip(0.0, false)
	_refresh_slot_candidate()
	_sync_arm_fit()


func _play_sequence(wait_for_release := false, skip_selected := false) -> void:
	if sequence.entries.is_empty():
		_feedback("Добавь клипы в очередь.")
		return
	if _arm_fit_bar.visible:
		_arm_fit_bar.hide()
		_sync_arm_fit()
	_close_slot_comparison()
	if _review == null:
		super._play_sequence(wait_for_release, skip_selected)
	elif is_instance_valid(_review_motion):
		var scene: String = _review.model_catalog.entries[_review_model_id]
		_feedback(sequence.play_on(_review_motion, _review_skeleton, scene, wait_for_release, skip_selected))


func _stop_sequence() -> void:
	if _review == null:
		var active := is_instance_valid(sequence.playing)
		super._stop_sequence()
		if active and _raw_preview and is_instance_valid(_timeline): _start_raw_clip(0.0, false)
	else:
		var active := is_instance_valid(sequence.playing)
		sequence.stop_playback()
		if active and is_instance_valid(_review_motion): _start_review_clip(0.0, false)


func _start_review_clip(at: float, playing: bool) -> void:
	_review_motion.stop()
	if _review_motion.has_animation(_review.reference_pose) and _review.reference_pose != _review_clip:
		_review_motion.play(_review.reference_pose)
		_review_motion.seek(0.0, true)
	_apply_review_pose(at, playing)

func _catalog_visibility_changed() -> void:
	_queue_layout()
	if not is_visible_in_tree() and is_instance_valid(_slot_motion): _slot_motion.pause()
	if not is_visible_in_tree() or _review == null:
		return
	_reload_native_model()

func refresh_review_preview() -> void:
	if _review == null: return
	_stop_sequence()
	_review_source = _review.load_library()
	_reload_native_model()


func _reload_native_model() -> void:
	var at := _review_motion.current_animation_position if _review_motion != null else 0.0
	var playing := _review_motion != null and _review_motion.is_playing()
	_refresh_native_preview(at, playing)

func _apply_review_pose(at: float, playing: bool) -> void:
	_review_motion.play(_review_clip)
	_ground_preview(_review_motion, _review_clip, _review_stage, _review_skeleton)
	var length := _review_motion.get_animation(_review_clip).length
	_review_motion.seek(clampf(at, 0.0, length), true)
	if not playing: _review_motion.pause()
	_update_transport()

func _process(dt: float) -> void:
	if is_visible_in_tree() and _actor_mode:
		_character_poll += dt
		if _character_poll >= 1.0:
			_character_poll = 0.0
			_refresh_character_list()
	if _review == null:
		super._process(dt)
	elif is_instance_valid(_review_motion) and is_instance_valid(sequence.playing):
		var sk := _review_skeleton
		if sk != null: preview_surface.update_stage(_review_stage, sk, _native_preview_center())
		_camera()
	if is_visible_in_tree():
		_transition_example.visible = sequence.entries.is_empty()
		_update_transport()

func _refresh_character_list() -> void:
	var state := PackedStringArray()
	for record in Characters.entries():
		state.append(record.id + record.name + ActPreview.revision(Characters.appearance_path(record.id))
			+ str(ResourceLoader.exists(Characters.card_path(record.id))))
	var signature := "\n".join(state)
	if signature == _character_directory_state: return
	_character_directory_state = signature
	_actor_desk.refresh_entities()
	if _review != null and not _actor_desk.entity.get("act_id", "").is_empty():
		_reload_native_model()
	elif _actor_desk.entity.get("native_edit", false) and not _actor_desk.entity.get("native_id", "").is_empty():
		_preview_native_actor(_actor_desk.entity)


func _preview_game() -> void:
	if not _preview_error.is_empty():
		_feedback(_preview_error)
		return
	if _actor_mode:
		if _actor_desk.has_changes():
			_feedback("Сохрани назначения перед проверкой на острове.")
		else:
			actor_game_requested.emit(_actor_desk.entity.id)
		return
	if _actor_mode:
		if _actor_desk.has_changes():
			_feedback("Сохрани назначения перед проверкой на острове.")
		elif not _actor_desk.entity.is_empty():
			actor_game_requested.emit(_actor_desk.entity.id)
		return
	if _review == null:
		if _portable_preview == null:
			super._preview_game()
		elif not form_dirty or apply_fields():
			if _portable_preview != null: game_requested.emit(_portable_preview.library)
	elif _review_motion != null:
		review_requested.emit(_review_path, _review_model_id)

func _shortcut_input(event: InputEvent) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if not _slots_panel.is_visible_in_tree() or focus == null or not _slots_panel.is_ancestor_of(focus):
		if _review == null: super._shortcut_input(event)
		return
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo or not event.is_command_or_control_pressed():
		return
	for child in get_children():
		if child is Window and child.visible: return
	if event.keycode != KEY_S and (focus is LineEdit or focus is TextEdit): return
	match event.keycode:
		KEY_S: _save_mira_slots()
		KEY_Z:
			if event.shift_pressed: _slots_history.redo()
			else: _slots_history.undo()
		KEY_Y: _slots_history.redo()
		_: return
	get_viewport().set_input_as_handled()


func _update_state() -> void:
	super._update_state()
	_sync_held_fit()
	caption.visible = not _actor_mode
	if _review != null:
		caption.text = "%s · %d движений" % [_review.title, clips.item_count]
		libraries.tooltip_text = _review.library_path
	if is_instance_valid(_save_button):
		_save_button.theme_type_variation = &"" if form_dirty else &"WorkshopPrimaryButton"
