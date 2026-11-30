extends RefCounted
## Pure boolean topology. Scene components own sensing and physical effects.
const LABELS := {"plate": "Нажимная плита", "lever": "Рычаг", "all": "ВСЕ", "any": "ЛЮБОЙ", "not": "НЕ", "door": "Дверь", "lamp": "Лампа", "light_receiver": "Приёмник света", "elemental_tray": "Лоток для воды", "property_charger": "Зарядник", "property_socket": "Гнездо с условием", "quest_stage": "Активная цель квеста", "quest_goal": "Выполнить цель квеста", "hold": "Задержка выключения", "latch": "Фиксация сигнала", "shot_target": "Мишень", "socket": "Гнездо", "presence": "Датчик присутствия", "delay": "Задержка включения", "counter": "Счётчик срабатываний", "threshold": "Сколько активно", "sequence": "По порядку", "pulse": "Импульс", "impact": "Контакт тел", "drive": "Переместить объект", "stop": "Достигнут упор", "destroyed": "Разрушен", "release_rope": "Освободить верёвку", "attract": "Притянуть объект", "camera": "Включить камеру"}
const Catalog := preload("res://scripts/ember_mechanism_catalog.gd")
const SOURCE_KINDS := Catalog.SOURCE_KINDS
const ACTION_KINDS := Catalog.ACTIONS
const OUTPUT_LABELS := Catalog.EVENTS
const LOGIC_KINDS := ["all", "any", "not", "threshold", "delay", "hold", "pulse", "latch", "counter", "sequence"]
const VARIABLE_INPUT_KINDS := ["threshold", "sequence"]
const EXPLANATIONS := {
	"all": "Например, дверь ждёт обе плиты.",
	"any": "Например, любой из двух рычагов открывает дверь.",
	"not": "Например, проход доступен, пока запретная плита свободна.",
	"threshold": "Например, нажаты любые две плиты из трёх.",
	"delay": "Сигнал появится, если вход удерживается всё заданное время.",
	"hold": "Сигнал ещё действует после выключения входа.",
	"pulse": "Короткое включение один раз при каждом новом срабатывании входа.",
	"latch": "Запоминает включение до отдельного сигнала сброса.",
	"counter": "Считает отдельные срабатывания одного входа.",
	"sequence": "Ждёт отдельные срабатывания входов от первого до последнего.",
	"light_receiver": "Дай команду включения и подключи выход лампы с SpotLight3D.",
	"elemental_tray": "Подай воду и охлади лоток. Выход включается, когда образуется лёд.",
}
static func needs_object(kind: String) -> bool:
	return kind not in Catalog.QUEST_KINDS and (kind in SOURCE_KINDS or kind in ACTION_KINDS)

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

static func inputs(kind: String, row: Dictionary = {}) -> int:
	if kind in VARIABLE_INPUT_KINDS:
		var count: Variant = row.get("input_count", 3)
		return (int(count) if _whole_number(count, 2, 8) else 3) + int(kind == "sequence")
	if kind in ACTION_KINDS: return Catalog.actions(kind).size()
	if kind in ["all", "any", "latch", "counter"]: return 2
	return 1 if kind in ["not", "hold", "delay", "pulse"] else 0
static func output(kind: String) -> bool:
	return kind in LOGIC_KINDS or OUTPUT_LABELS.has(kind)
static func output_label(kind: String) -> String:
	return str(OUTPUT_LABELS.get(kind, "Выход"))
static func has_command(kind: String) -> bool:
	return kind in ["drive", "door", "light_receiver"]
static func input_label(kind: String, port: int) -> String:
	var actions := Catalog.actions(kind)
	if port >= 0 and port < actions.size(): return str(actions[port])
	if kind == "sequence": return "Сброс" if port == 0 else "Шаг %d" % port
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
		if kind in Catalog.PROPERTY_KINDS and not Catalog.PARAMETERS.rule_is_valid(node.get("property_rule", {})):
			result.append("Настрой параметр предмета и его значение.")
		if kind in Catalog.QUEST_KINDS and not node.get("quest_binding", {}) is Dictionary:
			result.append("Настрой привязку к цели квеста.")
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
		if kind in ["hold", "delay", "pulse"]:
			var duration := seconds(node)
			if not is_finite(duration) or duration < 0.05 or duration > 120.0: result.append("Время задержки должно быть от 0,05 до 120 секунд.")
		if kind in VARIABLE_INPUT_KINDS and not _whole_number(node.get("input_count", 3), 2, 8):
			result.append("Число входов должно быть целым от 2 до 8.")
		if kind == "threshold" and not _whole_number(node.get("active_required", 2), 1, maxi(1, inputs(kind, node))):
			result.append("Нужное число активных сигналов должно помещаться в число входов.")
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
		if not output(str(by_id[source].kind)) or port < 0 or port >= inputs(str(by_id[target].kind), by_id[target]):
			result.append("Этот выход нельзя подключить к выбранному входу.")
		var error := Catalog.input_error(by_id[source].kind, by_id[target].kind, port)
		if not error.is_empty(): result.append(error)
		var key := "%s:%d" % [target, port]
		if occupied.has(key): result.append("У входа уже есть провод. Сначала отключи его.")
		occupied[key] = true
	if result.is_empty() and order(document).size() != nodes.size():
		result.append("Получился замкнутый круг сигналов. В первой версии такие связи запрещены.")
	return result

