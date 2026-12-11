@tool
extends EditorInspectorPlugin

const TerrainAreaPanel := preload("terrain_area_panel.gd")
const TreeMeshBake := preload("tree_mesh_bake.gd")
var _history: EditorUndoRedoManager

func _init(history: EditorUndoRedoManager) -> void:
	_history = history

func _can_handle(object: Object) -> bool:
	if object is CosmoTreeGen:
		return true
	return object.is_class("TerrainArea") and not object.is_class("TerrainPath") and (object.get("mode") in [0, 4])

func _parse_begin(object: Object) -> void:
	if object is CosmoTreeGen:
		_add_tree_export(object)
		return
	if object.get("profile") is Resource:
		var panel := TerrainAreaPanel.new()
		panel.configure(object as Node, _history)
		add_custom_control(panel)


func _add_tree_export(tree: Node3D) -> void:
	var bake := Button.new()
	bake.text = "Сохранить дерево для Terrain3D…"
	add_custom_control(bake)
	bake.pressed.connect(_open_tree_export.bind(tree))


func _open_tree_export(tree: Node3D) -> void:
	if not is_instance_valid(tree):
		return
	var dialog := EditorFileDialog.new()
	dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	dialog.access = EditorFileDialog.ACCESS_RESOURCES
	dialog.add_filter("*.scn", "Сцена дерева")
	dialog.current_file = tree.name.validate_filename() + ".scn"
	EditorInterface.get_base_control().add_child(dialog)
	dialog.canceled.connect(dialog.queue_free)
	dialog.file_selected.connect(_save_tree.bind(tree, dialog))
	dialog.popup_centered_ratio(0.5)


func _save_tree(path: String, tree: Node3D, dialog: EditorFileDialog) -> void:
	if is_instance_valid(tree):
		var error := TreeMeshBake.save_tree(tree, path)
		if error != OK:
			push_error("Сохранение дерева: %s (%s)" % [path, error_string(error)])
		else:
			EditorInterface.get_resource_filesystem().scan()
	dialog.queue_free()
