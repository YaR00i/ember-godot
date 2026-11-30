@tool
extends EditorPlugin
const Shapes = preload("res://addons/ember_import/ember_voxel_shapes.gd")
var errors: Array[String] = []
func _enter_tree() -> void:
	if "--cleanup-editor-smoke" in OS.get_cmdline_user_args(): run.call_deferred()
func run() -> void:
	if not FileAccess.file_exists("res://.cleanup-review") or FileAccess.file_exists("res://.git/HEAD"):
		push_error("REFUSED author checkout")
		get_tree().quit(2)
		return
	while EditorInterface.get_resource_filesystem().is_scanning(): await get_tree().process_frame
	for frame in 20: await get_tree().process_frame
	var importer: EditorPlugin
	var canvas: EditorPlugin
	var animation: EditorPlugin
	for child in get_parent().get_children():
		var script: Script = child.get_script()
		if script == null: continue
		match script.resource_path:
			"res://addons/ember_import/plugin.gd": importer = child
			"res://addons/ember_surface_canvas/plugin.gd": canvas = child
			"res://addons/ember_animation/plugin.gd": animation = child
	if importer == null or canvas == null or animation == null:
		errors.append("editor plugins missing")
	else:
		var source: EmberVoxelModelResource = Shapes.build("block", Vector3i(16, 8, 16), 16, Color.BROWN, "cleanup_smoke", "Lifecycle fixture").source
		var path := "user://ember-tests/cleanup-smoke.tres"
		importer._open_surface_canvas(source, path)
		for frame in 8: await get_tree().process_frame
		if canvas._workspace._resource_path != path:
			errors.append("Surface Canvas command did not reach its workspace")
		if not is_instance_valid(animation._catalog) or not animation._catalog.is_inside_tree():
			errors.append("animation screen is detached")
		if not is_instance_valid(importer._graph_workspace) or not importer._graph_workspace.is_inside_tree():
			errors.append("graph screen is detached")
	print("EDITOR_WORKSPACES ", {"engine":Engine.get_version_info().string,"errors":errors})
	get_tree().quit(errors.size())