static func seconds(row: Dictionary) -> float:
	return float(row.get("hold_seconds", 0.2 if row.kind == "pulse" else 3.0))

static func _whole_number(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floorf(value) \
		and value >= minimum and value <= maximum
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

static func plate_weight_met(has_body: bool, weight: float, required: float) -> bool:
	return has_body and weight + 0.0001 >= required


static func advance(document: Dictionary, sources: Dictionary, previous_timers: Dictionary, delta: float,
		previous_latches: Dictionary = {}, previous_counters: Dictionary = {}, prime_edges := false) -> Dictionary:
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
			"plate", "lever", "shot_target", "socket", "presence", "impact", "stop", "destroyed", "property_socket", "quest_stage": values[id] = bool(sources.get(id, false))
			"door":
				commands[id] = a
				values[id] = a and bool(sources.get(id, false))
			"drive":
				commands[id] = a
				values[id] = bool(sources.get(id, false)) and (a or not bool(nodes[id].get("return_on_off", true)))
			"light_receiver":
				commands[id] = a
				values[id] = a and b and bool(sources.get(id, false))
			"elemental_tray":
				commands[id] = [a, b]
				values[id] = bool(sources.get(id, false))
			"all": values[id] = a and b
			"any": values[id] = a or b
			"not": values[id] = incoming.has(key) and not a
			"threshold":
				var active := 0
				for port in inputs(kind, nodes[id]):
					if bool(values.get(str(incoming.get("%s:%d" % [id, port], "")), false)): active += 1
				values[id] = active >= int(nodes[id].get("active_required", 2))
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
			"pulse":
				var previous: Vector2i = previous_counters.get(id, Vector2i.ZERO)
				var rising := a and previous.y == 0 and not prime_edges
				var left := seconds(nodes[id]) if rising else maxf(0.0, float(previous_timers.get(id, 0.0)) - delta)
				timers[id] = left if incoming.has(key) else 0.0
				counters[id] = Vector2i(0, int(a))
				values[id] = timers[id] > 0.000001
			"counter":
				var previous: Vector2i = previous_counters.get(id, Vector2i.ZERO)
				var limit := int(nodes[id].get("pulse_count", 3))
				var count := 0 if b else mini(limit, previous.x + int(a and previous.y == 0))
				counters[id] = Vector2i(count, int(a))
				values[id] = count >= limit
			"sequence":
				var row: Dictionary = nodes[id]
				var steps := inputs(kind, row) - 1
				var mask := 0
				for port in steps:
					if bool(values.get(str(incoming.get("%s:%d" % [id, port + 1], "")), false)): mask |= 1 << port
				var previous: Vector2i = previous_counters.get(id, Vector2i.ZERO)
				var progress := clampi(previous.x, 0, steps)
				var edges := 0 if prime_edges else mask & ~previous.y
				if a:
					progress = 0
				elif edges != 0 and progress < steps:
					var expected := str(incoming.get("%s:%d" % [id, progress + 1], ""))
					var expected_edges := 0
					for port in steps:
						if str(incoming.get("%s:%d" % [id, port + 1], "")) == expected:
							expected_edges |= 1 << port
					if not expected.is_empty() and edges == expected_edges: progress += 1
					elif bool(row.get("reset_on_wrong", true)): progress = 0
				counters[id] = Vector2i(progress, mask)
				values[id] = progress == steps
			"latch":
				values[id] = false if b else a or bool(previous_latches.get(id, false))
				latches[id] = values[id]
			_: values[id] = a
	return {"values": values, "timers": timers, "latches": latches, "counters": counters, "commands": commands}
