@tool
extends AcceptDialog
## Source workspaces for the existing scene asset library. Only a checked export can be published.

const SceneAssets = preload("res://addons/ember_import/ember_scene_asset_library.gd")
const Facade = preload("res://addons/ember_import/ember_native_facade.gd")
const Rooms = preload("res://addons/ember_import/ember_native_rooms.gd")
const BlenderTools = preload("res://addons/ember_animation/native_blender_exchange.gd")
const HouseMeshes = preload("res://addons/ember_import/ember_house_mesh_edits.gd")
const HELPER := "res://addons/ember_import/ember_facade_blender.py"
const MODEL_DIR := "res://content/mesh_models"
const STAGE_DIR := "user://facade-authoring/stages"

var _host: Node
var _slot := ""
var _roof_edge := "ridge"
var _size := Vector2.ZERO
var _wall_depth := 0.375
var _working: Array[Dictionary] = []
var _busy := false
var _checked := {}
var _drafts: OptionButton
var _title: LineEdit
var _shape: OptionButton
var _variant: Button
var _status: Label
var _open: Button
var _check: Button
var _publish: Button
var _swing: Button
var _view: SubViewport
var _preview: Node3D
var _house: Node3D
var _scene: Node
var _apply_part: Callable
var _filter: LineEdit
var _restore_part: Button
var _part_choices: Array[Dictionary] = []
var _part_checked: ArrayMesh
var _part_stamp := ""


func _ready() -> void:
	name = "FacadeAssetAuthoring"
	ok_button_text = "Закрыть"
	var panel := VBoxContainer.new()
	add_child(panel)
	_drafts = OptionButton.new()
	_drafts.name = "FacadeDrafts"
	_drafts.item_selected.connect(_select_draft)
	panel.add_child(_drafts)
	_filter = LineEdit.new()
	_filter.name = "HouseMeshFilter"
	_filter.placeholder_text = "Найти деталь, например «Скаты» или «Лестница»"
	_filter.text_changed.connect(func(_value: String): _list_house_parts())
	_filter.hide()
	panel.add_child(_filter)
	var row := HBoxContainer.new()
	panel.add_child(row)
	_title = LineEdit.new()
	_title.name = "FacadeAssetTitle"
	_title.placeholder_text = "Название карточки"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_title)
	_shape = OptionButton.new()
	_shape.name = "FacadeAssetShape"
	_shape.add_item("Прямоугольная заготовка")
	_shape.add_item("Круглая заготовка")
	row.add_child(_shape)
	_variant = _action(row, "CopyFacadeDraft", "Сохранить как вариант", _copy_draft)
	var commands := HBoxContainer.new()
	panel.add_child(commands)
	_open = _action(commands, "OpenFacadeBlender", "Открыть в Blender", _open_blender)
	_check = _action(commands, "CheckFacadeAsset", "Проверить", _check_saved_source)
	_publish = _action(commands, "PublishFacadeAsset", "Опубликовать", _publish_checked)
	_restore_part = _action(commands, "RestoreHouseMesh", "Вернуть штатный меш", _restore_generated_part)
	_restore_part.hide()
	_swing = _action(commands, "SwingFacadeDoor", "Открыть дверь", _swing_preview)
	_swing.hide()
	var display := SubViewportContainer.new()
	display.custom_minimum_size = Vector2(592, 330)
	display.stretch = true
	panel.add_child(display)
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	display.add_child(_view)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 592
	panel.add_child(_status)


