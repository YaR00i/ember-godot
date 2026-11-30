@tool
extends VBoxContainer
## Spatial authoring view of the ordinary mechanism document.

signal applied(circuit: Node3D, component_id: String)

const Plan := preload("res://addons/ember_import/ember_mechanism_link_plan.gd")
const Brush := preload("res://addons/ember_import/ember_voxel_object_brush.gd")
const Wires := preload("res://addons/ember_import/ember_mechanism_wire_tool.gd")
const COLOR := Color("fad482")
const LIVE := Color("98efb2")

var _scene: Node3D
var _actions: RefCounted
var _redraw: Callable
var _camera: Camera3D
var _bound: Dictionary
var _lights: Array[Node] = []
var _picked: Node3D
var _hover: Node3D
var _sources: Array[Dictionary] = []
var _target := {}
var _destination := Vector3.INF
var _preview := {}
var _preview_sources := {}
var _preview_state := {}
var _instruction: Label
var _preview_label: Label
var _options: HFlowContainer
var _settings: HFlowContainer
var _condition: OptionButton
var _count: SpinBox
var _buttons: HFlowContainer
var _apply: Button
var _try_signal: Button
var _back: Button
var _reset: Button


func setup(scene: Node3D, actions: RefCounted, redraw: Callable) -> void:
	_scene = scene
	_actions = actions
	_redraw = redraw
	_instruction = Label.new()
	_instruction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_instruction)
	_options = HFlowContainer.new()
	add_child(_options)
	_settings = HFlowContainer.new()
	add_child(_settings)
	var condition_label := Label.new()
	condition_label.text = "Условие"
	_settings.add_child(condition_label)
	_condition = OptionButton.new()
	_condition.tooltip_text = "Промежуточная логика между источниками и действием."
	for id in Plan.CONDITIONS:
		_condition.add_item(Plan.CONDITIONS[id])
		_condition.set_item_metadata(_condition.item_count - 1, id)
	_condition.item_selected.connect(_change_condition)
	_settings.add_child(_condition)
	_count = SpinBox.new()
	_count.min_value = 1
	_count.max_value = 999
	_count.value = 3
	_count.prefix = "Срабатываний"
	_count.value_changed.connect(func(_value: float): _refresh())
	_settings.add_child(_count)
	_buttons = HFlowContainer.new()
	add_child(_buttons)
	_try_signal = _button(_buttons, "Попробовать сигнал", _start_preview)
	_apply = _button(_buttons, "Применить", _apply_link)
	_back = _button(_buttons, "Сменить действие", _change_action)
	_reset = _button(_buttons, "Отмена", reset)
	_preview_label = Label.new()
	_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_preview_label)
	reset()


func reset() -> void:
	_sources.clear()
	_target.clear()
	_picked = null
	_hover = null
	_destination = Vector3.INF
	_condition.select(0)
	_bound = Plan.bindings(_scene) if is_instance_valid(_scene) else {}
	_lights = _scene.find_children("*", "Light3D", true, false) if is_instance_valid(_scene) else []
	_refresh()


