extends RefCounted
## The editor drives the ordinary circuit model with temporary inputs.
const Model := preload("res://scripts/ember_mechanism_graph.gd")

var document: Dictionary
var frame: Dictionary
var signals := {}
var _incoming := {}
var _rows := {}
var _motion := {}
var _motion_started := {}


func reset(value: Dictionary) -> void:
	document = value
	frame = {}
	signals.clear()
	_incoming.clear()
	_rows.clear()
	_motion.clear()
	_motion_started.clear()
	for row in document.get("nodes", []):
		_rows[row.id] = row
	for link in document.get("links", []):
		_incoming[_key(link.to, link.port)] = link.from
	step(0.0)


func step(delta: float) -> void:
	var inputs := signals.duplicate()
	var commands: Dictionary = frame.get("commands", {})
	for row in _rows.values():
		var id: String = row.id
		if row.kind == "light_receiver":
			inputs[id] = signals.get(id, true)
		if row.kind == "elemental_tray":
			var tray_inputs: Array = commands.get(id, [false, false])
			var degree := Model.Catalog.TRAY.advance_degree(float(_motion.get(id, 0.0)), tray_inputs[0], tray_inputs[1], delta)
			_motion[id] = degree
			inputs[id] = is_equal_approx(degree, 1.0)
		if row.kind not in ["drive", "door"]: continue
		var running := bool(commands.get(id, false))
		if row.kind == "drive" and not row.get("return_on_off", true):
			running = running or bool(_motion_started.get(id, false))
			_motion_started[id] = running
		var duration := float(row.get("seconds", 0.6))
		var initial := duration if row.kind == "door" and not row.get("start_closed", false) else 0.0
		var elapsed := move_toward(float(_motion.get(id, initial)), duration if running else 0.0, delta)
		_motion[id] = elapsed
		inputs[id] = is_equal_approx(elapsed, duration)
	frame = Model.advance(document, inputs, frame.get("timers", {}), delta,
		frame.get("latches", {}), frame.get("counters", {}))


func active(row: Dictionary) -> bool:
	var command: bool = row.kind in ["drive", "door"]
	return bool(frame.get("commands" if command else "values", {}).get(row.id, false))


func reason(row: Dictionary, depth := 4) -> String:
	var id: String = row.id
	var kind: String = row.kind
	var on := active(row)
	var time := float(frame.get("timers", {}).get(id, 0.0))
	var progress: Vector2i = frame.get("counters", {}).get(id, Vector2i.ZERO)
	match kind:
		"threshold":
			var count := Model.inputs(kind, row)
			var enabled := 0
			for port in count:
				if _input(id, port): enabled += 1
			return "Активно %d из %d · нужно %d" % [enabled, count, int(row.get("active_required", 2))]
		"sequence":
			var count := Model.inputs(kind, row) - 1
			return "Порядок выполнен" if on else "Пройдено %d из %d · ждёт %s" % [progress.x, count, _input_name(id, progress.x + 1)]
		"counter":
			return "Срабатываний %d из %d" % [progress.x, int(row.get("pulse_count", 3))]
		"delay":
			return "Подождал %.1f из %.1f с" % [time, Model.seconds(row)] if _input(id, 0) else "Ждёт: " + _input_name(id, 0)
		"hold":
			if _input(id, 0): return "Вход активен"
			if on: return "Держит ещё %.1f с" % time
		"pulse":
			if on: return "Импульс · ещё %.1f с" % time
			if _input(id, 0): return "Ждёт нового включения"
		"all", "any":
			if on: return "Условие выполнено"
			var missing := PackedStringArray()
			for port in Model.inputs(kind):
				if not _input(id, port): missing.append(_missing(id, port, depth))
			return "Ждёт: " + ", ".join(missing)
		"not":
			if _input(id, 0):
				var source: Dictionary = _rows.get(_incoming.get(_key(id, 0), ""), {})
				var verb := "освободить" if source.get("kind") == "plate" else "выключить"
				return "Ждёт: %s «%s»" % [verb, _input_name(id, 0)]
		"latch":
			if on: return "Зафиксировано"
		"door", "drive":
			if bool(frame.get("values", {}).get(id, false)): return Model.output_label(kind)
			if on: return "Движется"
		"light_receiver":
			if on: return "Принял свет"
			if not _input(id, 0): return "Выключен · ждёт: " + _missing(id, 0, depth)
			if not _input(id, 1): return "Включён · ждёт свет от «%s»" % _input_name(id, 1)
			return "Включён · луч перекрыт"
		"elemental_tray":
			if on: return "Замёрз"
			if not _input(id, 0): return "Пуст · ждёт воду"
			return "Замерзает" if _input(id, 1) else "Наполнен · ждёт холод"
	if kind in Model.SOURCE_KINDS:
		if kind == "plate": return "Нажата" if on else "Свободна"
		return "Активен" if on else "Выключен"
	return "Команда получена" if on and kind in Model.ACTION_KINDS else (
		"Сигнал идёт" if on else "Ждёт: " + _missing(id, 0, depth))


func _input(id: String, port: int) -> bool:
	return bool(frame.get("values", {}).get(_incoming.get(_key(id, port), ""), false))


func _input_name(id: String, port: int) -> String:
	var upstream: Dictionary = _rows.get(_incoming.get(_key(id, port), ""), {})
	return str(upstream.get("label", "вход %d" % [port + 1]))


func _missing(id: String, port: int, depth: int) -> String:
	var upstream: Dictionary = _rows.get(_incoming.get(_key(id, port), ""), {})
	if depth > 0 and upstream.get("kind") in Model.LOGIC_KINDS:
		return reason(upstream, depth - 1).trim_prefix("Ждёт: ")
	match upstream.get("kind"):
		"drive": return "пока «%s» доедет" % upstream.label
		"door": return "пока откроется «%s»" % upstream.label
		"light_receiver": return "сигнал «Принял свет» от «%s»" % upstream.label
	return _input_name(id, port)


func _key(id: String, port: int) -> String:
	return "%s:%d" % [id, port]