func _action(row: Container, id: String, label: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = label
	button.pressed.connect(pressed)
	row.add_child(button)
	return button


func open_for(host: Node, slot: String, dimensions: Vector2, depth: float, selected_path := "", roof_edge := "ridge") -> void:
	if _busy: return
	_house = null
	_filter.hide()
	_title.show()
	_drafts.fit_to_longest_item = true
	_open.text = "Открыть в Blender"
	_publish.text = "Опубликовать"
	_restore_part.hide()
	_host = host
	_slot = slot
	_roof_edge = "eave" if slot == "roof_eave" else roof_edge
	_size = dimensions
	_wall_depth = depth
	title = "Свой ассет · " + SceneAssets.FACADE_LABELS[slot]
	_check.text = "Проверить секции" if slot == "lot_fence" else "Проверить в стене"
	_shape.clear()
	_shape.add_item("Сплошная секция" if slot == "wall" else "Прямоугольная заготовка")
	_shape.add_item("Арка с проходом" if slot == "wall" else "Круглая заготовка")
	if slot == "wall":
		_shape.add_item("Прямая деревянная витрина")
		_shape.add_item("Выступающая витрина · 3 секции")
		_check.text = "Проверить секцию"
	if slot in ["roof_ridge", "roof_eave"]: _check.text = "Проверить на крыше"
	_refresh_drafts(selected_path.get_file().get_basename())
	_status.text = "Открой заготовку. Сохрани файл в Blender и вернись к проверке."
	popup_centered(Vector2i(620, 500))


func _refresh_drafts(selected_key := "") -> void:
	_working.clear()
	_drafts.clear()
	_drafts.add_item("Новый ассет")
	var selected := 0
	for folder in DirAccess.get_directories_at(MODEL_DIR):
		var draft := _read_json(_folder_for(folder).path_join("draft.json"))
		if draft.get("slot") != _slot or str(draft.get("key")) != folder: continue
		_working.append(draft)
		var info := SceneAssets.metadata(SceneAssets.path_for(SceneAssets.PREFIX + folder))
		var suffix := " · черновик" if info.is_empty() else " · в библиотеке"
		_drafts.add_item(str(draft.title) + suffix)
		if folder == selected_key: selected = _drafts.item_count - 1
	_drafts.select(selected)
	_select_draft(selected)


func _select_draft(index: int) -> void:
	if _slot == "house_mesh":
		_select_house_part()
		return
	_clear_preview()
	_title.editable = index == 0
	_title.text = "" if index == 0 else str(_working[index - 1].title)
	_shape.visible = _slot in ["window", "wall"] and index == 0
	_variant.visible = index > 0
	_shape.select(0)
	_sync_buttons()


func _sync_buttons() -> void:
	if _slot == "house_mesh":
		_sync_house_buttons()
		return
	var chosen := _drafts.selected > 0
	_drafts.disabled = _busy
	_title.editable = not _busy and not chosen
	_shape.disabled = _busy
	_open.disabled = _busy
	_check.disabled = _busy or not chosen
	_publish.disabled = _busy or _checked.is_empty()
	_swing.disabled = _busy
	_variant.disabled = _busy


func _new_workspace() -> String:
	var key := "facade_" + _slot + "_" + Crypto.new().generate_random_bytes(7).hex_encode()
	var folder := _folder_for(key)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
		_status.text = "Невозможно создать папку исходника."
		return ""
	var ignored := FileAccess.open(folder.path_join(".gdignore"), FileAccess.WRITE)
	if ignored == null:
		_status.text = "Невозможно подготовить исходник Blender."
		return ""
	ignored.close()
	return key


func _register_draft(key: String, caption: String) -> bool:
	var record := FileAccess.open(_folder_for(key).path_join("draft.json"), FileAccess.WRITE)
	if record == null:
		_status.text = "Не удалось записать карточку черновика."
		_sync_buttons()
		return false
	record.store_string(JSON.stringify({"slot": _slot, "title": caption, "key": key}))
	record.close()
	_refresh_drafts(key)
	return true


func _copy_draft() -> void:
	if _busy or _drafts.selected < 1: return
	var previous := _working[_drafts.selected - 1]
	var key := _new_workspace()
	if key.is_empty(): return
	var source := ProjectSettings.globalize_path(_folder_for(previous.key).path_join("detail.blend"))
	var target := ProjectSettings.globalize_path(_folder_for(key).path_join("detail.blend"))
	if DirAccess.copy_absolute(source, target) != OK:
		_status.text = "Не удалось скопировать сохранённый исходник."
		return
	if _register_draft(key, str(previous.title) + " · вариант"):
		_status.text = "Отдельный черновик готов. Проверь его и опубликуй новой карточкой."


func open_for_house(scene: Node, house: Node3D, commit: Callable, preferred: Node = null) -> void:
	if _busy: return
	_slot = "house_mesh"
	_scene = scene
	_house = house
	_apply_part = commit
	title = "Меши дома"
	_drafts.fit_to_longest_item = false
	_title.hide()
	_shape.hide()
	_variant.hide()
	_swing.hide()
	_filter.set_text("")
	_filter.show()
	_restore_part.show()
	_check.text = "Проверить из Blender"
	_publish.text = "Применить к дому"
	_list_house_parts(preferred)
	popup_centered(Vector2i(720, 505))


func _list_house_parts(preferred: Node = null) -> void:
	var previously := _current_house_part()
	if preferred == null: preferred = previously.get("node")
	_part_choices.clear()
	_drafts.clear()
	if is_instance_valid(_house):
		var search := _filter.text.strip_edges().to_lower()
		var saved := HouseMeshes.edits(_house)
		var entries := HouseMeshes.parts(_house)
		entries.sort_custom(func(a: Dictionary, b: Dictionary): return a.label.naturalnocasecmp_to(b.label) < 0)
		var selected := 0
		for saved_key: String in saved:
			if entries.any(func(entry: Dictionary): return entry.key == saved_key): continue
			entries.append({"key": saved_key, "label": saved[saved_key].get("label", saved_key), "node": null})
		for entry in entries:
			if not search.is_empty() and not entry.label.to_lower().contains(search): continue
			var suffix := ""
			if saved.has(entry.key):
				suffix = " · свой меш" if entry.node != null and HouseMeshes.fits(_house, entry.node, saved[entry.key]) \
					else " · нужна привязка"
			if preferred != null and entry.node == preferred: selected = _part_choices.size()
			_part_choices.append(entry)
			_drafts.add_item(entry.label + suffix)
			_drafts.set_item_tooltip(_drafts.item_count - 1, entry.label)
		if not _part_choices.is_empty(): _drafts.select(selected)
	_select_house_part()


func _current_house_part() -> Dictionary:
	var index := _drafts.selected
	return _part_choices[index] if index >= 0 and index < _part_choices.size() else {}


func _house_part_source(part: Dictionary) -> String:
	var saved: Dictionary = HouseMeshes.edits(_house).get(part.key, {})
	return saved.get("source", HouseMeshes.source_folder(_scene, _house, part.key).path_join("detail.blend"))


func _select_house_part() -> void:
	_clear_preview()
	_part_checked = null
	_part_stamp = ""
	var part := _current_house_part()
	if part.is_empty():
		_status.text = "Нет деталей по этому запросу."
	elif not is_instance_valid(part.node):
		_status.text = "Деталь исчезла при перестройке. Сохранённый исходник можно открыть в Blender."
	else:
		var node: GeometryInstance3D = part.node
		var record: Dictionary = HouseMeshes.edits(_house).get(part.key, {})
		var requires_check := not record.is_empty() and not HouseMeshes.fits(_house, node, record)
		_status.text = "Форма детали изменилась. Проверь сохранённый меш перед повторным применением." if requires_check else \
			"Открой деталь в Blender, сохрани файл и проверь результат. Коллизия остаётся у конструктора."
		_show_part_mesh(HouseMeshes.current_mesh(node))
	_sync_house_buttons()


func _sync_house_buttons() -> void:
	var part := _current_house_part()
	var available := is_instance_valid(_house) and _house.is_inside_tree() and not part.is_empty()
	_filter.editable = not _busy
	_drafts.disabled = _busy or not available
	var linked := available and is_instance_valid(part.node)
	var has_source := available and FileAccess.file_exists(_house_part_source(part))
	_open.disabled = _busy or not (linked or has_source)
	_check.disabled = _busy or not linked or not has_source
	_publish.disabled = _busy or not linked or _part_checked == null
	_restore_part.disabled = _busy or not available or not HouseMeshes.edits(_house).has(part.key)


func _open_house_part(launch := true) -> void:
	var part := _current_house_part()
	if part.is_empty() or not is_instance_valid(_house): return
	var blender := blender_path()
	if blender.is_empty():
		_status.text = "Укажи путь к Blender в настройках Godot или на вкладке «Анимации»."
		return
	var blend := _house_part_source(part)
	if not FileAccess.file_exists(blend):
		if not is_instance_valid(part.node): return
		if _scene.scene_file_path.is_empty():
			_status.text = "Сначала сохрани сцену карты."
			return
		var folder := blend.get_base_dir()
		if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
			_status.text = "Не удалось создать папку исходника."
			return
		var ignored := FileAccess.open(HouseMeshes.SOURCE_DIR.path_join(".gdignore"), FileAccess.WRITE)
		if ignored == null:
			_status.text = "Не удалось подготовить папку исходников."
			return
		ignored.close()
		var model := folder.path_join("generated.glb")
		var written := HouseMeshes.export_glb(part.node, model)
		if written != OK:
			_status.text = "Не удалось выгрузить деталь в Blender (" + error_string(written) + ")."
			return
		_busy = true
		_sync_house_buttons()
		_status.text = "Blender готовит исходник детали…"
		var error := await _run_blender(blender, folder, "", ["create_part",
			ProjectSettings.globalize_path(blend), ProjectSettings.globalize_path(model)])
		_busy = false
		_sync_house_buttons()
		if not error.is_empty():
			_status.text = error
			return
	if launch: _launch_file(blender, blend)


func _check_house_part() -> void:
	var part := _current_house_part()
	if part.is_empty() or not is_instance_valid(part.node): return
	var blender := blender_path()
	if blender.is_empty():
		_status.text = "Укажи путь к Blender в настройках Godot или на вкладке «Анимации»."
		return
	var blend := _house_part_source(part)
	var stamp := FileAccess.get_sha256(blend)
	if stamp.is_empty():
		_status.text = "Сначала сохрани исходник в Blender."
		return
	var stage := STAGE_DIR.path_join("mesh-" + blend.sha256_text().left(24))
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(stage)) != OK:
		_status.text = "Не удалось создать папку для проверки."
		return
	var model := stage.path_join("source.glb")
	if FileAccess.file_exists(model): DirAccess.remove_absolute(ProjectSettings.globalize_path(model))
	_part_checked = null
	_busy = true
	_sync_house_buttons()
	_status.text = "Читаю сохранённый меш…"
	var error := await _run_blender(blender, stage, blend, ["export_part", ProjectSettings.globalize_path(stage), "mesh"])
	_busy = false
	if not error.is_empty() or stamp != FileAccess.get_sha256(blend) or not is_instance_valid(part.node):
		_status.text = error if not error.is_empty() else "Исходник или деталь изменились. Повтори проверку."
		_sync_house_buttons()
		return
	_part_checked = HouseMeshes.import_glb(model)
	if _part_checked == null:
		_status.text = "В сохранённом файле нет пригодного меша детали."
	else:
		_part_stamp = stamp
		_clear_preview()
		_show_part_mesh(_part_checked)
		_status.text = "Предпросмотр сохранённого меша. «Применить к дому» записывает правку в карту."
	_sync_house_buttons()


