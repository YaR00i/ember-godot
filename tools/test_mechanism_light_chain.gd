extends SceneTree
## The editable example is also the real-world physics fixture.

const Circuit := preload("res://scripts/ember_mechanism_circuit.gd")
const Model := preload("res://scripts/ember_mechanism_graph.gd")
const Example := preload("res://content/editor/mechanism_templates/example_light_chain.tres")
var _errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := Node3D.new()
	stage.name = "LightChainFixture"
	root.add_child(stage)
	current_scene = stage
	var state := EmberExploreState.new()
	state.persistence_enabled = false
	state.restore_enabled = false
	stage.add_child(state)
	var circuit := Circuit.new()
	circuit.name = "Circuit"
	circuit.circuit_id = "fixture_light_chain"
	circuit.progress_state = state
	stage.add_child(circuit)
	circuit.owner = stage
	var plates: Array[Node3D] = []
	var weights: Array[RigidBody3D] = []
	var targets := {}
	for index in 3:
		var id: String = ["left", "middle", "right"][index]
		var at := Vector3(-8.0 + index * 2.0, 0, 0)
		var plate := _attach(stage, Area3D.new(), id.capitalize(), at)
		_box_shape(plate, Vector3(1.0, 0.5, 1.0))
		var weight := _attach(stage, RigidBody3D.new(), "Weight%d" % index, at + Vector3.BACK * 2.0) as RigidBody3D
		weight.freeze = true
		_box_shape(weight, Vector3.ONE * 0.2)
		targets[id] = plate
		plates.append(plate)
		weights.append(weight)
	var bridge := _attach(stage, AnimatableBody3D.new(), "Bridge", Vector3(0, 0, 0)) as AnimatableBody3D
	bridge.sync_to_physics = false
	_box_shape(bridge, Vector3(1.6, 0.2, 1.0))
	var end := _attach(stage, Marker3D.new(), "BridgeEnd", Vector3(0, 0, -2))
	var door := _attach(stage, AnimatableBody3D.new(), "Door", Vector3(3, 0, 0)) as AnimatableBody3D
	door.sync_to_physics = false
	_box_shape(door, Vector3(1.0, 1.0, 0.2))
	var clearance := _attach(stage, Area3D.new(), "Clearance", door.position)
	_box_shape(clearance, Vector3.ONE)
	var spotlight := _attach(stage, SpotLight3D.new(), "Spotlight", Vector3(8, 3, 0)) as SpotLight3D
	spotlight.spot_range = 10.0
	spotlight.spot_angle = 15.0
	spotlight.shadow_enabled = true
	var receiver := _attach(stage, MeshInstance3D.new(), "Receiver", Vector3(8, 3, -6)) as MeshInstance3D
	receiver.mesh = BoxMesh.new()
	receiver.mesh.size = Vector3.ONE * 0.4
	var result := _attach(stage, OmniLight3D.new(), "Beacon", Vector3(10, 3, -6)) as OmniLight3D
	var lever := _attach(stage, Node3D.new(), "Lever", Vector3(11, 1, -1))
	targets.merge({"bridge": bridge, "door": door, "switch": lever, "spot": spotlight, "receiver": receiver, "result": result})
	var blocker := _attach(stage, StaticBody3D.new(), "LightBlocker", Vector3(12, 3, -3))
	_box_shape(blocker, Vector3(1, 2, 0.3))

	var authored: Dictionary = Example.document.duplicate(true)
	for row in authored.nodes:
		if targets.has(row.id): row.target = str(circuit.get_path_to(targets[row.id]))
		if row.id == "door":
			row.clearance = str(circuit.get_path_to(clearance))
			row.offset = Vector3.UP * 2.0
		if row.id == "bridge": row.stop = str(circuit.get_path_to(end))
		var component := Circuit.make_component(row)
		circuit.add_child(component)
		component.owner = stage
	circuit.links.assign(authored.links)
	circuit.rebuild()
	if not _check(circuit.diagnostics.is_empty(), "authored bindings: " + ", ".join(circuit.diagnostics)):
		_finish()
		return
	var wrong := circuit.snapshot()
	for row in wrong.nodes:
		if row.id == "spot": row.target = str(circuit.get_path_to(result))
	_check(circuit.document_errors(wrong).any(func(message): return "SpotLight3D" in message),
		"omnidirectional light was accepted as a spotlight")
	wrong = authored.duplicate(true)
	wrong.links[7].from = "switch"
	_check(not Model.errors(wrong).is_empty(), "a lever was accepted in the spotlight port")
	var template: Dictionary = Example.instantiate_document()
	_check(template.get("nodes", []).size() == 10 and template.get("links", []).size() == 9,
		"example is importable as an editable template")
	var packed := PackedScene.new()
	if _check(packed.pack(stage) == OK, "pack example scene"):
		var restored := packed.instantiate()
		var other := restored.get_node("Circuit")
		_check(other.component("receiver").kind == "light_receiver" and other.links == circuit.links,
			"receiver role and both ports persist on reopen")
		restored.free()
	circuit.toggle_lever("switch")
	await _frames(8)
	_check(spotlight.visible and not result.visible and not circuit.output_active("receiver"), "light cannot open the disabled receiver")
	for index in 2: weights[index].position = plates[index].position
	await _frames(30)
	_check(not circuit.values.three and bridge.position.is_equal_approx(Vector3.ZERO), "two physical plates moved the bridge")
	weights[2].position = plates[2].position
	await _frames(32)
	_check(circuit.values.three and not circuit.values.bridge and door.position.y < 0.01 and not result.visible,
		"door reacted before the bridge arrived")
	await _frames(64)
	_check(circuit.values.bridge and not circuit.values.door and not result.visible, "receiver enabled before the door opened")
	await _frames(80)
	_check(circuit.values.door and circuit.values.receiver and result.visible, "both branches did not light the beacon")
	circuit.toggle_lever("switch")
	await _frames(8)
	_check(circuit.component("receiver").value and not circuit.values.receiver and not result.visible,
		"receiver should remain armed and wait for the separate lever")
	blocker.position.x = 8.0
	circuit.toggle_lever("switch")
	await _frames(8)
	_check(spotlight.visible and not circuit.values.receiver, "wall did not block the beam")
	blocker.position.x = 12.0
	await _frames(8)
	_check(circuit.values.receiver and result.visible, "signal did not recover after removing the wall")
	spotlight.rotate_y(PI * 0.5)
	await _frames(8)
	_check(not circuit.values.receiver, "receiver accepted a beam aimed away")
	spotlight.rotate_y(-PI * 0.5)
	spotlight.spot_range = 3.0
	await _frames(8)
	_check(not circuit.values.receiver, "receiver accepted light outside spotlight range")
	spotlight.spot_range = 10.0
	await _frames(8)
	_check(circuit.values.receiver, "receiver did not recover after restoring spotlight range")
	spotlight.light_energy = 0.0
	await _frames(8)
	_check(not circuit.values.receiver and "Приёмник: ждёт свет" in circuit.status(), "an unlit spotlight activated the receiver")
	spotlight.light_energy = 1.0
	await _frames(8)
	_check(result.visible, "beacon did not recover after restoring light energy")
	weights[2].position += Vector3.BACK * 2.0
	await _frames(10)
	_check(not circuit.values.receiver and not result.visible, "releasing a plate should cut the chain")
	stage.free()
	_finish()


func _attach(stage: Node3D, node: Node3D, label: String, at: Vector3) -> Node3D:
	node.name = label
	stage.add_child(node)
	node.owner = stage
	node.position = at
	return node


func _box_shape(parent: Node3D, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	parent.add_child(shape)
	shape.owner = parent.owner


func _frames(count: int) -> void:
	for frame in count: await physics_frame


func _check(ok: bool, failure: String) -> bool:
	if not ok: _errors.append(failure)
	return ok


func _finish() -> void:
	for failure in _errors: printerr("MECHANISM_LIGHT_CHAIN FAIL: ", failure)
	if _errors.is_empty(): print("MECHANISM_LIGHT_CHAIN PASS: three physical plates, bridge arrival, door open, spotlight occlusion, direction, range and saved roles")
	quit(0 if _errors.is_empty() else 1)
