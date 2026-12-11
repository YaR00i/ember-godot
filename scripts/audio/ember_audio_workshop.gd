extends VBoxContainer

const Bank := preload("res://scripts/audio/ember_audio_bank.gd")
const Art := preload("res://scripts/ember_storybook_ui.gd")
const EVENT_LEVEL := [
	["gain", "Уровень, дБ", -70, 18, 0.1], ["gain_random", "Случайный уровень ± дБ", 0, 12, 0.1],
	["pitch", "Высота тона ×", 0.25, 4, 0.01], ["pitch_random", "Вариативность высоты ±", 0, 0.5, 0.01],
	["start", "Начало, с", 0, 3600, 0.01], ["end", "Конец, с (0 = вся запись)", 0, 3600, 0.01],
	["delay", "Задержка, с", 0, 20, 0.01], ["fade_in", "Нарастание, с", 0, 20, 0.01],
	["fade_out", "Затухание, с", 0, 20, 0.01], ["polyphony", "Полифония", 1, 22, 1],
	["priority", "Приоритет", -20, 20, 1], ["interval", "Минимальный интервал, с", 0, 60, 0.01]]
const EVENT_SPACE := [
	["unit_size", "Расстояние единичного усиления, м", 0.1, 150, 0.1],
	["distance", "Дальность, м", 0.1, 250, 0.1], ["pan", "Панорама 3D ×", 0, 4, 0.01],
	["cone", "Полуугол 0–90°, 91–180 = круговой", 0, 180, 1], ["cone_db", "Вне конуса, дБ", -60, 0, 0.1],
	["lowpass", "Частота дальнего фильтра, Гц", 100, 20500, 50],
	["filter_db", "Дальний фильтр, дБ", -60, 0, 0.1],
	["force_gain", "Сила контакта → уровень, дБ", -20, 20, 0.1],
	["force_pitch", "Сила контакта → высота", -0.5, 0.5, 0.01],
	["speed_gain", "Скорость → уровень, дБ", -20, 20, 0.1],
	["speed_pitch", "Скорость → высота", -0.5, 0.5, 0.01]]

var runtime: Node3D
var world: Node3D
var scene: Node3D
var bank: Resource
var _panel: PanelContainer
var selected := ""
var take := 0
var map_index := 0
var profile_id := "protagonist"
var _search: LineEdit
var _category: OptionButton
var _event_list: ItemList
var _event_editor: VBoxContainer
var _map_list: ItemList
var _map_editor: VBoxContainer
var _profile_editor: VBoxContainer
var _status: Label
var _monitor: Label
var _meter_rows: Dictionary = {}
var _mix_editor: VBoxContainer
var _compare: Timer
var _direction := 0
var _strength := 0.55
var _distance := 1.5
var _wet := false
var _elapsed := 0.0


static func mount(parent: VBoxContainer, map_scene: Node3D) -> void:
	var service := map_scene.get_node_or_null("AudioRuntime") as Node3D
	if service == null: return
	var front := Button.new()
	front.text = "Звуковая мастерская"
	front.toggle_mode = true
	parent.add_child(front)
	var shell := PanelContainer.new()
	shell.name = "AudioWorkshopPanel"
	shell.add_theme_stylebox_override("panel", Art.surface(Color("#fff4df"), Color("#ae7d46"), 16, 16, 2))
	shell.z_index = 24
	shell.hide()
	var menu: Control = map_scene.get("_journey")
	menu.add_child(shell)
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE)
	shell.offset_left = 45
	shell.offset_top = 82
	shell.offset_right = -45
	shell.offset_bottom = -45
	var workshop: VBoxContainer = load("res://scripts/audio/ember_audio_workshop.gd").new()
	workshop.scene = map_scene
	workshop.runtime = service
	workshop.world = map_scene.get_node_or_null("IslandAudio")
	workshop._panel = shell
	front.set_meta("audio_workshop", workshop)
	shell.add_child(workshop)
	workshop.set_meta("front", front)
	front.toggled.connect(func(on: bool) -> void:
		if on and workshop.get_child_count() == 0: workshop.build()
		shell.visible = on)
	menu.visibility_changed.connect(func():
		if not menu.visible and is_instance_valid(shell):
			front.set_pressed_no_signal(false)
			shell.hide())


