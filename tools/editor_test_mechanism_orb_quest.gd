@tool
extends "res://tools/editor_test_mechanism_link.gd"

const Fixture := preload("res://tools/fixtures/ember_orb_fixture.gd")
const TEST_SCENE := "res://qa_orb_code.tscn"
const BASELINE := "res://qa_orb_ice.tscn"


func _ready() -> void:
	if not ProjectSettings.globalize_path("res://").contains("/Temp/ember-"): return
	if OS.get_environment("EMBER_ORB_EDITOR_QA") == "1": _run_orb.call_deferred()


func _run_orb() -> void:
	var importer := await _ready_importer()
	var scene := EditorInterface.get_edited_scene_root() as Node3D
	if scene == null or scene.scene_file_path != TEST_SCENE:
		var deadline := Time.get_ticks_msec() + 90000
		while EditorInterface.get_resource_filesystem().is_scanning() and Time.get_ticks_msec() < deadline:
			await _frames(5)
		EditorInterface.open_scene_from_path(TEST_SCENE)
		while Time.get_ticks_msec() < deadline:
			await _frames(5)
			scene = EditorInterface.get_edited_scene_root() as Node3D
			if scene != null and scene.scene_file_path == TEST_SCENE: break
	if not _check(importer != null and scene != null and scene.scene_file_path == TEST_SCENE, "open the disposable sphere fixture"):
		_finish()
		return
	await _frames(12)
	var targets := Fixture.add_objects(scene)
	EditorInterface.set_main_screen_editor("3D")
	importer._mechanism_world_wires._toggle.button_pressed = true
	importer._mechanism_select_tool.call("Схема")
	var workspace: Window = importer._mechanism_workspace
	var examples := workspace._editor_body.find_child("MechanismExamples", true, false) as MenuButton
	examples.get_popup().index_pressed.emit(5)
	var circuit: Node3D = workspace.root_circuit()
	if not _check(circuit != null, "insert the sphere quest example"):
		_finish()
		return
	circuit.name = "OrbCircuit"
	var document: Dictionary = circuit.snapshot()
	Fixture.bind(document, circuit, targets)
	var result: Dictionary = importer._interact_actions.apply_mechanism_document(circuit, document)
	if not _check(result.ok, "bind the authored objects: " + str(result.error)):
		_finish()
		return
	var socket := _example_row(workspace, "property_socket")
	var id: String = socket.id
	_check(socket.property_rule == {"property": "element", "value": "ice"}, "baseline condition is not ice")
	var baseline := PackedScene.new()
	_check(baseline.pack(scene) == OK and ResourceSaver.save(baseline, BASELINE) == OK, "save the baseline ice fixture")
	importer._mechanism_inspector.focus_component(circuit, id)
	_set_code(workspace)
	workspace.discard_form()
	_check(workspace._property_picker.get_selected_metadata() == "element", "discard must restore the ice form")
	_set_code(workspace)
	workspace._apply_fields()
	var code_rule := {"property": "code", "value": 5}
	_check(circuit.component(id).property_rule == code_rule, "the editor did not apply the typed Code=5 rule")
	workspace._undo(false)
	_check(circuit.component(id).property_rule == {"property": "element", "value": "ice"}, "Undo did not restore ice")
	workspace._undo(true)
	_check(circuit.component(id).property_rule == code_rule, "Redo did not restore Code=5")
	if _check(EditorInterface.save_scene() == OK, "save the author edit"):
		var reopened := (ResourceLoader.load(TEST_SCENE, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
		var saved := reopened.get_node_or_null("OrbCircuit")
		_check(saved != null and saved.component(id).property_rule == code_rule
			and saved.links.size() == 4, "scene reopen did not keep the Code=5 rule and the quest wires")
		reopened.free()
	if _errors.is_empty(): print("MECHANISM_ORB_EDITOR PASS: example, property picker, Code=5, discard, Undo/Redo and scene reopen")
	get_tree().quit(0 if _errors.is_empty() else 1)


func _set_code(workspace: Window) -> void:
	workspace._choose(workspace._property_picker, "code")
	workspace._property_picker.item_selected.emit(workspace._property_picker.selected)
	workspace._code_value.text = "5"
	workspace._code_value.text_changed.emit("5")
