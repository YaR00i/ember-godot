extends SceneTree

const Visual = preload("res://scripts/ember_hoshi_visual.gd")
const Controls = preload("res://tools/ember_character_outline_controls.gd")
var errors := PackedStringArray()


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok: errors.append(message)


func run() -> void:
	for mode in [BaseMaterial3D.TRANSPARENCY_DISABLED, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR]:
		var patch := MeshInstance3D.new()
		patch.mesh = QuadMesh.new()
		var cloth := StandardMaterial3D.new()
		cloth.transparency = mode
		patch.mesh.material = cloth
		var materials: Array[ShaderMaterial] = []
		Visual.shade_surfaces([patch], {}, 1.0, false, true, {}, materials)
		var opaque: bool = mode == BaseMaterial3D.TRANSPARENCY_DISABLED
		check(materials[0].get_shader_parameter("opaque_base") == opaque, "Clothing alpha mode changed")
		check(materials[0].next_pass.get_shader_parameter("opaque_base") == opaque, "Outline alpha mode changed")
		patch.free()
	var body := CharacterBody3D.new()
	root.add_child(body)
	var visual := Visual.new()
	body.add_child(visual)
	if not visual.setup(body,1.0,null,false,load(Visual.MIRA_AVATAR_PATH),"mira"):
		push_error("Failed to open Mira")
		quit(1)
		return
	visual.set_process(false)
	visual._outline_model_path = "res://fixture-clothing-%d" % OS.get_process_id()
	var panel := Controls.new()
	root.add_child(panel)
	panel.setup(visual)
	for slot: Dictionary in visual.clothing_slots().values():
		for field in Visual.CharacterOutline.FINISH_KEYS: check(slot[field] != null,"Missing shader default for "+field)
	panel._edit_clothing()
	var dialog := panel.get_child(-1) as AcceptDialog
	var select: OptionButton = dialog.find_children("*","OptionButton",true,false)[0]
	var id := "Пряжки · латунь"
	var button: Button
	for row: Button in dialog.find_children("*","Button",true,false):
		if row.text == "Сатин": button = row
	for i in select.item_count:
		if select.get_item_text(i) == id:
			select.select(i)
			select.item_selected.emit(i)
	check(select.get_item_text(select.selected)==id and button != null,"Visible buckle is missing from the editor")
	for spin: SpinBox in dialog.find_children("*","SpinBox",true,false):
		check(is_finite(spin.value),"Invalid authored material value")
	if button != null: button.pressed.emit()
	var count := 0
	for mat in visual.toon:
		if mat.get_meta("clothing_slot","") != id: continue
		count += 1
		check(is_equal_approx(mat.get_shader_parameter("fabric_sheen"),0.48),"Satin preset was not applied to every buckle")
	check(count>0,"No matching material in rendered meshes")
	panel._save()
	var saved := Visual.CharacterOutline.read(visual._outline_model_path)
	check(saved.finishes.has(id) and saved.finishes.size() == 1,"Saved material leaked into another slot")
	visual.preview_character_outline(Visual.CharacterOutline.DEFAULTS)
	visual.preview_character_outline(saved)
	for row: Button in dialog.find_children("*","Button",true,false):
		if row.text == "Вернуть материал модели": row.pressed.emit()
	check(visual.character_outline_values().finishes.is_empty(),"Restore did not remove the override")
	for mat in visual.toon:
		if mat.get_meta("clothing_slot","") == id:
			check(is_equal_approx(mat.get_shader_parameter("finish_metallic"),0.65),"Restored buckle lost its authored metallic value")
	DirAccess.remove_absolute(Visual.CharacterOutline.path_for(visual._outline_model_path))
	for message in errors: push_error(message)
	if errors.is_empty(): print("PASS clothing editor, save, reload and restore")
	quit(0 if errors.is_empty() else 1)