func build() -> void:
	bank = runtime.bank
	theme = Art.theme_resource()
	var bar := HFlowContainer.new()
	add_child(bar)
	_button(bar, "Сохранить", func(): _result("Настройки сохранены", bank.save()))
	_button(bar, "Загрузить сохранённое", func(): bank.discard(); _refresh(); _status.text = "Восстановлены сохранённые настройки")
	_button(bar, "Отменить", func(): if bank.undo(): _refresh())
	_button(bar, "Повторить", func(): if bank.undo(true): _refresh())
	_button(bar, "Экспорт ZIP…", func(): _archive(false))
	_button(bar, "Импорт ZIP…", func(): _archive(true))
	_button(bar, "Закрыть мастерскую", func():
		var front: Button = get_meta("front")
		front.button_pressed = false)
	_status = _label(self, "")
	var pages := TabContainer.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.custom_minimum_size = Vector2(540, 315)
	pages.add_theme_stylebox_override("panel", Art.surface(Color("#fff9eb"), Color("#cfad7f"), 9, 8))
	pages.add_theme_stylebox_override("tab_selected", Art.surface(Color("#d8e6e4"), Color("#56777a"), 6, 8))
	pages.add_theme_stylebox_override("tab_unselected", Art.surface(Color("#f4e3c9"), Color("#b59a72"), 6, 8))
	for key: String in ["font_selected_color", "font_unselected_color", "font_hovered_color"]:
		pages.add_theme_color_override(key, Art.JOURNEY_INK)
	add_child(pages)
	_build_events(_page(pages, "События", false))
	_mix_editor = _page(pages, "Микшер")
	_build_mix()
	_build_map(_page(pages, "На карте", false))
	var profiles := _page(pages, "Привязки")
	var heroes: Array = bank.payload.profiles.keys()
	heroes.sort()
	_picker(profiles, "Персонаж", heroes, profile_id, func(value): profile_id = str(value); _show_profile())
	_profile_editor = _column(profiles)
	_show_profile()
	_build_diagnostics(_page(pages, "Диагностика"))
	_compare = Timer.new()
	_compare.wait_time = 1.45
	_compare.timeout.connect(_next_compare)
	add_child(_compare)
	visibility_changed.connect(_check_visibility)
	_filter()


func _page(tab: TabContainer, title: String, scroll := true) -> VBoxContainer:
	if not scroll:
		var col := _column(tab)
		col.name = title
		return col
	var wrapper := ScrollContainer.new()
	wrapper.name = title
	wrapper.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab.add_child(wrapper)
	return _column(wrapper)


func _build_events(parent: VBoxContainer) -> void:
	var filters := HFlowContainer.new()
	parent.add_child(filters)
	_search = LineEdit.new()
	_search.placeholder_text = "Поиск по названию или ID"
	_search.add_theme_color_override("font_placeholder_color", Art.MUTED)
	_search.custom_minimum_size.x = 195
	filters.add_child(_search)
	_search.text_changed.connect(func(_value): _filter())
	_category = OptionButton.new()
	_category.add_item("Все категории")
	for name: String in Bank.BUSES: _category.add_item(name)
	filters.add_child(_category)
	_category.item_selected.connect(func(_index): _filter())
	_button(filters, "Новое", func(): selected = bank.add_event(); _reset_filter())
	_button(filters, "Дублировать", func(): if not selected.is_empty(): selected = bank.add_event(selected); _reset_filter())
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(split)
	_event_list = ItemList.new()
	_event_list.custom_minimum_size = Vector2(165, 280)
	_event_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(_event_list)
	_event_list.item_selected.connect(func(i): selected = str(_event_list.get_item_metadata(i)); take = 0; _show_event())
	_event_editor = _editor(split)