func _show_part_mesh(mesh: Mesh) -> void:
	var sample := Node3D.new()
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	sample.add_child(visual)
	var bounds := mesh.get_aabb()
	var distance := maxf(bounds.size.length(), 0.25) * 1.65
	_show_preview(sample, bounds.get_center(), Vector3(0.6, 0.45, 1.0) * distance)


func _apply_checked_part() -> void:
	var part := _current_house_part()
	if _busy or part.is_empty() or _part_checked == null or not is_instance_valid(_house): return
	var source := _house_part_source(part)
	if FileAccess.get_sha256(source) != _part_stamp:
		_status.text = "Файл Blender изменился. Проверь его снова."
		return
	if _apply_part.call(_house, part, _part_checked, source):
		_list_house_parts(part.node)
		_status.text = "Меш применён. Ctrl+Z отменяет правку, Ctrl+S сохраняет карту."


func _restore_generated_part() -> void:
	var part := _current_house_part()
	if _busy or part.is_empty() or not is_instance_valid(_house): return
	if _apply_part.call(_house, part, null, ""):
		_list_house_parts(part.node)
		_status.text = "Штатный меш возвращён. Исходник Blender сохранён."


static func _folder_for(key: String) -> String:
	return MODEL_DIR.path_join(key).path_join("authoring")


