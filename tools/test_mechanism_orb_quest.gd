extends SceneTree

const Fixture := preload("res://tools/fixtures/ember_orb_fixture.gd")
const QuestID := "mechanism_orb_gate"
const AUTHORED_RULES := {"air": {"property": "element", "value": "air"},
	"mark": {"property": "seal_mark", "value": "moon"}}
var _errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _variant("ice", false)
	await _variant("code", true)
	var modes := PackedStringArray(["ice", "code"])
	for mode in AUTHORED_RULES:
		if not OS.get_environment("EMBER_ORB_SCENE_" + mode.to_upper()).is_empty():
			await _variant(mode, false)
			modes.append(mode)
	for error in _errors: printerr("MECHANISM_ORB FAIL: ", error)
	if _errors.is_empty(): print("MECHANISM_ORB PASS [", ", ".join(modes), "]: charge, filter, door, objective, VFX replacement and save/restore")
	quit(0 if _errors.is_empty() else 1)


func _variant(mode: String, require_code: bool) -> void:
	var directory := "user://ember-tests/orb-quest-%d-%s" % [OS.get_process_id(), mode]
	var state := _state(directory)
	var scene := _spawn(mode, state)
	await _frames(5)
	var circuit: Node3D = scene.get_node("OrbCircuit")
	var roles := _roles(circuit)
	if not _check(circuit.diagnostics.is_empty(), "%s: %s" % [mode, circuit.diagnostics]):
		scene.free()
		state.free()
		return
	var actor := _player(scene, state)
	var orb: Node3D = scene.get_node("Orb")
	var ice: Node3D = scene.get_node("IceStation")
	var code: Node3D = scene.get_node("CodeStation")
	var socket: Node3D = scene.get_node("SocketStation")
	var door: Node3D = scene.get_node("Door")
	var rule: Dictionary = AUTHORED_RULES.get(mode, {"property": "element", "value": "ice"})
	var authored := AUTHORED_RULES.has(mode)
	actor.global_position = orb.global_position - Vector3.UP * 0.35 + Vector3.BACK * 0.25
	var pickup: EmberInteract = orb.get_node("Pickup")
	_check(actor._nearest() == pickup and actor.activate_interact(pickup), "normal player interaction did not pick up the sphere")
	_touch(actor, ice)
	_check(orb.item_parameters().is_empty(), "charging must wait for the active quest stage")
	_touch(actor, socket)
	_check(not orb.is_in_socket() and orb.is_carried(), "neutral sphere must remain in hand")
	var start := EmberActionScript.queue_for("mechanism_orb_gate_start")
	if _check(start.ok and start.steps.size() == 1 and start.steps[0].type == "set_flag", "resolve the authorable quest start action"):
		state.apply_authored_flag(start.steps[0].flag, start.steps[0].value)
	await _frames(5)
	if authored:
		_touch(actor, code)
		_touch(actor, socket)
		_check(not orb.is_in_socket() and orb.is_carried(), "a different parameter did not satisfy the authored condition")
	_touch(actor, ice)
	_check(orb.item_parameters().get(rule.property) == rule.value, "active stage did not set the parameter: " + mode)
	if authored:
		_check(orb.get_node_or_null("ItemVisual/ParameterEffect_" + rule.property) != null, "charging does not mount the authored VFX: " + mode)
	if require_code:
		_touch(actor, socket)
		_check(not orb.is_in_socket() and orb.is_carried(), "ice bypassed the saved Code=5 condition")
		_touch(actor, code)
		_check(int(orb.item_parameters().get("code", -1)) == 5, "code station did not set Code=5")
	_touch(actor, socket)
	_check(orb.is_in_socket() and not orb.is_carried(), "socket did not seat the same sphere")
	await _frames(7)
	_check(door.position.y > 0.5 and door.position.y < 2.45 and not _objective(state).done, "objective completed before door arrival")
	await _frames(65)
	_check(_objective(state).done and circuit.output_active(roles.door.component_id), "door arrival did not complete target objective")
	_check(not roles.ice.value and not roles.code.value, "finished quest stage left the chargers enabled")
	_check(state.save_autosave(), "write autosave with the installed item and quest goal")
	scene.free()
	state.free()
	var restored := _state(directory)
	_check(restored.load_autosave(), "load the saved quest and sphere")
	restored.restore_enabled = false
	scene = _spawn(mode, restored)
	await _frames(65)
	orb = scene.get_node("Orb")
	socket = scene.get_node("SocketStation")
	circuit = scene.get_node("OrbCircuit")
	roles = _roles(circuit)
	_check(orb.pickup_id == "orb_fixture_item" and orb.is_in_socket() and _objective(restored).done,
		"reload lost the sphere identity, dock or quest objective")
	_check(orb.item_parameters().get(rule.property) == rule.value and (not require_code or int(orb.item_parameters().get("code", -1)) == 5),
		"reload lost the typed parameter values")
	if authored:
		_check(orb.get_node_or_null("ItemVisual/ParameterEffect_" + rule.property) != null, "the authored VFX did not reappear after reload: " + mode)
	_check(circuit.output_active(roles.door.component_id), "door did not reopen from restored occupancy")
	actor = _player(scene, restored)
	_touch(actor, socket)
	await _frames(65)
	_check(orb.is_carried() and not orb.is_in_socket() and _objective(restored).done and not circuit.output_active(roles.door.component_id),
		"retrieving the sphere should close the door while keeping quest progress")
	if authored:
		var replacement := "ice" if mode == "air" else "sun"
		_check(orb.change_carried_parameter(actor, {"property": rule.property, "value": replacement})
			and orb.get_node_or_null("ItemVisual/ParameterEffect_" + rule.property) == null,
			"replacing the parameter value must remove its previous VFX")
	scene.free()
	restored.free()


