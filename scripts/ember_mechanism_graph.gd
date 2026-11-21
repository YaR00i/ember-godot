extends RefCounted
## Pure boolean topology. Scene components own sensing and physical effects.
const LABELS := {"plate": "Нажимная плита", "lever": "Рычаг", "all": "ВСЕ", "any": "ЛЮБОЙ", "not": "НЕ", "door": "Дверь", "lamp": "Лампа", "hold": "Задержка выключения", "latch": "Фиксация сигнала", "shot_target": "Мишень", "socket": "Гнездо", "presence": "Датчик присутствия", "delay": "Задержка включения", "counter": "Счётчик импульсов", "impact": "Контакт тел", "drive": "Переместить объект", "stop": "Достигнут упор", "destroyed": "Разрушен", "release_rope": "Освободить верёвку", "attract": "Притянуть объект", "camera": "Включить камеру"}
const SOURCE_KINDS := ["lever", "plate", "presence", "shot_target", "socket", "impact", "stop", "destroyed"]
const ACTION_KINDS := ["door", "lamp", "drive", "release_rope", "attract", "camera"]
const LOGIC_KINDS := ["all", "any", "not", "hold", "latch", "delay", "counter"]
static func needs_object(kind: String) -> bool:
	return kind in SOURCE_KINDS or kind in ACTION_KINDS

static func without_pending_bindings(document: Dictionary) -> Dictionary:
	var nodes := []
	var pending := {}
	for row in document.get("nodes", []):
		if row.get("pending_binding", false):
			pending[str(row.id)] = true
		else:
			nodes.append(row)
	var links := []
	for link in document.get("links", []):
		if not pending.has(str(link.from)) and not pending.has(str(link.to)):
			links.append(link)
	return {"nodes": nodes, "links": links}

static func inputs(kind: String) -> int:
	return 2 if kind in ["all", "any", "latch", "counter"] else 1 if kind in ["not", "door", "lamp", "hold", "delay", "drive", "release_rope", "attract", "camera"] else 0
static func output(kind: String) -> bool:
	return kind in LOGIC_KINDS or kind in SOURCE_KINDS or kind in ["drive", "door"]
static func input_label(kind: String, port: int) -> String:
	if kind in ["drive", "attract"]: return "Запустить"
	if kind == "counter": return "Импульс" if port == 0 else "Сброс"
	return ("Включить" if port == 0 else "Сброс") if kind == "latch" else "Вход %d" % [port + 1]