static func _read_json(path: String) -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return value if value is Dictionary else {}


static func blender_path() -> String:
	var config := ConfigFile.new()
	config.load("user://animation-workshop/tools.cfg")
	var preferred: String = config.get_value("blender", "executable", BlenderTools.DEFAULT_BLENDER)
	if FileAccess.file_exists(preferred): return preferred
	var configured: String = EditorInterface.get_editor_settings().get_setting("filesystem/import/blender/blender_path")
	for candidate in [configured, configured.path_join("blender.exe")]:
		if FileAccess.file_exists(candidate): return candidate
	return ""


func _open_blender() -> void:
	if _busy: return
	if _slot == "house_mesh":
		await _open_house_part()
		return
	var executable := blender_path()
	if executable.is_empty():
		_status.text = "Укажи путь к Blender в настройках Godot или на вкладке «Анимации»."
		return
	if _drafts.selected > 0:
		var existing := _folder_for(_working[_drafts.selected - 1].key).path_join("detail.blend")
		_launch_file(executable, existing)
		return
	var caption := _title.text.strip_edges()
	if caption.is_empty():
		_status.text = "Введи название будущей карточки."
		_title.grab_focus()
		return
	var key := _new_workspace()
	if key.is_empty(): return
	var folder := _folder_for(key)
	var blend := folder.path_join("detail.blend")
	_busy = true
	_sync_buttons()
	_status.text = "Blender готовит заготовку…"
	var shape := "rectangle"
	if _shape.visible:
		if _slot == "wall": shape = ["rectangle", "arch", "display", "bay_display"][_shape.selected]
		elif _shape.selected == 1: shape = "round"
	var error := await _run_blender(executable, folder, "", ["create", ProjectSettings.globalize_path(blend),
		_slot, str(_size.x), str(_size.y), str(_wall_depth), shape])
	_busy = false
	if not error.is_empty():
		_status.text = error
		_sync_buttons()
		return
	if _register_draft(key, caption):
		_launch_file(executable, blend)


