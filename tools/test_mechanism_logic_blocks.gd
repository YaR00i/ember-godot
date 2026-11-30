extends SceneTree

const Model := preload("res://scripts/ember_mechanism_graph.gd")
const Circuit := preload("res://scripts/ember_mechanism_circuit.gd")
const Template := preload("res://addons/ember_import/ember_mechanism_template.gd")
var _errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_threshold()
	_sequence()
	_pulse()
	_roundtrip()
	for error in _errors: printerr("MECHANISM_LOGIC FAIL: ", error)
	if _errors.is_empty(): print("MECHANISM_LOGIC PASS: threshold, sequence, pulse, validation and template roundtrip")
	quit(0 if _errors.is_empty() else 1)


func _threshold() -> void:
	var doc := _document({"kind": "threshold", "input_count": 3, "active_required": 2}, [0, 1, 2])
	for mask in 8:
		var flags := {"a": bool(mask & 1), "b": bool(mask & 2), "c": bool(mask & 4)}
		var expected := int(flags.a) + int(flags.b) + int(flags.c) >= 2
		_check(Model.evaluate(doc, flags).lamp == expected, "threshold mask %d" % mask)
	var edited := doc.duplicate(true)
	edited.nodes[4].input_count = 2
	_check(not Model.errors(edited).is_empty(), "shrinking accepted a connected third port")
	edited.nodes[4].input_count = 3
	edited.nodes[4].active_required = 4
	_check(not Model.errors(edited).is_empty(), "accepted threshold above available inputs")


func _sequence() -> void:
	var doc := _document({"kind": "sequence", "input_count": 3}, [1, 2, 3, 0])
	var restored := Model.advance(doc, {"a": true}, {}, 0.0, {}, {}, true)
	_check(restored.counters.logic.x == 0, "already active step counted on restore")
	var state := _step(doc, {"a": true})
	_check(state.counters.logic.x == 1 and not state.values.lamp, "first sequence step")
	state = _step(doc, {"a": true, "c": true}, state)
	_check(state.counters.logic.x == 0, "wrong step did not reset")
	state = _step(doc, {}, state)
	state = _step(doc, {"a": true, "b": true}, state)
	_check(state.counters.logic.x == 0, "simultaneous steps were accepted as an order")
	state = _step(doc, {}, state)
	for signal_id in ["a", "b", "c"]:
		state = _step(doc, {signal_id: true}, state)
		state = _step(doc, {signal_id: true}, state)
	_check(state.values.lamp and state.counters.logic.x == 3, "sequence did not complete exactly once")
	state = _step(doc, {"d": true}, state)
	_check(not state.values.lamp and state.counters.logic.x == 0, "reset port did not clear completion")
	doc.nodes[4].reset_on_wrong = false
	state = _step(doc, {"a": true})
	state = _step(doc, {"c": true}, state)
	_check(state.counters.logic.x == 1, "optional reset was ignored")
	doc.links[1].from = "a"
	state = _step(doc, {"a": true})
	_check(state.counters.logic.x == 1, "a repeated source counted as simultaneous distinct steps")
	state = _step(doc, {}, state)
	state = _step(doc, {"a": true}, state)
	_check(state.counters.logic.x == 2, "the same source could not be pressed for the next step")


func _pulse() -> void:
	var doc := _document({"kind": "pulse", "hold_seconds": 0.2}, [0])
	var restored := Model.advance(doc, {"a": true}, {}, 0.0, {}, {}, true)
	_check(not restored.values.lamp, "already active input pulsed on restore")
	var state := _step(doc, {"a": true})
	_check(state.values.lamp, "rising edge missed")
	state = _step(doc, {"a": false}, state, 0.1)
	_check(state.values.lamp, "release truncated pulse")
	state = _step(doc, {"a": false}, state, 0.1)
	_check(not state.values.lamp, "pulse did not expire")
	state = _step(doc, {"a": true}, state)
	_check(state.values.lamp, "pulse did not rearm")
	state = _step(doc, {"a": true}, state, 0.5)
	_check(not state.values.lamp, "holding input retriggered pulse")


func _roundtrip() -> void:
	var circuit := Circuit.new()
	circuit.name = "Logic"
	var doc := _document({"kind": "sequence", "input_count": 4, "reset_on_wrong": false}, [1, 2, 3, 4])
	for row in doc.nodes: circuit.add_child(Circuit.make_component(row))
	circuit.links.assign(doc.links)
	var template := Template.new()
	template.capture(circuit)
	circuit.free()
	var reopened := template.instantiate_document()
	_check(not reopened.is_empty(), "template lost the fourth sequence step")
	if not reopened.is_empty():
		_check(reopened.nodes[4].input_count == 4 and not reopened.nodes[4].reset_on_wrong, "sequence settings lost in template")


func _document(logic: Dictionary, ports: Array[int]) -> Dictionary:
	var rows: Array[Dictionary] = []
	var links: Array[Dictionary] = []
	for id in ["a", "b", "c", "d"]: rows.append({"id": id, "label": id, "kind": "lever"})
	logic.merge({"id": "logic", "label": "Logic"})
	rows.append(logic)
	rows.append({"id": "lamp", "label": "Lamp", "kind": "lamp"})
	for index in ports.size():
		links.append({"from": rows[index].id, "to": "logic", "port": ports[index]})
	links.append({"from": "logic", "to": "lamp", "port": 0})
	return {"nodes": rows, "links": links}


func _step(doc: Dictionary, flags: Dictionary, previous: Dictionary = {}, delta := 0.0) -> Dictionary:
	return Model.advance(doc, flags, previous.get("timers", {}), delta,
		previous.get("latches", {}), previous.get("counters", {}))


func _check(ok: bool, error: String) -> void:
	if not ok: _errors.append(error)
