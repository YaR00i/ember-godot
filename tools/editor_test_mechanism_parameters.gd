@tool
extends "res://tools/editor_test_mechanism_link.gd"
## Load from a fixture plugin in a disposable checkout; it publishes test data.

const Fixture := preload("res://tools/fixtures/ember_orb_fixture.gd")
const Parameters := preload("res://scripts/ember_item_parameters.gd")
const BASE := "res://qa_parameters_base.tscn"
const AIR := "res://qa_parameters_air.tscn"
const MARK := "res://qa_parameters_mark.tscn"
const EFFECT := "res://qa_parameters_effect.tscn"


func _ready() -> void:
	if ProjectSettings.globalize_path("res://").contains("/Temp/ember-") and OS.get_environment("EMBER_PARAMETERS_EDITOR_QA") == "1":
		_run_parameters.call_deferred()


func _run_parameters() -> void:
	var importer := await _ready_importer()
	var scene := EditorInterface.get_edited_scene_root() as Node3D
	if scene == null or scene.scene_file_path != BASE:
		var deadline := Time.get_ticks_msec() + 120000
		while EditorInterface.get_resource_filesystem().is_scanning() and Time.get_ticks_msec() < deadline:
			await _frames(5)
		EditorInterface.open_scene_from_path(BASE)
		while Time.get_ticks_msec() < deadline:
			await _frames(5)
			scene = EditorInterface.get_edited_scene_root() as Node3D
			if scene != null and scene.scene_file_path == BASE: break
	if not _check(importer != null and scene != null and scene.scene_file_path == BASE, "open the disposable parameter fixture"):
		_end()
		return
	importer._open_game_systems()
	await _frames(5)
	var graph: Control = importer._graph_workspace
	# A reused QA cache can carry a draft in another Graph workspace.
	if graph._discard_draft_dialog.visible:
		graph._discard_draft_dialog.confirmed.emit()
		graph._discard_draft_dialog.hide()
		await _frames(5)
	var library: Control = graph._game_systems_workspace
	if not _check(library.is_visible_in_tree(), "show the actual Game Systems screen"):
		_end()
		return
	library.find_child("GameSystemsModule_parameter", true, false).pressed.emit()
	var effect := _make_effect()
	if not _check(effect != null, "create a 3D effect scene for the picker"):
		_end()
		return
	library.select_module("parameter", "element")
	library.find_child("GameSystemsEditDraft", true, false).pressed.emit()
	await _add_value(library, "air", "Воздух", effect)
	var draft: Control = library._draft_editor
	var preview: Control = draft._parameter_preview
	_check(preview._view.own_world_3d and is_instance_valid(preview._effect), "the linked 3D scene is present in an isolated preview")
	if is_instance_valid(preview._effect):
		var original: int = preview._effect.get_instance_id()
		draft._parameter_replay.pressed.emit()
		_check(preview._effect.get_instance_id() != original, "replay restarts the selected effect")
	var values_before: Array = library._session.draft.values.duplicate(true)
	var air_index: int = draft._parameter_index
	draft._parameter_list.item_selected.emit(1)
	_check(draft._parameter_name.text == "Лёд" and draft._parameter_replay.disabled, "switching the value updates the card and clears the old effect")
	draft._parameter_list.item_selected.emit(air_index)
	_check(is_instance_valid(draft._parameter_preview._effect) and library._session.draft.values == values_before, "browse back to Air without editing the draft")
	draft._undo.pressed.emit()
	await _frames(2)
	_check(library._session.draft.value_entry("air").get("effect") == null, "Undo clears the draft effect")
	_check(draft._parameter_replay.disabled, "Undo also clears the preview")
	draft._redo.pressed.emit()
	await _frames(2)
	_check(library._session.draft.value_entry("air").get("effect") != null, "Redo restores the 3D effect")
	_check(not draft._parameter_replay.disabled, "Redo also restores the preview")
	_check(not draft._save.disabled, "the valid draft is ready to save")
	var capture := OS.get_environment("EMBER_PARAMETERS_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		var image := EditorInterface.get_base_control().get_viewport().get_texture().get_image()
		if image != null: image.save_png(capture)
	draft._save.pressed.emit()
	var air := Parameters.definition("element").value_entry("air")
	if not _check(air.get("label") == "Воздух" and air.get("effect") != null, "publish and reload air with its scene reference"):
		_end()
		return
	library.find_child("GameSystemsEditDraft", true, false).pressed.emit()
	await _add_value(library, "draft_only", "Временное значение", null)
	library._draft_actions.get_node("GameSystemsDraftDiscard").pressed.emit()
	library._discard_dialog.confirmed.emit()
	library._discard_dialog.hide()
	await _frames(3)
	_check(Parameters.definition("element").value_entry("draft_only").is_empty() and not library.has_unsaved_changes(), "discard leaves publication intact")
	_new_parameter(library, "pressure", "Давление")
	await _frames(3)
	var kind := library._draft_editor.find_child("ParameterKind", true, false) as OptionButton
	kind.select(1)
	kind.item_selected.emit(1)
	await _frames(2)
	await _add_value(library, "5", "Пять", null)
	library._draft_editor._save.pressed.emit()
	_check(Parameters.valid("pressure", 5) and not Parameters.valid("pressure", "5"), "author a typed integer parameter")
	_new_parameter(library, "seal_mark", "Печать")
	await _frames(3)
	await _add_value(library, "moon", "Луна", effect)
	await _add_value(library, "sun", "Солнце", null)
	library._draft_editor._save.pressed.emit()
	if not _check(Parameters.valid("seal_mark", "moon") and not Parameters.valid("seal_mark", "air"), "author a distinct parameter with its own values"):
		_end()
		return
	var targets := Fixture.add_objects(scene)
	EditorInterface.set_main_screen_editor("3D")
	importer._mechanism_world_wires._toggle.button_pressed = true
	importer._mechanism_select_tool.call("Схема")
	var workspace: Window = importer._mechanism_workspace
	var examples := workspace._editor_body.find_child("MechanismExamples", true, false) as MenuButton
	examples.get_popup().index_pressed.emit(5)
	var circuit: Node3D = workspace.root_circuit()
	if not _check(circuit != null, "insert the sphere quest example in the mechanism editor"):
		_end()
		return
	circuit.name = "OrbCircuit"
	var document: Dictionary = circuit.snapshot()
	Fixture.bind(document, circuit, targets)
	var result: Dictionary = importer._interact_actions.apply_mechanism_document(circuit, document)
	if not _check(result.ok, "bind the sphere puzzle: " + str(result.error)):
		_end()
		return
	var charger_id := ""
	for component in circuit.components():
		if component.label == "Зарядник льда": charger_id = component.component_id
	if not _check(not charger_id.is_empty(), "find the original element charger"):
		_end()
		return
	var socket_id := str(_example_row(workspace, "property_socket").id)
	var air_rule := {"property": "element", "value": "air"}
	var mark_rule := {"property": "seal_mark", "value": "moon"}
	_edit_rule(importer, workspace, circuit, charger_id, air_rule)
	_edit_rule(importer, workspace, circuit, socket_id, air_rule)
	workspace._undo(false)
	_check(circuit.component(socket_id).property_rule == {"property": "element", "value": "ice"}, "Undo restores the old ice condition")
	workspace._undo(true)
	_check(circuit.component(socket_id).property_rule == air_rule, "Redo restores the air condition")
	_save_scene_copy(scene, AIR, socket_id, air_rule)
	_edit_rule(importer, workspace, circuit, charger_id, mark_rule)
	_edit_rule(importer, workspace, circuit, socket_id, mark_rule)
	_check(EditorInterface.save_scene() == OK, "use the normal scene save with a new parameter condition")
	_save_scene_copy(scene, MARK, socket_id, mark_rule)
	_end()


func _new_parameter(library: Control, id: String, label: String) -> void:
	library.find_child("GameSystemsNew", true, false).pressed.emit()
	library._create_id.text = id
	library._create_name.text = label
	library._create_dialog.confirmed.emit()
	library._create_dialog.hide()


func _add_value(library: Control, id: String, label: String, effect: PackedScene) -> void:
	var index: int = library._session.draft.values.size()
	library._draft_editor.find_child("ParameterAddValue", true, false).pressed.emit()
	await _frames(2)
	var row: Control = library._draft_editor.find_child("ParameterValue%d" % index, true, false)
	for pair in [["ParameterValueId", id], ["ParameterValueLabel", label]]:
		var field := row.find_child(pair[0], true, false) as LineEdit
		field.text = pair[1]
		field.text_changed.emit(field.text)
	if effect != null:
		var picker := row.find_child("ParameterValueEffect", true, false) as EditorResourcePicker
		picker.edited_resource = effect
		picker.resource_changed.emit(effect)


func _edit_rule(importer: Node, workspace: Window, circuit: Node3D, id: String, rule: Dictionary) -> void:
	importer._mechanism_inspector.focus_component(circuit, id)
	workspace._choose(workspace._property_picker, rule.property)
	workspace._property_picker.item_selected.emit(workspace._property_picker.selected)
	workspace._choose(workspace._element_picker, rule.value)
	workspace._element_picker.item_selected.emit(workspace._element_picker.selected)
	workspace._apply_fields()
	_check(circuit.component(id).property_rule == rule, "apply authored rule %s to %s" % [rule, id])


func _save_scene_copy(scene: Node3D, path: String, socket_id: String, rule: Dictionary) -> void:
	var packed := PackedScene.new()
	if not _check(packed.pack(scene) == OK and ResourceSaver.save(packed, path) == OK, "save the fixture for a cold game launch"):
		return
	var reopened := (ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	_check(reopened.get_node("OrbCircuit").component(socket_id).property_rule == rule, "the saved scene keeps the exact authored value ID")
	reopened.free()


func _make_effect() -> PackedScene:
	var ring := MeshInstance3D.new()
	ring.name = "ParameterTestRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.253
	torus.outer_radius = 0.27
	ring.mesh = torus
	var finish := StandardMaterial3D.new()
	finish.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	finish.albedo_color = Color("#b1fff2")
	ring.material_override = finish
	var scene := PackedScene.new()
	var packed := scene.pack(ring)
	ring.free()
	return ResourceLoader.load(EFFECT) as PackedScene if packed == OK and ResourceSaver.save(scene, EFFECT) == OK else null


func _end() -> void:
	if _errors.is_empty(): print("PARAMETERS_EDITOR PASS: create parameter, extend element, select 3D FX, undo/redo, discard, apply rules and save/reopen")
	get_tree().quit(0 if _errors.is_empty() else 1)
