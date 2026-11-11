extends SceneTree
const Interaction = preload("res://addons/ember_import/ember_voxel_selection_interaction.gd")
const GeneratorPanel = preload("res://addons/ember_import/ember_voxel_generator_panel.gd")
const SelectionPanel = preload("res://addons/ember_import/ember_voxel_selection_panel.gd")
const WorldEditor = preload("res://addons/ember_import/ember_world_editor.gd")
const Preparation = preload("res://scripts/ember_detail_preparation.gd")
const Materials = preload("res://scripts/ember_voxel_surface_materials.gd")
# Real maps load the shared terrain shader before preparing their grass material.
# A separate pure-ResourceLoader cold repro is recorded in the cleanup evidence.
const FlowerShader = preload("res://shaders/ember_compact_flower.gdshader")
var failures := 0
class WorkspaceStub extends Control:
	var _selection_panel: Control
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var shader_host := Node.new()
	root.add_child(shader_host)
	var callback_owner := Node.new()
	var cancelled: Callable = callback_owner.is_queued_for_deletion
	callback_owner.free()
	Preparation._detail_shaders[Materials.GRASS_MATERIAL_PATH] = null
	check(not await Preparation.prepare_shader(false, shader_host, cancelled), "pending shader cancels after callback owner disposal")
	Preparation._detail_shaders.erase(Materials.GRASS_MATERIAL_PATH)
	shader_host.free()
	var loading_host := Node.new()
	root.add_child(loading_host)
	check(not await Preparation.prepare_shader(true, loading_host, func(): return true), "shader waiter can cancel")
	loading_host.free()
	var shader_deadline := Time.get_ticks_msec() + 5000
	while Preparation._detail_shaders.get(Materials.FLOWER_MATERIAL_PATH) == null and Time.get_ticks_msec() < shader_deadline:
		await process_frame
	check(Preparation._detail_shaders.get(Materials.FLOWER_MATERIAL_PATH) is ShaderMaterial, "shared loader completes after shader waiter disposal")
	check(ResourceLoader.load_threaded_get_status(Materials.FLOWER_MATERIAL_PATH) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, "shader request result was collected")
	for dead_part in ["hover", "ghost", "panel", "workspace", "queued_hover"]:
		var host := WorkspaceStub.new()
		host.hide()
		var panel := SelectionPanel.new()
		host._selection_panel = panel
		host.add_child(panel)
		root.add_child(host)
		var visual_root := Node3D.new()
		root.add_child(visual_root)
		var interaction := Interaction.new()
		interaction.workspace = host
		interaction._hover = MeshInstance3D.new()
		interaction._ghost = MultiMeshInstance3D.new()
		visual_root.add_child(interaction._hover)
		visual_root.add_child(interaction._ghost)
		root.add_child(interaction)
		interaction.dragging = true
		match dead_part:
			"hover": interaction._hover.free()
			"ghost": interaction._ghost.free()
			"panel": panel.free()
			"workspace": host.free()
			"queued_hover": interaction._hover.queue_free()
		interaction._process(0.016)
		check(not interaction.dragging and not interaction.is_processing(), "selection survives disposed sibling: " + dead_part)
		interaction.free()
		visual_root.free()
		if is_instance_valid(host): host.free()
		await process_frame
	var generator := GeneratorPanel.new()
	root.add_child(generator)
	var original_history: UndoRedo = generator.history
	generator.history.create_action("Lifecycle fixture")
	generator.history.add_do_method(generator.set_meta.bind("fixture", 2))
	generator.history.add_undo_method(generator.set_meta.bind("fixture", 1))
	generator.history.commit_action()
	root.remove_child(generator)
	root.add_child(generator)
	check(is_instance_valid(generator.history) and generator.history == original_history, "generator history survives temporary tree exit")
	if is_instance_valid(generator.history):
		generator.undo_parameters()
		check(generator.get_meta("fixture") == 1, "generator Undo after re-entry")
		generator.redo_parameters()
		check(generator.get_meta("fixture") == 2, "generator Redo after re-entry")
	generator.free()
	check(not is_instance_valid(original_history), "generator history disposed with owner")
	var disposed := GeneratorPanel.new()
	root.add_child(disposed)
	disposed.history.free()
	disposed.free()
	var world_editor := WorldEditor.new()
	world_editor.tools = OptionButton.new()
	world_editor.tools.add_item("Fixture")
	var tool_button := Button.new()
	world_editor._tool_buttons.append(tool_button)
	world_editor.tools.free()
	tool_button.free()
	world_editor._set_busy(false)
	world_editor.free()
	print("AUTHORING_LIFECYCLE failures=", failures)
	quit(failures)