func _reset_filter() -> void:
	_search.text = ""
	_category.select(0)
	take = 0
	_filter()


func _filter() -> void:
	_event_list.clear()
	var shown := -1
	var needle := _search.text.strip_edges().to_lower()
	var ids: Array = bank.payload.events.keys()
	ids.sort()
	for id: String in ids:
		var event: Dictionary = bank.event(id)
		if _category.selected > 0 and str(event.category) != _category.get_item_text(_category.selected): continue
		var title := str(event.name)
		if not needle.is_empty() and not (title + " " + id).to_lower().contains(needle): continue
		var index := _event_list.add_item(title if not title.is_empty() else id)
		_event_list.set_item_metadata(index, id)
		_event_list.set_item_tooltip(index, id)
		if selected == id: shown = index
	if shown < 0 and _event_list.item_count > 0:
		shown = 0
		selected = str(_event_list.get_item_metadata(0))
		take = 0
	if shown >= 0: _event_list.select(shown)
	else: selected = ""
	_show_event()


func _show_event() -> void:
	_empty(_event_editor)
	if _compare != null: _compare.stop()
	if selected.is_empty(): return
	var id := selected
	var row: Dictionary = bank.event(id)
	_label(_event_editor, id)
	_text(_event_editor, "Название", row.name, func(value): bank.change("events", id, "name", value))
	_text(_event_editor, "Описание", row.description, func(value): bank.change("events", id, "description", value))
	for key: String in ["category", "bus"]:
		_picker(_event_editor, "Категория" if key == "category" else "Шина", Bank.BUSES, row[key],
			func(value): bank.change("events", id, key, value))
	_group(_event_editor, "Записи и прослушивание")
	_show_takes(id, row)
	_group(_event_editor, "Воспроизведение")
	for spec: Array in EVENT_LEVEL: _bank_number(_event_editor, spec, row, "events", id)
	for item: Array in [["loop", "Зацикливание"], ["no_repeat", "Избегать повтора варианта"]]:
		_bank_toggle(_event_editor, item, row, "events", id)
	_event_picker(_event_editor, "Резервное событие", row.fallback, func(value): bank.change("events", id, "fallback", value))
	_group(_event_editor, "Пространство и зависимость от движения")
	_picker(_event_editor, "Затухание", ["Обратное расстояние", "Обратный квадрат", "Логарифмическое", "Без затухания"],
		["Обратное расстояние", "Обратный квадрат", "Логарифмическое", "Без затухания"][clampi(int(row.attenuation), 0, 3)],
		func(value): bank.change("events", id, "attenuation", ["Обратное расстояние", "Обратный квадрат", "Логарифмическое", "Без затухания"].find(value)))
	for spec: Array in EVENT_SPACE: _bank_number(_event_editor, spec, row, "events", id)
	for item: Array in [["spatial", "Звук в 3D"], ["reverb", "Реверберация помещения"], ["occlusion", "Приглушение за препятствием"]]:
		_bank_toggle(_event_editor, item, row, "events", id)


