@tool
extends Node

signal placed(scene: Node, point: Vector3, objective_id: String, document: Dictionary)
signal canceled(objective_id: String)

const ThemeStyle = preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")
const ObjectBrush = preload("res://addons/ember_import/ember_voxel_object_brush.gd")
const CURSOR_COLOR := Color("e0bd7d")

var _plugin: EditorPlugin
var _panel: PanelContainer
var _label: Label
var _scene: Node
var _terrain: Node3D
var _objective_id := ""
var _document: Dictionary = {}
var _camera: Camera3D
var _cursor := Vector3.INF


func attach(plugin: EditorPlugin) -> void:
	_plugin = plugin
	_panel = PanelContainer.new()
	_panel.name = "QuestPointTools"
	_panel.theme = ThemeStyle.build(EditorInterface.get_editor_theme())
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 150
	_panel.add_child(column)
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_label)
	var cancel_button := Button.new()
	cancel_button.text = "Отмена · Esc"
	cancel_button.theme_type_variation = &"WorkshopToolButton"
	cancel_button.pressed.connect(_cancel)
	column.add_child(cancel_button)
	_plugin.add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _panel)
	_panel.hide()


func release() -> void:
	close()
	_plugin.remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _panel)
	_panel.queue_free()


func active() -> bool:
	return is_instance_valid(_scene) and is_instance_valid(_terrain)


func open(scene: Node, terrain: Node3D, objective_id: String, document: Dictionary) -> void:
	_scene = scene
	_terrain = terrain
	_objective_id = objective_id
	_document = document.duplicate(true)
	_label.text = "Место цели\nЩёлкните по земле"
	_panel.show()
	_plugin.update_overlays()


func close() -> void:
	_scene = null
	_terrain = null
	_objective_id = ""
	_document = {}
	_camera = null
	_cursor = Vector3.INF
	_panel.hide()
	_plugin.update_overlays()


func context_changed(scene: Node) -> void:
	if _panel.visible and scene != _scene: close()


func _cancel() -> void:
	var objective_id := _objective_id
	close()
	canceled.emit(objective_id)


func forward_input(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_cancel()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not (event is InputEventMouseMotion or event is InputEventMouseButton) or event.alt_pressed:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is InputEventMouseButton and (event.button_index != MOUSE_BUTTON_LEFT or not event.pressed):
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	_camera = camera
	_cursor = ObjectBrush.terrain_intersection(_terrain, camera.project_ray_origin(event.position),
		camera.project_ray_normal(event.position), camera.far)
	_plugin.update_overlays()
	if event is InputEventMouseMotion: return EditorPlugin.AFTER_GUI_INPUT_PASS
	if not _cursor.is_finite():
		_label.text = "Место цели\nЩёлкните по видимой земле"
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	var scene := _scene
	var position := _cursor
	var objective_id := _objective_id
	var document := _document
	close()
	placed.emit(scene, position, objective_id, document)
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func draw(overlay: Control) -> void:
	if not is_instance_valid(_camera) or not _cursor.is_finite() or _camera.is_position_behind(_cursor): return
	var point := _camera.unproject_position(_cursor)
	overlay.draw_arc(point, 13, 0.0, TAU, 32, CURSOR_COLOR, 2.0, true)
	overlay.draw_circle(point, 3, CURSOR_COLOR, true, -1.0, true)