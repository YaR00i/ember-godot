@tool
extends EditorPlugin

const Catalog = preload("res://addons/ember_animation/ember_animation_catalog.gd")
const WorkshopEntry = preload("res://addons/ember_animation/ember_animation_workshop_entry.gd")
const SocketInspector = preload("res://addons/ember_animation/ember_animation_socket_inspector.gd")
const NativeExchange = preload("res://addons/ember_animation/native_blender_exchange.gd")
const SCREEN := "Анимации"

var _entry := WorkshopEntry.new()
var _catalog: Catalog
var _menu: MenuButton
var _socket_inspector: EditorInspectorPlugin
var _opening := false
var _source_dialog: ConfirmationDialog
var _source_list: ItemList
var _source_caption: Label
var _source_player: WeakRef
var _source_names := PackedStringArray()
var _source_error: AcceptDialog

func _enter_tree() -> void:
	_catalog = Catalog.new()
	_catalog.undo_history = get_undo_redo()
	_catalog.hide()
	EditorInterface.get_editor_main_screen().add_child(_catalog)
	_catalog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_catalog.timeline_requested.connect(_open_timeline)
	_catalog.workshop_requested.connect(_open_workshop)
	_catalog.game_requested.connect(_preview_game)
	_catalog.mira_slots_game_requested.connect(func(): _launch_game_review(["--mira-slots-review", "--ember-movement-review"]))
	_catalog.review_requested.connect(_preview_native_game)
	_catalog.actor_game_requested.connect(func(actor): _launch_game_review(["--actor-animation-review", actor]))
	_catalog.native_clip_requested.connect(_open_native_clip)
	_catalog.native_blender_requested.connect(_exchange_native_clip)
	_socket_inspector = SocketInspector.new()
	add_inspector_plugin(_socket_inspector)
	_menu = MenuButton.new()
	_menu.text = SCREEN
	_menu.get_popup().add_item("Открыть мастерскую", 0)
	_menu.get_popup().add_item("Профиль выбранного AnimationPlayer", 1)
	_menu.get_popup().add_separator()
	_menu.get_popup().add_item("Редактировать выбранный клип в Blender", 4)
	_menu.get_popup().add_item("Вернуть выбранный клип из Blender", 5)
	_menu.get_popup().add_separator()
	_menu.get_popup().add_item("Открыть сцену анимаций Миры", 3)
	_menu.get_popup().id_pressed.connect(_menu_selected)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _menu)
	add_tool_menu_item("Ember: Анимации", _show_screen)
	if "--ember-open-transitions" in OS.get_cmdline_user_args():
		_open_transition_workshop.call_deferred()

func _exit_tree() -> void:
	# Godot 4.8 legacy main-screen docks are detached but not disposed by
	# the adapter. The plugin still owns this automatically created wrapper.
	if has_meta("_dock"):
		var main_screen_dock := get_meta("_dock") as Node
		if is_instance_valid(main_screen_dock): main_screen_dock.queue_free()
	remove_tool_menu_item("Ember: Анимации")
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _menu)
	_menu.queue_free()
	remove_inspector_plugin(_socket_inspector)
	_catalog.queue_free()
	if is_instance_valid(_source_dialog): _source_dialog.queue_free()
	if is_instance_valid(_source_error): _source_error.queue_free()

func _has_main_screen() -> bool:
	return true

func _get_plugin_name() -> String:
	return SCREEN

func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_base_control().get_theme_icon("AnimationPlayer", "EditorIcons")

func _make_visible(visible: bool) -> void:
	if not is_instance_valid(_catalog):
		return
	_catalog.visible = visible
	if visible and not _opening and not _catalog.has_source():
		_open_workshop.call_deferred()

func _show_screen() -> void:
	EditorInterface.set_main_screen_editor(SCREEN)


func _open_transition_workshop() -> void:
	# The main-screen dock becomes available after the editor enters the tree.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(_catalog): return
	_catalog._set_actor_mode(false)
	_catalog.open_mira_transitions()
	_show_screen()
	await get_tree().process_frame
	if _catalog.is_visible_in_tree() and _catalog.transition_mode.button_pressed:
		print("EMBER_TRANSITION_WORKSHOP_READY ", _catalog.sequence.entries.size(), " clips")