func _show_takes(id: String, row: Dictionary) -> void:
	var variants: Array = row.variants
	var buttons := HFlowContainer.new()
	_event_editor.add_child(buttons)
	_button(buttons, "Добавить файлы…", func(): _clips(id, -1))
	_button(buttons, "Случайный вариант", func(): _preview(-1))
	if variants.is_empty(): return
	take = clampi(take, 0, variants.size() - 1)
	var options := OptionButton.new()
	_event_editor.add_child(options)
	for i in variants.size():
		var path := str(variants[i].path)
		var origin := str(variants[i].get("source", ""))
		options.add_item("%s  %s" % [i + 1, origin if path.begins_with(Bank.LIBRARY) and not origin.is_empty() else path.get_file()])
	options.select(take)
	options.item_selected.connect(func(index): take = index; _show_event())
	var index := take
	var clip: Dictionary = Bank.VARIANT_DEFAULT.merged(variants[index], true)
	var audition := HFlowContainer.new()
	_event_editor.add_child(audition)
	_button(audition, "Слушать запись", func(): _preview(index))
	_button(audition, "Сравнить по очереди", func(): _direction = index; _next_compare(); _compare.start())
	_button(audition, "Стоп", func(): _compare.stop(); runtime.stop_audition())
	_button(audition, "Заменить…", func(): _clips(id, index))
	_button(audition, "Удалить", func():
		var updated: Array = variants.duplicate(true)
		updated.remove_at(index)
		bank.change("events", id, "variants", updated)
		_show_event())
	for spec: Array in [["gain", "Уровень записи, дБ", -70, 30, 0.1], ["weight", "Вес выбора", 0, 100, 0.1],
			["start", "Начало записи, с", 0, 3600, 0.01], ["end", "Конец записи, с (0 = вся запись)", 0, 3600, 0.01]]:
		_bank_number(_event_editor, spec, clip, "events", id, index)
	for field: Array in [["source", "Происхождение"], ["license", "Лицензия"]]:
		var key := str(field[0])
		_text(_event_editor, field[1], clip[key], func(value): bank.change("events", id, key, value, index))
	_number(_event_editor, ["", "Сила при прослушивании", 0, 1, 0.02], _strength, func(value): _strength = value)
	_number(_event_editor, ["", "Расстояние при прослушивании, м", 0, 100, 0.2], _distance, func(value): _distance = value)
	_toggle(_event_editor, "Прослушать с реверберацией", _wet, func(value): _wet = value)
	var wave := _make_wave(Bank.stream(clip.path))
	_event_editor.add_child(wave)


func _preview(index: int) -> void:
	if not runtime.audition(selected, index, _strength, _distance, _wet):
		_status.text = "Запись недоступна или событие пустое"


func _next_compare() -> void:
	var variants: Array = bank.event(selected).variants
	if variants.is_empty(): _compare.stop(); return
	_preview(posmod(_direction, variants.size()))
	_direction += 1


func _clips(id: String, index: int) -> void:
	var dialog := _dialog(FileDialog.FILE_MODE_OPEN_FILES if index < 0 else FileDialog.FILE_MODE_OPEN_FILE, [
		"*.wav ; Wave", "*.ogg ; Ogg Vorbis", "*.mp3 ; MP3"])
	if index < 0: dialog.files_selected.connect(func(paths): _receive_clips(id, index, paths))
	else: dialog.file_selected.connect(func(path): _receive_clips(id, index, PackedStringArray([path])))
	dialog.popup_centered_ratio(0.7)


func _receive_clips(id: String, index: int, paths: PackedStringArray) -> void:
	var pending: Array = bank.event(id).variants.duplicate(true)
	var count := 0
	for path: String in paths:
		var imported: Dictionary = bank.import_clip(path)
		if imported.is_empty(): continue
		count += 1
		if index < 0: pending.append(imported)
		elif index < pending.size():
			var previous: Dictionary = pending[index]
			previous.path = imported.path
			previous.source = imported.source
			previous.license = imported.license
	if count > 0: bank.change("events", id, "variants", pending)
	_status.text = "Принято файлов %d из %d · прослушай и сохрани" % [count, paths.size()]
	take = index if index >= 0 else maxi(0, pending.size() - count)
	_show_event()


func _archive(reading: bool) -> void:
	var dialog := _dialog(FileDialog.FILE_MODE_OPEN_FILE if reading else FileDialog.FILE_MODE_SAVE_FILE, ["*.zip ; Звуковой пресет Ember"])
	if not reading: dialog.current_file = "ember-audio.zip"
	dialog.file_selected.connect(func(path: String):
		var error: Error = bank.import_archive(path) if reading else bank.export_archive(path)
		if reading and error == OK: _refresh()
		_result("Пресет применён. Нажми «Сохранить»." if reading else "Пресет экспортирован", error))
	dialog.popup_centered_ratio(0.7)


func _dialog(mode: FileDialog.FileMode, filters: PackedStringArray) -> FileDialog:
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = mode
	dialog.filters = filters
	dialog.canceled.connect(dialog.queue_free)
	dialog.file_selected.connect(func(_path): dialog.queue_free())
	dialog.files_selected.connect(func(_paths): dialog.queue_free())
	add_child(dialog)
	return dialog