func forward_input(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		reset()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not event is InputEventMouse or event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if not is_instance_valid(camera) or not camera.is_inside_tree():
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	_camera = camera
	if event is InputEventMouseMotion:
		if _target.is_empty(): _hover = _object_at(camera, event.position)
		_redraw.call()
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is not InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event.pressed:
		if _needs_destination():
			var map := _scene.get_node_or_null("Map") as EmberMapLoader
			var terrain: Node3D = map.authored_terrain3d if map != null else null
			var at := Vector3.INF
			if is_instance_valid(terrain):
				at = Brush.terrain_intersection(terrain, camera.project_ray_origin(event.position),
					camera.project_ray_normal(event.position), camera.far)
			if at.is_finite(): _set_destination(at)
			else: _instruction.text = "Щёлкни по земле Terrain3D или выбери Marker3D в дереве сцены."
		else:
			var object := _object_at(camera, event.position)
			if object != null: choose_object(object)
			else: return EditorPlugin.AFTER_GUI_INPUT_PASS
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func choose_tree_selection() -> void:
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	if nodes.size() != 1 or not nodes[0] is Node3D: return
	var object := nodes[0] as Node3D
	if _needs_destination():
		if object is Marker3D and _scene.is_ancestor_of(object): _set_destination(object.global_position)
	elif _target.is_empty():
		choose_object(object)


func choose_object(object: Node3D) -> void:
	if not _target.is_empty(): return
	var accepted := _pickable(object)
	if accepted == null:
		_instruction.text = "У этого объекта нет подходящего входа или выхода. Выбери другой объект."
		return
	if _sources.any(func(item): return item.object == accepted):
		_instruction.text = "Выбери другой объект."
		return
	_picked = accepted
	_refresh()
	var roles := Plan.options(_scene, _picked, _needs_source(), _bound)
	if roles.size() == 1 and _bound.has(_picked):
		if _needs_source(): _choose_role(roles[0])
		else:
			var ports := Plan.action_ports(roles[0], _sources[0], _mode())
			if ports.size() == 1: _choose_role(roles[0], ports[0])


func draw_overlay(overlay: Control) -> void:
	if not is_instance_valid(_camera) or not _camera.is_inside_tree(): return
	var live := _preview_output()
	var color := LIVE if live else COLOR
	var target: Node3D = _target.get("object", _picked if is_instance_valid(_picked) else _hover)
	var end := _screen_point(target)
	for source in _sources:
		var from := _screen_point(source.object)
		if not from.is_finite(): continue
		overlay.draw_circle(from, 7.0, color, false, 2.0, true)
	if end.is_finite():
		overlay.draw_circle(end, 7.0, color, false, 2.0, true)
		_draw_label(overlay, end + Vector2(11, -8), str(target.name), color)
		if _destination.is_finite() and not _camera.is_position_behind(_destination):
			var finish := _camera.unproject_position(_destination)
			overlay.draw_circle(finish, 5.0, color, false, 2.0, true)


func draft_wires() -> Array:
	var result := []
	if _sources.is_empty() or not visible: return result
	var target: Node3D = _target.get("object", _picked if is_instance_valid(_picked) else _hover)
	if not is_instance_valid(target): return result
	var ending := Wires.object_anchor(target)
	var junction := ending
	var source_anchors := []
	for source in _sources:
		if is_instance_valid(source.object) and source.object != target:
			source_anchors.append(Wires.object_anchor(source.object))
	if not _mode().is_empty() and not source_anchors.is_empty():
		var center := Vector3.ZERO
		for anchor in source_anchors: center += anchor.position
		junction = {"position": (center / source_anchors.size()).lerp(ending.position, 0.5) + Vector3.UP * 0.45}
		result.append({"id": "/draft_output", "anchors": [junction, Wires.endpoint(ending, junction.position)], "live": _preview_output()})
	for index in source_anchors.size():
		var start: Dictionary = source_anchors[index]
		var active := false
		if _preview.has("sources"):
			active = _preview_sources.get(_preview.sources[index], false)
		result.append({"id": "/draft_%d" % index,
			"anchors": [Wires.endpoint(start, junction.position), Wires.endpoint(junction, start.position)], "live": active})
	return result


func _draw_label(overlay: Control, at: Vector2, caption: String, color: Color) -> void:
	var font := overlay.get_theme_default_font()
	overlay.draw_string_outline(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, 3, Color("252329"))
	overlay.draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, color)