func _roles(circuit: Node3D) -> Dictionary:
	var roles := {}
	for child in circuit.components():
		if child.label == "Зарядник льда": roles.ice = child
		if child.label == "Зарядник кода": roles.code = child
		if child.kind == "door": roles.door = child
	return roles


func _spawn(mode: String, state: EmberExploreState) -> Node3D:
	var path := OS.get_environment("EMBER_ORB_SCENE_" + mode.to_upper())
	var scene: Node3D
	if not path.is_empty():
		scene = load(path).instantiate()
	else:
		scene = Node3D.new()
		var targets := Fixture.add_objects(scene)
		var circuit := Fixture.Circuit.new()
		circuit.circuit_id = "orb_fixture_circuit"
		Fixture.attach(scene, circuit, "OrbCircuit")
		var authored: Dictionary = Fixture.Example.document.duplicate(true)
		Fixture.bind(authored, circuit, targets)
		for row in authored.nodes:
			if row.kind == "property_socket" and mode == "code":
				row.property_rule = {"property": "code", "value": 5}
			circuit.add_child(Fixture.Circuit.make_component(row))
		circuit.links.assign(authored.links)
	scene.get_node("Orb").progress_state = state
	scene.get_node("OrbCircuit").progress_state = state
	root.add_child(scene)
	current_scene = scene
	return scene


func _state(directory: String) -> EmberExploreState:
	var state := EmberExploreState.new()
	state.storage_root = directory
	state.legacy_storage_root = directory.path_join("legacy")
	state.restore_enabled = false
	root.add_child(state)
	state.persistence_enabled = true
	return state


func _objective(state: EmberExploreState) -> Dictionary:
	return EmberQuestCatalog.objective_state(QuestID, "open", state.flags, state.inventory)


func _player(scene: Node3D, state: EmberExploreState) -> EmberPlayer:
	var player := EmberPlayer.new()
	player.progress_state = state
	player.tile_size = 1.0
	scene.add_child(player)
	player.set_physics_process(false)
	return player


func _touch(actor: EmberPlayer, marker: Node3D) -> void:
	actor.global_position = marker.global_position + Vector3(0.0, -0.6, 0.45)
	var station: EmberInteract = marker.get_node("PropertyStation")
	_check(actor._nearest() == station and actor.activate_interact(station), "normal player interaction did not choose " + str(marker.name))


func _frames(count: int) -> void:
	for frame in count: await physics_frame


func _check(ok: bool, error: String) -> bool:
	if not ok: _errors.append(error)
	return ok