func _build_mix() -> void:
	_empty(_mix_editor)
	_meter_rows.clear()
	var listener: Dictionary = bank.payload.listener
	_group(_mix_editor, "Слушатель")
	_picker(_mix_editor, "Позиция", ["hero", "camera", "hybrid"], listener.get("mode", "hybrid"),
		func(value): bank.change("listener", "", "mode", value),
		{"hero": "Герой · поворот камеры", "camera": "Камера", "hybrid": "Гибрид"})
	_bank_number(_mix_editor, ["height", "Высота от ног, м", 0, 4, 0.02], listener, "listener", "")
	_bank_number(_mix_editor, ["offset", "Смещение гибрида к камере", 0, 1, 0.01], listener, "listener", "")
	_bank_number(_mix_editor, ["max_offset", "Предел смещения гибрида, м", 0, 15, 0.05], listener, "listener", "")
	_group(_mix_editor, "Уровни шин")
	for bus: String in Bank.BUSES:
		var i := AudioServer.get_bus_index(bus)
		if i < 0: continue
		var mix: Dictionary = runtime.mixer_values(bus)
		var bar := HFlowContainer.new()
		_mix_editor.add_child(bar)
		_label(bar, bus).custom_minimum_size.x = 105
		_number(bar, ["db", "дБ", -70, 12, 0.1], mix.db, func(value): bank.change("mix", bus, "db", value))
		_toggle(bar, "Solo", mix.solo, func(value): bank.change("mix", bus, "solo", value))
		_toggle(bar, "Mute", mix.mute, func(value): bank.change("mix", bus, "mute", value))
		_button(bar, "↶", func(): bank.replace("mix", bus, {}); _build_mix())
		var meter := ProgressBar.new()
		meter.min_value = -65
		meter.max_value = 0
		meter.show_percentage = false
		meter.custom_minimum_size = Vector2(94, 12)
		bar.add_child(meter)
		var peak := _label(bar, "")
		peak.custom_minimum_size.x = 140
		_meter_rows[i] = {"meter": meter, "text": peak, "peak": -80.0, "clip": false}
	_button(_mix_editor, "Сбросить показания пиков", func():
		for entry: Dictionary in _meter_rows.values(): entry.peak = -80.0; entry.clip = false)


func _build_map(parent: VBoxContainer) -> void:
	if world == null:
		_label(parent, "На этой карте нет подключённого звукового слоя.")
		return
	var toolbar := HFlowContainer.new()
	parent.add_child(toolbar)
	for kind: String in ["emitter", "ambience", "plant", "room"]:
		_button(toolbar, "+" + _kind(kind), func(): _add_placement(kind))
	_button(toolbar, "Сохранить в ресурс карты", func():
		_result("Сохранено в ресурс карты", world.save_scene_soundscape()))
	_toggle(parent, "Источники, радиусы и точки контакта на карте", world.show_audio_map, func(value): world.show_audio_map = value)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(split)
	_map_list = ItemList.new()
	_map_list.custom_minimum_size = Vector2(165, 260)
	split.add_child(_map_list)
	_map_list.item_selected.connect(func(index): map_index = index; _show_placement())
	_map_editor = _editor(split)
	_refresh_map()


func _kind(id: String) -> String:
	return {"emitter": "Источник", "ambience": "Фоновая зона", "plant": "Растение", "room": "Помещение"}.get(id, id)


func _rows() -> Array:
	return bank.payload.maps.get(runtime.map_id, [])


func _add_placement(kind: String) -> void:
	if _rows().size() >= 128: _status.text = "Достигнут предел 128 записей карты"; return
	var rows := _rows().duplicate(true)
	var row: Dictionary = Bank.PLACEMENT_DEFAULT.duplicate(true)
	row.kind = kind
	row.name = _kind(kind)
	row.event = selected if kind in ["emitter", "ambience"] else ""
	var point: Vector3 = runtime.actor.global_position if is_instance_valid(runtime.actor) else Vector3.ZERO
	row.position = [point.x, point.y + 0.6, point.z]
	rows.append(row)
	bank.replace("maps", runtime.map_id, rows)
	map_index = rows.size() - 1
	world.show_audio_map = true
	_refresh_map()