func _launch_file(executable: String, blend: String) -> void:
	if not FileAccess.file_exists(blend):
		_status.text = "Исходник Blender отсутствует."
		return
	var process := OS.create_process(executable, PackedStringArray([ProjectSettings.globalize_path(blend)]))
	_status.text = "Сохрани файл в Blender. Затем нажми «%s»." % _check.text if process > 0 else "Blender не запустился."


func _run_blender(executable: String, work: String, blend: String, values: Array) -> String:
	var error_file := work.path_join("error.txt")
	if FileAccess.file_exists(error_file): DirAccess.remove_absolute(ProjectSettings.globalize_path(error_file))
	var args := PackedStringArray(["--background", "--factory-startup", "--disable-autoexec"])
	if not blend.is_empty(): args.append(ProjectSettings.globalize_path(blend))
	args.append_array(PackedStringArray(["--python-exit-code", "1", "--python", ProjectSettings.globalize_path(HELPER), "--"]))
	args.append_array(PackedStringArray(values))
	var settings := ProjectSettings.globalize_path("user://facade-authoring/blender-background")
	if DirAccess.make_dir_recursive_absolute(settings) != OK: return "Не удалось открыть временный профиль Blender."
	const SETTINGS_ENV := "BLENDER_USER_RESOURCES"
	var had_settings := OS.has_environment(SETTINGS_ENV)
	var saved_settings := OS.get_environment(SETTINGS_ENV)
	OS.set_environment(SETTINGS_ENV, settings)
	var pid := OS.create_process(executable, args)
	if had_settings: OS.set_environment(SETTINGS_ENV, saved_settings)
	else: OS.unset_environment(SETTINGS_ENV)
	if pid <= 0: return "Blender не запустился."
	var deadline := Time.get_ticks_msec() + 120000
	while OS.is_process_running(pid):
		if Time.get_ticks_msec() > deadline:
			OS.kill(pid)
			return "Blender не завершил обработку."
		await get_tree().process_frame
	if FileAccess.file_exists(error_file): return FileAccess.get_file_as_string(error_file).strip_edges()
	return "" if OS.get_process_exit_code(pid) == 0 else "Blender не завершил обработку исходника."