static func errors(document: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var nodes: Array = document.get("nodes", [])
	if nodes.size() > 128: result.append("В первой версии допускается до128 компонентов в схеме.")
	var by_id := {}
	for node in nodes:
		var id := str(node.get("id", ""))
		if not id.is_valid_identifier() or by_id.has(id): result.append("У компонентов должны быть разные устойчивые имена.")
		by_id[id] = node
		if not LABELS.has(str(node.get("kind", ""))): result.append("Неизвестный тип компонента.")
		if str(node.get("label", "")).strip_edges().is_empty(): result.append("Дай компоненту понятное название.")
		for field in ["required_weight", "character_weight"]:
			var weight := float(node.get(field, 0.0 if field == "required_weight" else 1.0))
			if not is_finite(weight) or weight < 0.0 or weight > 1000.0: result.append("Вес плиты: число от0 до1000.")
		var kind := str(node.get("kind", ""))
		if node.get("pending_binding", false) and (not needs_object(kind) or not str(node.get("target", "")).is_empty()):
			result.append("Карточка с ожидающей привязкой должна быть ролью без объекта.")
		if kind == "drive":
			var points: Variant = node.get("waypoints", PackedStringArray())
			if not (points is PackedStringArray or points is Array) or points.size() > 16:
				result.append("В перемещении допускается до 16 промежуточных точек.")
		if kind == "attract":
			var acceleration := float(node.get("pull_acceleration", 12.0))
			if not is_finite(acceleration) or acceleration < 1.0 or acceleration > 80.0:
				result.append("Ускорение притяжения должно быть от 1 до 80 м/с².")
		if kind in ["hold", "delay"]:
			var duration := float(node.get("hold_seconds", 3.0))
			if not is_finite(duration) or duration < 0.05 or duration > 120.0: result.append("Время задержки должно быть от 0,05 до 120 секунд.")
		if kind == "counter":
			var limit := float(node.get("pulse_count", 3))
			if not is_finite(limit) or limit < 1.0 or limit > 999.0 or limit != floorf(limit):
				result.append("Задай целое число импульсов от 1 до 999.")
		if kind == "presence" and str(node.get("presence_tag", "")).strip_edges().length() > 64:
			result.append("Метка датчика должна содержать до 64 символов.")
		var at: Vector2 = node.get("position", Vector2.ZERO)
		if not at.is_finite(): result.append("Некорректное положение карточки.")
		if node.has("world_position"):
			var world: Variant = node.world_position
			if not world is Vector3 or not world.is_finite(): result.append("Некорректное положение блока в3D.")
		var offset: Vector3 = node.get("offset", Vector3(0, 40, 0))
		if not offset.is_finite() or not is_finite(float(node.get("seconds", 0.6))) or float(node.get("seconds", 0.6)) < 0.1 or not is_finite(float(node.get("settle", 0.35))) or float(node.get("settle", 0.35)) < 0.0:
			result.append("Проверь время движения, покой и смещение двери.")
	var occupied := {}
	for link in document.get("links", []):
		var source := str(link.get("from", ""))
		var target := str(link.get("to", ""))
		if not by_id.has(source) or not by_id.has(target):
			result.append("У провода отсутствует один из компонентов.")
			continue
		var port := int(link.get("port", -1))
		if not output(str(by_id[source].kind)) or port < 0 or port >= inputs(str(by_id[target].kind)):
			result.append("Этот выход нельзя подключить к выбранному входу.")
		var key := "%s:%d" % [target, port]
		if occupied.has(key): result.append("У входа уже есть провод. Сначала отключи его.")
		occupied[key] = true
	if result.is_empty() and order(document).size() != nodes.size():
		result.append("Получился замкнутый круг сигналов. В первой версии такие связи запрещены.")
	return result
static func order(document: Dictionary) -> Array[String]:
	var pending := {}
	var outgoing := {}
	for node in document.get("nodes", []): pending[str(node.id)] = 0
	for link in document.get("links", []):
		var a := str(link.get("from", "")); var b := str(link.get("to", ""))
		if not pending.has(a) or not pending.has(b): continue
		pending[b] += 1
		if not outgoing.has(a): outgoing[a] = []
		outgoing[a].append(b)
	var queue: Array[String] = []
	for id in pending:
		if pending[id] == 0: queue.append(str(id))
	var result: Array[String] = []
	while not queue.is_empty():
		var id := queue.pop_front() as String
		result.append(id)
		for child in outgoing.get(id, []):
			pending[child] -= 1
			if pending[child] == 0: queue.append(str(child))
	return result
static func evaluate(document: Dictionary, sources: Dictionary) -> Dictionary:
	return advance(document, sources, {}, 0.0).values

static func advance(document: Dictionary, sources: Dictionary, previous_timers: Dictionary, delta: float, previous_latches: Dictionary = {}, previous_counters: Dictionary = {}) -> Dictionary:
	var values := {}
	var timers := {}
	var latches := {}
	var counters := {}
	var commands := {}
	if not errors(document).is_empty() or not is_finite(delta) or delta < 0:
		return {"values": values, "timers": timers, "latches": latches, "counters": counters, "commands": commands}
	var nodes := {}; var incoming := {}
	for node in document.get("nodes", []): nodes[str(node.id)] = node
	for link in document.get("links", []): incoming["%s:%d" % [link.to, int(link.port)]] = str(link.from)
	for id in order(document):
		var kind := str(nodes[id].kind)
		var key := "%s:0" % id
		var a := bool(values.get(str(incoming.get(key, "")), false))
		var b := bool(values.get(str(incoming.get("%s:1" % id, "")), false))
		match kind:
			"plate", "lever", "shot_target", "socket", "presence", "impact", "stop", "destroyed": values[id] = bool(sources.get(id, false))
			"door":
				commands[id] = a
				values[id] = a and bool(sources.get(id, false))
			"drive":
				commands[id] = a
				values[id] = bool(sources.get(id, false)) and (a or not bool(nodes[id].get("return_on_off", true)))
			"all": values[id] = a and b
			"any": values[id] = a or b
			"not": values[id] = incoming.has(key) and not a
			"hold":
				var left := float(nodes[id].get("hold_seconds", 3.0)) if a else maxf(0.0, float(previous_timers.get(id, 0.0)) - delta)
				if not incoming.has(key) or left < 0.000001: left = 0.0
				timers[id] = left
				values[id] = a or left > 0.0
			"delay":
				var duration := float(nodes[id].get("hold_seconds", 3.0))
				var elapsed := minf(duration, float(previous_timers.get(id, 0.0)) + delta) if a else 0.0
				timers[id] = elapsed
				values[id] = a and elapsed >= duration - 0.000001
			"counter":
				var previous: Vector2i = previous_counters.get(id, Vector2i.ZERO)
				var limit := int(nodes[id].get("pulse_count", 3))
				var count := 0 if b else mini(limit, previous.x + int(a and previous.y == 0))
				counters[id] = Vector2i(count, int(a))
				values[id] = count >= limit
			"latch":
				values[id] = false if b else a or bool(previous_latches.get(id, false))
				latches[id] = values[id]
			_: values[id] = a
	return {"values": values, "timers": timers, "latches": latches, "counters": counters, "commands": commands}