func _refresh_map() -> void:
	if _map_list == null: return
	_map_list.clear()
	var rows := _rows()
	for row: Dictionary in rows: _map_list.add_item("%s · %s" % [_kind(row.kind), row.name])
	map_index = clampi(map_index, 0, maxi(0, rows.size() - 1))
	if not rows.is_empty(): _map_list.select(map_index)
	_show_placement()


func _show_placement() -> void:
	_empty(_map_editor)
	if _rows().is_empty(): return
	var map: String = runtime.map_id
	var index := map_index
	var row: Dictionary = bank.placement(map, index)
	_text(_map_editor, "Название", row.name, func(value): bank.change("maps", map, "name", value, index))
	if row.kind != "room":
		_event_picker(_map_editor, "Событие", row.event, func(value): bank.change("maps", map, "event", value, index))
	var tools := HFlowContainer.new()
	_map_editor.add_child(tools)
	_button(tools, "Указать на карте", func():
		world.prepare_pick(index)
		var menu: Node = scene.get("_journey")
		if is_instance_valid(menu): menu.close())
	_button(tools, "Послушать здесь", func():
		var current: Dictionary = bank.placement(map, index)
		var p := Vector3(float(current.position[0]), float(current.position[1]), float(current.position[2]))
		var direction := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(float(current.yaw)))
		var ok: bool = runtime.emit_event(str(current.event), {"position": p, "direction": direction,
			"distance": float(current.radius), "gain": float(current.gain), "loop": false})
		_status.text = "Источник запущен" if ok else "Источник вне дальности или запись недоступна")
	_button(tools, "Удалить", func():
		var rows := _rows().duplicate(true)
		rows.remove_at(index)
		bank.replace("maps", map, rows)
		_refresh_map())
	for axis in 3:
		_number(_map_editor, ["position", ["X, м", "Y, м", "Z, м"][axis], -10000, 10000, 0.05],
			row.position[axis], func(value):
				var position: Array = bank.placement(map, index).position.duplicate()
				position[axis] = value
				bank.change("maps", map, "position", position, index))
	for spec: Array in [["radius", "Радиус, м", 0.2, 150, 0.1], ["gain", "Уровень, дБ", -70, 18, 0.1],
			["yaw", "Направление, °", -180, 180, 1], ["density", "Густота листвы ×", 0, 3, 0.05],
			["wet", "Доля реверберации", 0, 1, 0.02]]:
		_bank_number(_map_editor, spec, row, "maps", map, index)


func _show_profile() -> void:
	_empty(_profile_editor)
	var id := profile_id
	var profile: Dictionary = bank.profile(id)
	_group(_profile_editor, "Персонаж и обувь")
	_text(_profile_editor, "Тип обуви", profile.shoe, func(value): bank.change("profiles", id, "shoe", value))
	for spec: Array in [["gain", "Уровень, дБ", -24, 12, 0.1], ["pitch", "Высота ×", 0.5, 1.5, 0.01],
			["weight", "Вес ×", 0.1, 3, 0.01], ["companion_gain", "Уровень спутника, дБ", -36, 0, 0.1],
			["curve", "Кривая силы", 0.1, 5, 0.05]]:
		_bank_number(_profile_editor, spec, profile, "profiles", id)
	for key: String in ["cloth", "equipment"]:
		_event_picker(_profile_editor, "Одежда" if key == "cloth" else "Снаряжение", profile[key],
			func(value): bank.change("profiles", id, key, value))
	_group(_profile_editor, "Поверхности и игровые действия")
	for section: String in ["surfaces", "bindings"]:
		var keys: Array = bank.payload[section].keys()
		keys.sort()
		for key: String in keys:
			_event_picker(_profile_editor, key, bank.payload[section][key], func(value): bank.change(section, "", key, value))