func _menu_selected(id: int) -> void:
	match id:
		0:
			_show_screen()
			_open_workshop()
		1:
			var players: Array[AnimationPlayer] = []
			for node in EditorInterface.get_selection().get_selected_nodes():
				if node is AnimationPlayer: players.append(node)
			if players.size() != 1:
				_selection_error("Выбери один AnimationPlayer в дереве сцены.")
				return
			_open_player(players[0])
		2: _entry.open(self, "socket_path")
		3: _entry.open(self, "player_path")
		4, 5: _exchange_selected_clip(id == 5)

func _exchange_selected_clip(returning: bool) -> void:
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	if nodes.size() != 1 or not nodes[0] is AnimationPlayer:
		_selection_error("Выбери AnimationPlayer в дереве сцены и клип на его шкале.")
		return
	_exchange_clip(nodes[0], returning)


func _exchange_native_clip(scene: String, clip: StringName, returning: bool) -> void:
	if not await _entry.open(self, "player_path", true, scene): return
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	var motion := nodes[0] as AnimationPlayer if nodes.size() == 1 else null
	if motion == null or not motion.has_animation(clip):
		_selection_error("Клип больше недоступен в исходной сцене.")
		return
	motion.assigned_animation = clip
	_exchange_clip(motion, returning)
	_show_screen()


func _exchange_clip(motion: AnimationPlayer, returning: bool) -> void:
	var selected := NativeExchange.selection(motion, EditorInterface.get_edited_scene_root())
	var error: String = selected.error
	if not error.is_empty():
		_selection_error(error)
		return
	if not returning:
		error = NativeExchange.start_blender(selected)
		if not error.is_empty():
			_selection_error(error)
		return
	var clip := NativeExchange.returned_clip(selected)
	if clip == null:
		_selection_error("В Blender выбери N → Animation Workshop → «Вернуть клип». Проверь, что это тот же клип и скелет.")
		return
	error = NativeExchange.back_up_library(selected.file)
	if not error.is_empty():
		_selection_error(error)
		return
	var previous_profile := NativeExchange.Profile.read(selected.library)
	var result := NativeExchange.Exchange.returned_item_profile(selected.library,clip,selected.skeleton,selected.directory.path_join("return.glb"),selected.file)
	if result.has("error"):
		_selection_error(result.error)
		return
	var profile: Dictionary = result.get("profile",{})
	var history := get_undo_redo()
	history.create_action("Вернуть клип из Blender", UndoRedo.MERGE_DISABLE, selected.player)
	if not profile.is_empty():
		history.add_do_method(selected.library,"set_meta",NativeExchange.Profile.META,profile)
		history.add_undo_method(selected.library,"set_meta",NativeExchange.Profile.META,previous_profile)
	history.add_do_method(selected.library, "add_animation", selected.id, clip)
	history.add_undo_method(selected.library, "add_animation", selected.id, selected.original)
	history.add_do_method(_catalog, "refresh_review_preview")
	history.add_undo_method(_catalog, "refresh_review_preview")
	history.commit_action()
	_selection_error("Клип «%s» обновлён в выбранной библиотеке. Ctrl+S запишет правку в проект." % selected.id)

func _selection_error(message: String) -> void:
	if not is_instance_valid(_source_error):
		_source_error = AcceptDialog.new(); _source_error.title = "Источник анимаций"
		_source_error.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(_source_error)
	_source_error.dialog_text = message
	_source_error.popup_centered_clamped(Vector2i(600, 180), 0.9)

func _open_player(player: AnimationPlayer) -> void:
	_source_names.clear()
	for key in player.get_animation_library_list():
		if not _catalog.Profile.read(player.get_animation_library(key)).is_empty(): _source_names.append(key)
	if _source_names.is_empty():
		_selection_error("У выбранного AnimationPlayer нет профиля мастерской. Выбери клип на шкале и нажми «Редактировать выбранный клип в Blender».")
		return
	if _source_names.size() == 1:
		_open_player_library(player, _source_names[0]); return
	if not is_instance_valid(_source_dialog):
		_source_dialog = ConfirmationDialog.new(); _source_dialog.title = "Библиотека выбранного AnimationPlayer"
		_source_dialog.ok_button_text = "Открыть"; _source_dialog.cancel_button_text = "Отмена"
		var content := VBoxContainer.new(); _source_dialog.add_child(content)
		_source_caption = Label.new(); _source_caption.clip_text = true
		_source_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; content.add_child(_source_caption)
		_source_list = ItemList.new(); _source_list.custom_minimum_size = Vector2(480, 150)
		_source_list.size_flags_vertical = Control.SIZE_EXPAND_FILL; content.add_child(_source_list)
		_source_dialog.confirmed.connect(_confirm_player_library)
		_source_list.item_activated.connect(func(_index): _source_dialog.hide(); _confirm_player_library())
		add_child(_source_dialog)
	_source_player = weakref(player); _source_list.clear()
	_source_caption.text = "У %s несколько профилей.\nВыбери библиотеку для личной копии." % player.name
	_source_caption.tooltip_text = str(player.get_path())
	var active_key := String(player.assigned_animation).get_slice("/", 0) if "/" in String(player.assigned_animation) else ""
	var preferred := 0
	for index in _source_names.size():
		var key := _source_names[index]
		var source := player.get_animation_library(key)
		_source_list.add_item("%s · %s · %d движений" % ["Основная" if key.is_empty() else key, _catalog.Profile.read(source).get("title", key), source.get_animation_list().size()])
		if key == active_key: preferred = index
	_source_list.select(preferred)
	_source_dialog.popup_centered_clamped(Vector2i(640, 280), 0.9)