func _check_saved_source() -> void:
	if _busy: return
	if _slot == "house_mesh":
		await _check_house_part()
		return
	if _drafts.selected <= 0: return
	var executable := blender_path()
	if executable.is_empty():
		_status.text = "Укажи путь к Blender в настройках Godot или на вкладке «Анимации»."
		return
	var draft := _working[_drafts.selected - 1]
	var blend := _folder_for(draft.key).path_join("detail.blend")
	var stamp := FileAccess.get_sha256(blend)
	if stamp.is_empty():
		_status.text = "Не найден сохранённый файл Blender."
		return
	var stage := STAGE_DIR.path_join(draft.key)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(stage)) != OK:
		_status.text = "Невозможно подготовить временный экспорт."
		return
	for name in ["profile.json", "source.glb"]:
		var path := stage.path_join(name)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_clear_preview()
	_busy = true
	_sync_buttons()
	_status.text = "Читаю сохранённый Blender-файл и строю пример…"
	var error := await _run_blender(executable, stage, blend, ["export", ProjectSettings.globalize_path(stage), _slot])
	_busy = false
	if not error.is_empty() or stamp != FileAccess.get_sha256(blend):
		_status.text = error if not error.is_empty() else "Файл изменился. Повтори проверку."
		_sync_buttons()
		return
	var profile := SceneAssets.authored_facade_profile(_slot, _read_json(stage.path_join("profile.json")))
	if profile.has("error"):
		_status.text = profile.error
		_sync_buttons()
		return
	var source := ProjectSettings.globalize_path(stage.path_join("source.glb"))
	var preview_error := _make_preview(source, profile)
	if not preview_error.is_empty():
		_status.text = preview_error
		_sync_buttons()
		return
	profile.title = draft.title
	profile.blend = blend
	_checked = {"draft": draft, "profile": profile, "source": source, "stamp": stamp}
	_status.text = "Проверка прошла. Можно опубликовать карточку «%s»." % draft.title
	_sync_buttons()