func _build_diagnostics(parent: VBoxContainer) -> void:
	_button(parent, "Проверить библиотеку", func(): _monitor.text = _audit())
	_monitor = _label(parent, "")
	_monitor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_monitor.text = _audit()
	var log_view := _label(parent, "")
	log_view.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button(parent, "Последние события", func():
		var lines := PackedStringArray()
		for entry: Dictionary in runtime.trace.slice(maxi(0, runtime.trace.size() - 12)):
			lines.append("%s · %s · %s · %s · %s дБ" % [entry.get("event"), entry.get("actor", ""), entry.get("foot", ""), entry.get("position"), entry.get("gain")])
		log_view.text = "\n".join(lines))


func _audit() -> String:
	var used := {}
	for section: String in ["bindings", "surfaces"]:
		for value: String in bank.payload[section].values(): used[value] = true
	for who: Dictionary in bank.payload.profiles.values():
		for field: String in ["cloth", "equipment"]: used[str(who.get(field, ""))] = true
	for rows: Array in bank.payload.maps.values():
		for row: Dictionary in rows: used[str(row.get("event", ""))] = true
	var missing := PackedStringArray()
	var unattached := PackedStringArray()
	for id: String in bank.payload.events:
		var row: Dictionary = bank.event(id)
		if not str(row.fallback).is_empty(): used[row.fallback] = true
		for variant: Dictionary in row.variants:
			var path := str(variant.path)
			if not (ResourceLoader.exists(path) if path.begins_with("res://") else FileAccess.file_exists(path)): missing.append(id + " · " + path.get_file())
	for id: String in bank.payload.events:
		if not used.has(id) and id.begins_with("custom."): unattached.append(id)
	return "Отсутствующие файлы: %d\n%s\nНовые события без привязки: %d\n%s" % [
		missing.size(), "\n".join(missing), unattached.size(), "\n".join(unattached)]


func _process(delta: float) -> void:
	if _status == null or not is_visible_in_tree(): return
	_elapsed += delta
	if _elapsed < 0.12: return
	_elapsed = 0.0
	for i: int in _meter_rows:
		var row: Dictionary = _meter_rows[i]
		var current := maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0))
		row.peak = maxf(row.peak, current)
		row.clip = row.clip or current >= 0.0
		row.meter.value = current
		row.text.text = "пик %+.1f дБ%s" % [row.peak, " · клип" if row.clip else ""]


func _check_visibility() -> void:
	if not is_visible_in_tree() and _compare != null:
		_compare.stop()
		if is_instance_valid(runtime): runtime.stop_audition()


func _refresh() -> void:
	_filter()
	_build_mix()
	_show_profile()
	_refresh_map()


func _make_wave(stream: AudioStream) -> Control:
	var canvas := Control.new()
	canvas.custom_minimum_size = Vector2(180, 52)
	var peaks := PackedFloat32Array()
	if stream is AudioStreamWAV and stream.format in [AudioStreamWAV.FORMAT_8_BITS, AudioStreamWAV.FORMAT_16_BITS]:
		var bytes: PackedByteArray = stream.data
		var width := 2 if stream.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var samples := bytes.size() / float(width)
		peaks.resize(100)
		for i in peaks.size():
			var first := int(i * samples / peaks.size())
			var last := int((i + 1) * samples / peaks.size())
			for j in range(first, last, maxi(1, (last - first) >> 6)):
				var pcm := float(bytes.decode_s16(j * width)) / 32768.0 if width == 2 else (float(bytes[j]) - 128.0) / 128.0
				peaks[i] = maxf(peaks[i], absf(pcm))
	var title := _label(canvas, "Длина %.2f с%s" % [stream.get_length() if stream != null else 0.0,
		" · форма волны доступна для PCM WAV" if peaks.is_empty() else ""])
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(func():
		canvas.draw_rect(Rect2(Vector2(0, 23), Vector2(canvas.size.x, 28)), Color("#263e39"))
		for i in peaks.size():
			var x := canvas.size.x * float(i) / float(peaks.size())
			var spread := 1.0 + 13.0 * peaks[i]
			canvas.draw_line(Vector2(x, 37 - spread), Vector2(x, 37 + spread), Color("#e6bc7e"), 1.0))
	return canvas


