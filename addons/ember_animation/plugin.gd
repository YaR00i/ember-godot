@tool
extends EditorPlugin

const Catalog = preload("res://addons/ember_animation/ember_animation_catalog.gd")
const WorkshopEntry = preload("res://addons/ember_animation/ember_animation_workshop_entry.gd")
const SocketInspector = preload("res://addons/ember_animation/ember_animation_socket_inspector.gd")
const SCREEN := "Анимации"

var _entry := WorkshopEntry.new()
var _catalog: Catalog
var _selected_workshop_button: Button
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
	_socket_inspector = SocketInspector.new()
	add_inspector_plugin(_socket_inspector)
	_selected_workshop_button = Button.new()
	_selected_workshop_button.name = "OpenSelectedAnimationWorkshop"
	_selected_workshop_button.text = "Анимации выбранного…"
	_selected_workshop_button.tooltip_text = "Открыть библиотеку выбранного AnimationPlayer в мастерской Ember."
	_selected_workshop_button.pressed.connect(_open_selected_player)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _selected_workshop_button)
	EditorInterface.get_selection().selection_changed.connect(_refresh_selected_workshop)
	scene_changed.connect(_refresh_selected_workshop)
	_refresh_selected_workshop()

func _exit_tree() -> void:
	# Godot 4.8 legacy main-screen docks are detached but not disposed by
	# the adapter. The plugin still owns this automatically created wrapper.
	if has_meta("_dock"):
		var main_screen_dock := get_meta("_dock") as Node
		if is_instance_valid(main_screen_dock): main_screen_dock.queue_free()
	EditorInterface.get_selection().selection_changed.disconnect(_refresh_selected_workshop)
	scene_changed.disconnect(_refresh_selected_workshop)
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _selected_workshop_button)
	_selected_workshop_button.queue_free()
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

func _selected_player() -> AnimationPlayer:
	var selection := EditorInterface.get_selection().get_selected_nodes()
	return selection[0] as AnimationPlayer if selection.size() == 1 else null


func _refresh_selected_workshop(_scene: Node = null) -> void:
	var player := _selected_player()
	_selected_workshop_button.visible = player != null and not _workshop_libraries(player).is_empty()


func _open_selected_player() -> void:
	var player := _selected_player()
	if is_instance_valid(player):
		_open_player(player)


func _workshop_libraries(player: AnimationPlayer) -> PackedStringArray:
	var names := PackedStringArray()
	for key in player.get_animation_library_list():
		if not _catalog.Profile.read(player.get_animation_library(key)).is_empty():
			names.append(key)
	return names

func _selection_error(message: String) -> void:
	if not is_instance_valid(_source_error):
		_source_error = AcceptDialog.new(); _source_error.title = "Источник анимаций"
		_source_error.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(_source_error)
	_source_error.dialog_text = message
	_source_error.popup_centered_clamped(Vector2i(600, 180), 0.9)

func _open_player(player: AnimationPlayer) -> void:
	_source_names = _workshop_libraries(player)
	if _source_names.is_empty():
		_selection_error("У выбранного AnimationPlayer нет библиотеки с профилем мастерской. Обычные клипы редактируются в штатной панели анимации Godot.")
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
	var accepted := _catalog.open_library_resource(source, origin, clip)
	if accepted: _show_screen()
	_opening = false
	if not accepted: _selection_error(_catalog.feedback.text)

func _open_workshop() -> void:
	_catalog.refresh_libraries()

func _get_unsaved_status(for_scene: String) -> String:
	if not for_scene.is_empty() or not is_instance_valid(_catalog): return ""
	return _catalog.unsaved_status()

func _save_external_data() -> void:
	if is_instance_valid(_catalog) and _catalog.has_unsaved_changes():
		_catalog.save_library()

func _preview_game(library:AnimationLibrary)->void:
	var path:="user://animation-workshop/game-preview.tres"
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if ResourceSaver.save(library,path)==OK:
		OS.create_process("powershell.exe",PackedStringArray(["-NoProfile","-ExecutionPolicy","Bypass","-File",ProjectSettings.globalize_path("res://tools/animation_workshop_review.ps1"),"-Library",ProjectSettings.globalize_path(path)]))

func _open_timeline(motion: AnimationPlayer) -> void:
	EditorInterface.set_main_screen_editor("3D")
	EditorInterface.edit_node(motion)