func _make_preview(source: String, profile: Dictionary) -> String:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_UNCOMPRESSED
	var imported := document.append_from_file(source, state)
	if imported != OK: return "Godot не прочитал временный GLB (" + error_string(imported) + ")."
	var model := document.generate_scene(state) as Node3D
	if model == null: return "Временный GLB не содержит 3D-сцены."
	# The editor's GLTFDocument can expose importer meshes before post-import conversion.
	for imported_mesh: ImporterMeshInstance3D in model.find_children("*", "ImporterMeshInstance3D", true, false):
		if imported_mesh.mesh == null: continue
		var mesh := MeshInstance3D.new()
		mesh.name = imported_mesh.name
		mesh.transform = imported_mesh.transform
		mesh.mesh = imported_mesh.mesh.get_mesh()
		imported_mesh.replace_by(mesh)
		imported_mesh.free()
	var bounds := SceneAssets.mesh_bounds(model)
	if not bounds.has_surface() or not bounds.size.is_finite():
		model.free()
		return "В коллекции Model нет меша с ненулевыми размерами."
	if _slot == "lot_fence": return _make_fence_preview(model, profile)
	if _slot == "wall": return _make_wall_preview(model, profile)
	if _slot in ["roof_ridge", "roof_eave"]: return _make_roof_detail_preview(model, profile)
	var door := _slot == "door"
	var kind := Facade.Plot.WALL_DOOR if door else Facade.Plot.WALL_WINDOW
	var options := Facade.Plot.opening_defaults(kind)
	Facade.use_authored_profile(options, profile)
	options.center = profile.size.x * 0.5 + 0.70
	var rect := Facade.opening_bounds(options)
	if not Facade.fit_authored_model(model, profile, rect):
		model.free()
		return "Не удалось совместить меш и контур выреза."
	var floor := func(at: Vector2) -> Vector3: return Vector3(at.x, 0, at.y)
	var height := maxf(2.9, rect.end.y + 0.40)
	var sample := Facade.Plot.make_wall(Vector2.ZERO, Vector2(profile.size.x + 1.40, 0),
		kind, floor, 1.0, 0.0, false, [], options, Color("d2bf9f"), 0, _wall_depth,
		null if door else model, 1.0, height)
	if sample == null:
		model.free()
		return "Не получается вырезать этот контур в пробной стене."
	if door:
		model.name = Facade.DOOR_INSERT
		sample.get_node("Wall/DoorPanel").hide()
		sample.get_node("Wall").add_child(model)
		if not Rooms.animate_facade_door(sample, options):
			sample.free()
			return "Не удалось проверить полотно и петлю двери."
	var aim := Vector3(options.center, rect.get_center().y, 0)
	_show_preview(sample, aim, Vector3(0.65, 0.15, maxf(rect.size.x * 1.5, rect.size.y * 2.0)))
	_swing.visible = door
	_swing.text = "Открыть дверь"
	return ""


func _make_roof_detail_preview(model: Node3D, profile: Dictionary) -> String:
	var section := SceneAssets.section_mesh(model)
	if section.is_empty():
		model.free()
		return "Экспорт детали кровли должен содержать один меш."
	var half_length := clampf(float(profile.pitch) * 3.0, 1.4, 3.0)
	var outline := PackedVector2Array([Vector2(-half_length, -1.0), Vector2(half_length, -1.0),
		Vector2(half_length, 1.0), Vector2(-half_length, 1.0)])
	var fascia := Facade.Plot.wall_finish(Color("48545e"), 0, 1.0)
	var sample := Facade.Plot.make_polygon_slab("PreviewRoof", outline, -0.16, 0.0, fascia) as StaticBody3D
	if sample == null:
		model.free()
		return "Не удалось собрать основание пробной крыши."
	var texture := Facade.Plot.ROOF_SLATE_SHINGLES
	var material := Facade.Plot.wall_finish(Color("9aa8af"), texture, 1.0)
	var form := Facade.Plot.ContourRoof.GABLE if _roof_edge == "ridge" else Facade.Plot.ContourRoof.HIPPED
	if not Facade.Plot.add_contour_roof_slopes(sample, outline, Transform2D.IDENTITY, 0.0,
			tan(deg_to_rad(35.0)), form, false, material, fascia):
		model.free()
		sample.free()
		return "Не удалось собрать пробную крышу."
	var slopes := sample.get_node("Slopes") as MeshInstance3D
	var cover := Facade.Plot.RoofCovering
	cover.apply(slopes, material, Facade.Plot.WALL_FINISHES[texture].roof_edge, 1.0)
	var details := {_roof_edge: {"mesh": section.node.mesh, "pose": section.pose, "profile": profile}}
	cover.apply_roof_details(slopes, details, cover.RIDGE_RISE_M - cover.RIDGE_DROP_M)
	model.free()
	if not sample.has_node(Facade.Plot.RoofCovering.DETAIL_NODES[_roof_edge]):
		sample.free()
		return "Не удалось разместить детали на пробной крыше."
	_show_preview(sample, Vector3(0, 0.33, 0), Vector3(half_length * 1.10, 2.1, half_length * 2.75))
	return ""