func _object_at(camera: Camera3D, pixel: Vector2) -> Node3D:
	var origin := camera.project_ray_origin(pixel)
	var direction := camera.project_ray_normal(pixel)
	var end := origin + direction * camera.far
	var nearest := origin.distance_squared_to(end)
	var result: Node3D
	for instance in RenderingServer.instances_cull_ray(origin, end, camera.get_world_3d().scenario):
		var mesh := instance_from_id(instance) as MeshInstance3D
		if not is_instance_valid(mesh) or not mesh.is_visible_in_tree() or not _scene.is_ancestor_of(mesh): continue
		if mesh.get_parent().has_meta(&"mechanism_wire_preview"): continue
		var hit := Brush.PlacementMath.mesh_surface_hit(mesh, origin, end)
		if hit.is_empty(): continue
		var distance := origin.distance_squared_to(hit.position)
		if distance < nearest:
			nearest = distance
			result = mesh
	for light in _lights:
		if not is_instance_valid(light) or light is DirectionalLight3D or camera.is_position_behind(light.global_position):
			continue
		if _needs_source() and not _bound.has(light): continue
		if light.owner != _scene and not _bound.has(light): continue
		var distance := origin.distance_squared_to(light.global_position)
		if distance <= nearest and camera.unproject_position(light.global_position).distance_squared_to(pixel) <= 144.0:
			nearest = distance
			result = light
	return _pickable(result) if is_instance_valid(result) else null


func _pickable(object: Node3D) -> Node3D:
	var candidate := object
	while is_instance_valid(candidate) and candidate != _scene:
		if _bound.has(candidate):
			return candidate if not Plan.options(_scene, candidate, _needs_source(), _bound).is_empty() else null
		candidate = candidate.get_parent() as Node3D
	candidate = object
	while is_instance_valid(candidate) and candidate != _scene:
		if Plan.Catalog.is_tray(candidate): return candidate
		if candidate is CollisionObject3D and candidate.owner == _scene: return candidate
		candidate = candidate.get_parent() as Node3D
	candidate = object
	while is_instance_valid(candidate) and candidate != _scene:
		if candidate is EmberMapLoader or candidate is Terrain3D: return null
		if candidate.owner == _scene and (candidate is VisualInstance3D or candidate is StaticBody3D or candidate is Area3D):
			return candidate
		candidate = candidate.get_parent() as Node3D
	return object if is_instance_valid(object) and object.owner == _scene else null


func _screen_point(object: Node3D) -> Vector2:
	if not is_instance_valid(object) or _camera.is_position_behind(object.global_position): return Vector2.INF
	return _camera.unproject_position(object.global_position)


func _mode() -> String:
	return str(_condition.get_selected_metadata())


func _needs_source() -> bool:
	return _sources.size() < (2 if _mode() in ["all", "any"] else 1)


func _needs_destination() -> bool:
	return _target.get("kind") == "drive" and not _bound.has(_target.object) and not _destination.is_finite()


func _set_destination(value: Vector3) -> void:
	_destination = value
	_refresh()


func _change_condition(_index: int) -> void:
	if _sources.size() > 1: _sources.resize(1)
	_picked = null
	_refresh()


func _choose_role(kind: String, port := 0) -> void:
	if not is_instance_valid(_picked): return
	var endpoint := {"object": _picked, "kind": kind, "port": port}
	if _needs_source(): _sources.append(endpoint)
	else: _target = endpoint
	_picked = null
	_refresh()


func _change_action() -> void:
	_picked = _target.object if is_instance_valid(_target.object) else null
	_target = {}
	_destination = Vector3.INF
	_refresh()