func _confirm_player_library() -> void:
	var player := _source_player.get_ref() as AnimationPlayer if _source_player != null else null
	var selected := _source_list.get_selected_items()
	if not is_instance_valid(player): _selection_error("Выбранный AnimationPlayer больше недоступен."); return
	if selected.is_empty() or selected[0] >= _source_names.size(): return
	_open_player_library(player, _source_names[selected[0]])

func _open_player_library(player: AnimationPlayer, key: String) -> void:
	if not player.has_animation_library(key): _selection_error("Выбранная библиотека больше недоступна."); return
	var source := player.get_animation_library(key)
	var assigned := String(player.assigned_animation)
	var clip := assigned if key.is_empty() and "/" not in assigned else assigned.trim_prefix(key + "/") if not key.is_empty() and assigned.begins_with(key + "/") else ""
	var origin := "%s · %s" % [player.get_path(), "основная библиотека" if key.is_empty() else key]
	if not source.resource_path.is_empty(): origin += "\n" + source.resource_path
	_opening = true
	_catalog._set_actor_mode(false)
	var accepted := _catalog.open_library_resource(source, origin, clip)
	if accepted: _show_screen()
	_opening = false
	if not accepted: _selection_error(_catalog.feedback.text)

func _open_workshop() -> void:
	_catalog.refresh_libraries()

func _get_unsaved_status(for_scene: String) -> String:
	if not for_scene.is_empty() or not is_instance_valid(_catalog): return ""
	var status := _catalog.unsaved_status()
	if is_instance_valid(_catalog._actor_desk) and _catalog._actor_desk.has_changes():
		if not status.is_empty(): status += "\n"
		status += "Есть несохранённые назначения анимаций."
	if _catalog.has_unsaved_mira_slots():
		status += ("\n" if not status.is_empty() else "") + "Изменены слоты анимаций Миры."
	return status

func _save_external_data() -> void:
	if not is_instance_valid(_catalog): return
	if _catalog.has_unsaved_changes(): _catalog.save_library()
	if is_instance_valid(_catalog._actor_desk) and _catalog._actor_desk.has_changes():
		_catalog._actor_desk.save_assignments()
	if _catalog.has_unsaved_mira_slots(): _catalog._save_mira_slots()

func _preview_game(library:AnimationLibrary)->void:
	var path:="user://animation-workshop/game-preview.tres"
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if ResourceSaver.save(library,path)==OK:
		_launch_game_review(["--game", path])
	else:
		_catalog._feedback("Не удалось подготовить библиотеку для игровой проверки.")

func _preview_native_game(set_path: String, model_id: String) -> void:
	_launch_game_review(["--native-animation-review", set_path, model_id, "--mira-motion-trial"])

func _launch_game_review(arguments: PackedStringArray) -> void:
	var start := PackedStringArray([
		"--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tools/animation_workshop.gd",
		"--", "--animation-review",
	])
	start.append_array(arguments)
	var pid := OS.create_process(OS.get_executable_path(), start)
	if pid <= 0: _catalog._feedback("Не удалось запустить игровую проверку.")

func _open_native_clip(scene: String, clip: StringName) -> void:
	if not await _entry.open(self, "player_path", true, scene): return
	var selection := EditorInterface.get_selection().get_selected_nodes()
	var motion := selection[0] as AnimationPlayer if selection.size() == 1 else null
	if motion == null or not motion.has_animation(clip): return
	motion.assigned_animation = clip
	_open_timeline(motion)

func _open_timeline(motion: AnimationPlayer) -> void:
	EditorInterface.set_main_screen_editor("3D")
	EditorInterface.edit_node(motion)