func _event_picker(parent: Control, title: String, value: Variant, change: Callable) -> void:
	var options: Array = bank.payload.events.keys()
	options.sort()
	options.push_front("")
	_picker(parent, title, options, value, change, {"": "Нет"})


func _bank_number(parent: Control, spec: Array, row: Dictionary, section: String, id: String, index := -1) -> void:
	var key := str(spec[0])
	var field := _number(parent, spec, float(row.get(key, 0.0)), func(value): bank.change(section, id, key, value, index))
	_button(field.get_parent(), "↶", func():
		bank.clear_parameter(section, id, key, index)
		var current: Dictionary = row
		match section:
			"events": current = bank.event(id) if index < 0 else Bank.VARIANT_DEFAULT.merged(bank.event(id).variants[index], true)
			"profiles": current = bank.profile(id)
			"maps": current = bank.placement(id, index)
			_: current = bank.payload[section]
		field.set_value_no_signal(float(current.get(key, 0.0))))


func _bank_toggle(parent: Control, spec: Array, row: Dictionary, section: String, id: String) -> void:
	var key := str(spec[0])
	var bar := HBoxContainer.new()
	parent.add_child(bar)
	var field := _toggle(bar, spec[1], row[key], func(value): bank.change(section, id, key, value))
	_button(bar, "↶", func():
		bank.clear_parameter(section, id, key)
		field.set_pressed_no_signal(bank.event(id)[key]))


func _result(success: String, error: Error) -> void:
	_status.text = success if error == OK else "Ошибка: " + error_string(error)


func _number(parent: Control, spec: Array, value: float, change: Callable) -> SpinBox:
	var base := _row(parent, spec[1])
	var field := SpinBox.new()
	field.min_value = float(spec[2])
	field.max_value = float(spec[3])
	field.step = float(spec[4])
	field.value = value
	field.custom_minimum_size.x = 82
	base.add_child(field)
	field.value_changed.connect(change)
	return field


func _picker(parent: Control, title: String, options: Array, value: Variant, change: Callable, labels := {}) -> void:
	var base := _row(parent, title)
	var field := OptionButton.new()
	field.fit_to_longest_item = false
	field.custom_minimum_size.x = 129
	for index in options.size():
		field.add_item(str(labels.get(options[index], options[index])))
		if options[index] == value: field.select(index)
	base.add_child(field)
	field.item_selected.connect(func(index): change.call(options[index]))


func _text(parent: Control, title: String, value: Variant, change: Callable) -> void:
	var base := _row(parent, title)
	var field := LineEdit.new()
	field.text = str(value)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	base.add_child(field)
	field.text_submitted.connect(func(text): change.call(text))
	field.focus_exited.connect(func(): change.call(field.text))


func _toggle(parent: Node, title: String, value: bool, change: Callable) -> CheckButton:
	var field := CheckButton.new()
	field.text = title
	field.button_pressed = value
	parent.add_child(field)
	field.toggled.connect(change)
	return field


func _row(parent: Control, title: String) -> HBoxContainer:
	var bar := HBoxContainer.new()
	parent.add_child(bar)
	var label := _label(bar, title)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return bar


func _label(parent: Node, title: String) -> Label:
	var label := Label.new()
	label.text = title
	parent.add_child(label)
	return label


func _group(parent: Control, title: String) -> void:
	parent.add_child(HSeparator.new())
	_label(parent, title).add_theme_color_override("font_color", Art.JOURNEY_WARM)


func _button(parent: Node, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _column(parent: Node) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	parent.add_child(col)
	return col


func _editor(split: HSplitContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 2.4
	split.add_child(scroll)
	return _column(scroll)


func _empty(node: Control) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