func _refresh() -> void:
	if _sources.any(func(source): return not is_instance_valid(source.object)) or (
		not _target.is_empty() and not is_instance_valid(_target.object)
	):
		reset()
		return
	_clear_options()
	_preview = {}
	_preview_state = {}
	_preview_sources.clear()
	_preview_label.text = ""
	_settings.visible = not _sources.is_empty() and _target.is_empty()
	_count.visible = _mode() == "counter"
	_buttons.visible = not _sources.is_empty() or is_instance_valid(_picked)
	_apply.hide()
	_try_signal.hide()
	_back.visible = not _target.is_empty()
	_reset.text = "Отмена"
	if is_instance_valid(_picked):
		var source := _needs_source()
		var roles := Plan.options(_scene, _picked, source, _bound)
		_instruction.text = "%s · %s" % [_picked.name, "Чего ждём от объекта?" if source else "Что должен сделать объект?"]
		for kind in roles:
			if source:
				var caption := Plan.Catalog.event_caption(kind)
				_button(_options, caption, _choose_role.bind(kind))
			else:
				for port in Plan.action_ports(kind, _sources[0], _mode()):
					_button(_options, Plan.Model.input_label(kind, port), _choose_role.bind(kind, port))
		if roles.is_empty(): _instruction.text = "Для «%s» нет подходящей роли. Выбери другой объект." % _picked.name
	elif _sources.is_empty():
		_instruction.text = "Щёлкни по источнику сигнала в 3D. Например, по рычагу или плите."
	elif _needs_source():
		_instruction.text = "%s · Выбери второй источник сигнала." % Plan.CONDITIONS[_mode()]
	elif _target.is_empty():
		_instruction.text = "%s · Выбери объект, который должен отреагировать." % _sources[0].object.name
	elif _needs_destination():
		_instruction.text = "Укажи конечную точку движения на земле или выбери Marker3D в дереве сцены."
	else:
		_preview = Plan.prepare(_scene, _sources, _target, _mode(), int(_count.value), _destination)
		if _preview.has("error"):
			_instruction.text = _preview.error
		else:
			var names := PackedStringArray()
			for source in _sources: names.append("%s · %s" % [source.object.name, Plan.Catalog.event_caption(source.kind)])
			var condition: String = Plan.CONDITIONS[_mode()]
			if _mode() == "counter": condition += " (%d)" % int(_count.value)
			_instruction.text = "%s%s → %s «%s»" % [
				" / ".join(names), " → " + condition if not _mode().is_empty() else "",
				Plan.Model.input_label(_target.kind, int(_target.port)), _target.object.name,
			]
			_apply.show()
			_try_signal.show()
	_redraw.call()


func _start_preview() -> void:
	_clear_options()
	for index in _sources.size():
		var on := CheckButton.new()
		on.text = str(_sources[index].object.name)
		_options.add_child(on)
		on.toggled.connect(_preview_signal.bind(index))
	_try_signal.hide()
	_preview_signal(false, 0)


func _preview_signal(on: bool, index: int) -> void:
	if not _preview.has("sources") or index >= _preview.sources.size(): return
	_preview_sources[_preview.sources[index]] = on
	_preview_state = Plan.Model.advance(_preview.document, _preview_sources,
		_preview_state.get("timers", {}), 0.0, _preview_state.get("latches", {}), _preview_state.get("counters", {}))
	var sending := _preview_output()
	_preview_label.text = "Сигнал к действию: %s." % ("есть" if sending else "выключен")
	if _mode() == "counter":
		var progress: Vector2i = _preview_state.counters.get(_preview.logic, Vector2i.ZERO)
		_preview_label.text += " Срабатываний: %d из %d." % [progress.x, int(_count.value)]
	_redraw.call()


func _preview_output() -> bool:
	var id: String = _preview.get("target", "")
	var port := int(_target.get("port", 0))
	var command: Variant = _preview_state.get("commands", {}).get(id)
	if command is Array: return bool(command[port])
	if command is bool and port == 0: return command
	if id.is_empty(): return false
	for link in _preview.document.links:
		if str(link.to) == id and int(link.port) == port:
			return bool(_preview_state.get("values", {}).get(str(link.from), false))
	return false


func _apply_link() -> void:
	var result: Dictionary = _actions.connect_mechanism_objects(_scene, _sources, _target, _mode(), int(_count.value), _destination)
	if result.has("error"):
		_instruction.text = result.error
		return
	reset()
	_instruction.text = "Связь создана. Выбери следующий источник или открой «Схема»."
	applied.emit(result.circuit, result.target)


func _clear_options() -> void:
	for child in _options.get_children():
		_options.remove_child(child)
		child.queue_free()


func _button(parent: Control, title: String, handler: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(handler)
	parent.add_child(button)
	return button
