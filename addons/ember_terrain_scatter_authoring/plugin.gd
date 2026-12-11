@tool
extends EditorPlugin

const Inspector := preload("terrain_area_inspector.gd")
var _inspector: EditorInspectorPlugin

func _enter_tree() -> void:
	_inspector = Inspector.new(get_undo_redo())
	add_inspector_plugin(_inspector)

func _exit_tree() -> void:
	remove_inspector_plugin(_inspector)
	_inspector = null
