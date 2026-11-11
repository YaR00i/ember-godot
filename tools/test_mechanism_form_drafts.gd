extends SceneTree
const Fixture = preload("res://tools/fixtures/ember_mixed_editor_test_fixture.gd")
const Actions = preload("res://addons/ember_import/ember_object_inspector_actions.gd")
const Workshop = preload("res://addons/ember_import/ember_mechanism_workspace.gd")
func _init():
	if not Fixture.prepare(self): quit.call_deferred(2); return
	run.call_deferred()
func run():
	var scene:=Node3D.new();root.add_child(scene)
	var history:=UndoRedo.new();var actions:=Actions.new();actions.configure(history)
	var circuit=actions.create_pressure_gate(scene,Vector3.ZERO,false)
	var saves:=[0]
	var window:=Workshop.new();root.add_child(window)
	window.setup(scene,actions,Callable(),Callable(),func():saves[0]+=1;return OK)
	window.focus_component(circuit,"door")
	var original=circuit.snapshot()
	window._name.text="Черновик двери"
	window.focus_component(circuit,"plate")
	window.focus_component(circuit,"door")
	var errors:Array[String]=[]
	if window._name.text!="Черновик двери":errors.append("selection dropped pending label")
	window._name.text="Черновик двери"
	window._refresh()
	if window._name.text!="Черновик двери":errors.append("refresh dropped pending label")
	if circuit.snapshot()!=original:errors.append("navigation committed the draft")
	if window._save_scene() or saves[0]!=0:errors.append("Save silently skipped pending fields")
	window.focus_component(circuit,"plate");window._name.text="Черновик плиты"
	window.focus_component(circuit,"door");window.focus_component(circuit,"plate")
	if window._name.text!="Черновик плиты":errors.append("second component draft lost")
	window.discard_form()
	window.focus_component(circuit,"door")
	window._seconds.value=2.75
	window._seconds.get_line_edit().text="3.25"
	window._seconds.get_line_edit().text_changed.emit("3.25")
	window.focus_component(circuit,"plate");window.focus_component(circuit,"door")
	if window._seconds.get_line_edit().text!="3.25":errors.append("raw numeric edit lost on selection")
	window._apply_fields()
	if circuit.component("door").label!="Черновик двери" or circuit.component("door").move_seconds!=3.25:errors.append("Apply missed pending label/SpinBox")
	if not window._drafts.is_empty():errors.append("successful Apply left a false draft")
	if not window._save_scene() or saves[0]!=1:errors.append("clean Save did not route once")
	var applied=circuit.snapshot()
	window._undo(false)
	if circuit.snapshot()!=original:errors.append("Apply Undo did not restore scene")
	window._undo(true)
	if circuit.snapshot()!=applied:errors.append("Apply Redo did not restore scene")
	window._name.text="Правка после истории"
	var external=circuit.snapshot()
	for row in external.nodes:
		if row.id=="door":row.offset.y=71
	actions.apply_mechanism_document(circuit,external)
	if window._name.text!="Правка после истории" or window._lift.value!=71:errors.append("refresh failed to rebase unchanged fields")
	window._apply_fields()
	if circuit.component("door").open_offset.y!=71:errors.append("draft clobbered unrelated external field")
	var valid=circuit.snapshot()
	window._name.text="Невалидная цель";window._target.select(0);window._apply_fields()
	if circuit.snapshot()!=valid or window._drafts.is_empty():errors.append("validation rejection lost draft or changed scene")
	window.discard_form()
	window._seconds.get_line_edit().text="broken +"
	window._seconds.get_line_edit().text_changed.emit("broken +")
	# Native focus loss may normalize the LineEdit without a text_changed signal.
	window._seconds.apply()
	if window.export_form_state().drafts[0].values.raw.get("seconds")!="broken +":errors.append("native SpinBox normalization lost raw draft")
	window._apply_fields()
	if circuit.snapshot()!=valid or window._seconds.get_line_edit().text!="broken +":errors.append("invalid numeric input was lost or committed")
	window.discard_all_forms()
	if not window._drafts.is_empty() or window._seconds.get_line_edit().text=="broken +":errors.append("discard did not restore numeric form")
	var other=actions.create_pressure_gate(scene,Vector3(250,0,0),false)
	window.focus_component(circuit,"door");window._name.text="Первый набор"
	window.focus_component(other,"door");window._name.text="Второй набор"
	window.focus_component(circuit,"door")
	if window._name.text!="Первый набор":errors.append("same component ID in another circuit overwrote draft")
	window.focus_component(other,"door")
	if window._name.text!="Второй набор":errors.append("other circuit draft lost")
	window._seconds.get_line_edit().text="broken +"
	window._seconds.get_line_edit().text_changed.emit("broken +")
	var state: Dictionary = bytes_to_var(var_to_bytes(window.export_form_state()))
	var replacement := Workshop.new();root.add_child(replacement)
	replacement.setup(scene,actions)
	replacement.import_form_state(state)
	replacement.focus_component(circuit,"door")
	if replacement._name.text!="Первый набор":errors.append("editor state lost first circuit draft")
	replacement.focus_component(other,"door")
	if replacement._name.text!="Второй набор" or replacement._seconds.get_line_edit().text!="broken +":errors.append("editor state lost raw input or second circuit")
	if replacement._save_scene():errors.append("restored pending state allowed silent Save")
	replacement.discard_all_forms()
	if not replacement.export_form_state().drafts.is_empty():errors.append("discard left persisted drafts")
	replacement.free()
	window.discard_all_forms()
	window._save=func():return ERR_CANT_CREATE
	if window._save_scene():errors.append("failed Save reported success")
	window.free(); history.clear_history(); scene.free(); history.free()
	await process_frame
	if not errors.is_empty():printerr("FAIL mechanism form drafts: ","; ".join(errors));quit(1);return
	print("PASS mechanism form drafts");quit()