func _make_wall_preview(model: Node3D, profile: Dictionary) -> String:
	var size: Vector2 = profile.size
	var layout := Facade.wall_module_layout(profile, size.x, size.y)
	if layout.has("error"):
		model.free()
		return layout.error
	var floor := func(at: Vector2) -> Vector3: return Vector3(at.x, 0, at.y)
	var sample := Facade.Plot.make_wall(Vector2.ZERO, Vector2(size.x, 0), layout.kind, floor,
		1.0, 0.0, false, [], layout.options, Color("d2bf9f"), 0, 2.0 * profile.half_depth, null, 1.0, size.y)
	if sample == null:
		model.free()
		return "Не удалось собрать секцию с этим вырезом."
	Facade.fit_wall_module(sample, model, profile)
	var distance := maxf(size.x * 1.22, size.y * 1.95)
	_show_preview(sample, Vector3(size.x * 0.5, size.y * 0.5, 0), Vector3(distance * 0.32, distance * 0.12, distance))
	return ""


func _make_fence_preview(model: Node3D, profile: Dictionary) -> String:
	for child in model.find_children("*", "", true, false): child.owner = model
	var packed := PackedScene.new()
	var packed_ok := packed.pack(model) == OK
	model.free()
	if not packed_ok: return "Godot не смог прочитать меш секции."
	var width: float = profile.size.x
	var route := PackedVector2Array([Vector2.ZERO, Vector2(width * 2.25, 0), Vector2(width * 2.25, -width)])
	var grade := func(at: Vector2) -> Vector3: return Vector3(at.x, at.x * 0.10, at.y)
	var sample := Facade.Plot.make_fence_chain(route, grade, {"scene": packed, "profile": profile})
	if sample == null: return "Не удалось состыковать секции на пробной линии."
	var center := Vector3(width, profile.size.y * 0.55, -width * 0.25)
	var distance := maxf(width * 2.9, profile.size.y * 3.0)
	_show_preview(sample, center, Vector3(distance * 0.33, distance * 0.35, distance))
	return ""


func _show_preview(sample: Node3D, aim: Vector3, offset: Vector3) -> void:
	_preview = sample
	_view.add_child(sample)
	var camera := Camera3D.new()
	camera.name = "PreviewCamera"
	camera.fov = 35.0
	sample.add_child(camera)
	camera.look_at_from_position(aim + offset, aim)
	camera.make_current()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, 28, 0)
	sun.light_energy = 1.1
	sample.add_child(sun)
	var background := WorldEnvironment.new()
	background.environment = Environment.new()
	background.environment.background_mode = Environment.BG_COLOR
	background.environment.background_color = Color("4a535a")
	background.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	background.environment.ambient_light_color = Color.WHITE
	background.environment.ambient_light_energy = 0.65
	sample.add_child(background)


func _swing_preview() -> void:
	if not is_instance_valid(_preview): return
	var entry := _preview.get_node("НаружнаяДверь") as EmberInteract
	var leaf := entry.get_node("SwingLeaf") as Node3D
	var open := is_zero_approx(leaf.rotation.y)
	leaf.rotation_degrees.y = entry.swing_open_degrees if open else 0.0
	_swing.text = "Закрыть дверь" if open else "Открыть дверь"


func _clear_preview() -> void:
	_checked.clear()
	if is_instance_valid(_preview): _preview.free()
	_preview = null
	_swing.hide()


func _publish_checked() -> void:
	if _slot == "house_mesh":
		_apply_checked_part()
		return
	if _busy or _checked.is_empty(): return
	if FileAccess.get_sha256(_checked.profile.blend) != _checked.stamp:
		_status.text = "Исходник изменился. Проверь модель ещё раз перед публикацией."
		_publish.disabled = true
		return
	_busy = true
	_sync_buttons()
	var result: Dictionary = await _host.publish_facade_asset(_checked.draft, _checked.source, _checked.profile)
	_busy = false
	if not result.get("ok", false):
		_status.text = result.error
		_sync_buttons()
		return
	var key: String = _checked.draft.key
	var label: String = _checked.draft.title
	_refresh_drafts(key)
	_status.text = "«%s» в библиотеке. Выбери карточку в инструменте застройки." % label