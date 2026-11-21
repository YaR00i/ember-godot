@tool
extends VBoxContainer

var mode := OptionButton.new()
var quest := OptionButton.new()
var stage := OptionButton.new()
var event_flag := LineEdit.new()
var event_value := OptionButton.new()
var known_events := OptionButton.new()
var _quest_fields := VBoxContainer.new()
var _event_fields := VBoxContainer.new()


func _ready() -> void:
	mode.add_item("Без условия")
	mode.add_item("Этап задания")
	mode.add_item("Флаг события")
	add_child(mode)
	add_child(_quest_fields)
	_quest_fields.add_child(quest)
	_quest_fields.add_child(stage)
	add_child(_event_fields)
	event_flag.placeholder_text = "ID флага события"
	_event_fields.add_child(known_events)
	_event_fields.add_child(event_flag)
	event_value.add_item("После установки флага")
	event_value.add_item("После явного сброса флага")
	_event_fields.add_child(event_value)
	for picker in [mode, quest, stage, known_events]:
		picker.fit_to_longest_item = false
		picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for picker in [quest, stage, known_events]:
		picker.get_popup().max_size = Vector2i(710, 350)
	mode.item_selected.connect(func(_index: int) -> void: _sync_mode())
	quest.item_selected.connect(func(_index: int) -> void: _fill_stages({}))
	known_events.item_selected.connect(func(index: int) -> void:
		if index > 0:
			event_flag.text = str(known_events.get_item_metadata(index))
	)


func load_rule(rule: Dictionary) -> void:
	mode.select({"quest": 1, "event": 2}.get(rule.get("mode", ""), 0))
	quest.clear()
	_add_option(quest, "Выбрать задание…", "")
	var selected := str(rule.get("quest", ""))
	for id in EmberQuestCatalog.ids():
		var definition := EmberQuestCatalog.definition(id)
		_add_option(quest, str(definition.get("titleRu", id)), id)
	_select_metadata(quest, selected, "Задание отсутствует · " + selected)
	_fill_stages(rule)
	event_flag.text = str(rule.get("flag", ""))
	event_value.select(0 if bool(rule.get("value", true)) else 1)
	known_events.clear()
	_add_option(known_events, "Выбрать флаг из проекта…", "")
	known_events.select(0)
	_sync_mode()


func _fill_events() -> void:
	if known_events.item_count > 1:
		return
	var sources := {}
	for id in EmberActionCatalog.ids():
		_collect_flags(EmberActionCatalog.document(id), sources)
	for id in EmberDialogueCatalog.ids():
		_collect_flags(EmberDialogueCatalog.document(id), sources)
	var keys := sources.keys()
	keys.sort()
	for key in keys:
		if not str(key).is_empty():
			_add_option(known_events, "%s · %s" % [key, sources[key]], key)


func _collect_flags(document: Dictionary, sources: Dictionary) -> void:
	for step in document.get("steps", []):
		if step is Dictionary and step.get("type", "") == "set_flag" and step.get("value", true) is bool:
			var key := str(step.get("flag", ""))
			if not sources.has(key):
				sources[key] = str(document.get("nameRu", document.get("id", "")))


func _fill_stages(rule: Dictionary) -> void:
	stage.clear()
	_add_option(stage, "После начала задания", "started")
	_add_option(stage, "После завершения задания", "completed")
	var id := str(quest.get_selected_metadata())
	for objective: Dictionary in EmberQuestCatalog.definition(id).get("objectives", []):
		_add_option(stage, "После цели · " + str(objective.get("textRu", objective.id)), "objective:" + str(objective.id))
	var wanted := str(rule.get("stage", "started"))
	if wanted == "objective":
		wanted += ":" + str(rule.get("objective", ""))
	_select_metadata(stage, wanted, "Цель отсутствует · " + wanted.trim_prefix("objective:"))


func _sync_mode() -> void:
	_quest_fields.visible = mode.selected == 1
	_event_fields.visible = mode.selected == 2
	if mode.selected == 2:
		_fill_events()


func read_rule() -> Dictionary:
	match mode.selected:
		0:
			return {"ok": true, "rule": {}}
		1:
			var id := str(quest.get_selected_metadata())
			var definition := EmberQuestCatalog.definition(id)
			if definition.is_empty():
				return {"error": "Выберите существующее задание."}
			var selection := str(stage.get_selected_metadata())
			if selection.begins_with("objective:"):
				var objective := selection.trim_prefix("objective:")
				for candidate: Dictionary in definition.get("objectives", []):
					if candidate.id == objective:
						return {"ok": true, "rule": {"mode": "quest", "quest": id, "stage": "objective", "objective": objective}}
				return {"error": "Выберите существующую цель задания."}
			return {"ok": true, "rule": {"mode": "quest", "quest": id, "stage": selection}}
		_:
			var flag := event_flag.text.strip_edges()
			if flag.is_empty():
				return {"error": "Укажите флаг, который выставляет событие."}
			return {"ok": true, "rule": {"mode": "event", "flag": flag, "value": event_value.selected == 0}}


func _add_option(picker: OptionButton, title: String, data: String) -> void:
	picker.add_item(title)
	var index := picker.item_count - 1
	picker.set_item_metadata(index, data)
	picker.set_item_tooltip(index, title)


func _select_metadata(picker: OptionButton, value: String, missing: String) -> void:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == value:
			picker.select(index)
			return
	_add_option(picker, missing, value)
	picker.select(picker.item_count - 1)
