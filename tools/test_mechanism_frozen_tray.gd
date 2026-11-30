extends SceneTree

const Example := preload("res://content/editor/mechanism_templates/example_frozen_tray.tres")
const TrayScene := preload("res://prefabs/items/elemental_tray.tscn")
const Circuit := preload("res://scripts/ember_mechanism_circuit.gd")
const Model := preload("res://scripts/ember_mechanism_graph.gd")
var _errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	current_scene = stage
	var progress := EmberExploreState.new()
	progress.persistence_enabled = false
	progress.restore_enabled = false
	stage.add_child(progress)
	var tray := _add(stage, TrayScene.instantiate(), "Tray")
	var water := _add(stage, Node3D.new(), "WaterLever")
	var cold := _add(stage, Node3D.new(), "ColdLever")
	var bridge := _add(stage, AnimatableBody3D.new(), "Bridge") as AnimatableBody3D
	bridge.sync_to_physics = false
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	bridge.add_child(shape)
	shape.owner = stage
	var end := _add(stage, Marker3D.new(), "BridgeEnd")
	end.position.x = 4.0
	var circuit := Circuit.new()
	circuit.progress_state = progress
	circuit.circuit_id = "tray_fixture"
	_add(stage, circuit, "Circuit")
	var targets := {"tray": tray, "water": water, "cold": cold, "bridge": bridge}
	var authored: Dictionary = Example.document.duplicate(true)
	for row in authored.nodes:
		row.target = str(circuit.get_path_to(targets[row.id]))
		if row.id == "bridge": row.stop = str(circuit.get_path_to(end))
		var child := Circuit.make_component(row)
		circuit.add_child(child)
		child.owner = stage
	circuit.links.assign(authored.links)
	circuit.rebuild()
	_check(circuit.diagnostics.is_empty(), "scene roles validate: " + ", ".join(circuit.diagnostics))
	var invalid := circuit.snapshot()
	for row in invalid.nodes:
		if row.id == "tray": row.target = str(circuit.get_path_to(water))
	_check(circuit.document_errors(invalid).any(func(error): return "лоток" in error.to_lower()), "plain Node3D accepted as a tray")
	var template: Dictionary = Example.instantiate_document()
	_check(template.get("links", []).size() == 3, "the example is portable")
	var packed := PackedScene.new()
	if _check(packed.pack(stage) == OK, "scene packs with the authored tray"):
		var reopened := packed.instantiate()
		var restored := reopened.get_node("Circuit")
		_check(restored.component("tray").kind == "elemental_tray" and restored.links == authored.links, "scene reopened both action ports")
		_check(Model.Catalog.is_tray(reopened.get_node("Tray")), "tray instance survived packing")
		reopened.free()

	circuit.toggle_lever("cold")
	await _frames(55)
	_check(not tray.wet and not tray.frozen and bridge.position.is_zero_approx(), "cold started the bridge with a dry tray")
	circuit.toggle_lever("cold")
	circuit.toggle_lever("water")
	await _frames(55)
	_check(tray.wet and not tray.frozen and tray.get_node("Water").visible, "water should fill the tray without freezing")
	_check(bridge.position.is_zero_approx(), "water alone started the bridge")
	circuit.toggle_lever("cold")
	await _frames(12)
	_check(bridge.position.is_zero_approx(), "bridge started before ice had formed")
	await _frames(45)
	_check(circuit.output_active("tray") and tray.get_node("Ice").visible and bridge.position.x > 0.0,
		"ice output did not start the bridge")
	await _frames(70)
	_check(circuit.output_active("bridge") and bridge.position.is_equal_approx(end.position), "bridge did not arrive")
	circuit.toggle_lever("cold")
	await _frames(60)
	_check(tray.get_node("Water").visible and not circuit.output_active("tray") and bridge.position.is_zero_approx(), "thaw did not reset the bridge")
	circuit.toggle_lever("water")
	circuit.toggle_lever("cold")
	await _frames(6)
	circuit.toggle_lever("water")
	await _frames(55)
	_check(tray.frozen and circuit.output_active("tray"), "water supplied after cold did not freeze")
	stage.free()
	for failure in _errors: printerr("MECHANISM_FROZEN_TRAY FAIL: ", failure)
	if _errors.is_empty(): print("MECHANISM_FROZEN_TRAY PASS: dry cold, water only, freezing, bridge, thaw, reverse input order and saved ports")
	quit(0 if _errors.is_empty() else 1)


func _add(stage: Node3D, node: Node3D, label: String) -> Node3D:
	node.name = label
	stage.add_child(node)
	node.owner = stage
	return node


func _frames(count: int) -> void:
	for frame in count: await physics_frame


func _check(ok: bool, failure: String) -> bool:
	if not ok: _errors.append(failure)
	return ok
