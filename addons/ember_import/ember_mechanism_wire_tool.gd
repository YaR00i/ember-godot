@tool
extends VBoxContainer
## Edits scene-local routes and owns their transient, depth-tested 3D meshes.

const Wire := preload("res://addons/ember_import/ember_mechanism_wire_geometry.gd")
const Brush := preload("res://addons/ember_import/ember_voxel_object_brush.gd")
const Model := preload("res://scripts/ember_mechanism_graph.gd")
const SYNC_INTERVAL := 0.08
const NO_WIRE := Color("#6a9eac")
const SELECTED := Color("#ffd085")
const SIGNAL := Color("#8fffc0")
const MISSING := Color("#eb857d")

var enabled := false:
	set(value):
		enabled = value
		set_process(value)
		if not is_instance_valid(_visuals): return
		if not value:
			cancel()
			_visuals.hide()
		else:
			_visuals.show()
			_sync()

var _scene: Node3D
var _actions: RefCounted
var _get_circuit: Callable
var _get_draft: Callable
var _signals: Callable
var _visuals: Node3D
var _meshes := {}
var _materials := {}
var _marker: SphereMesh
var _wire_controls: HFlowContainer
var _picker: OptionButton
var _begin: Button
var _edit_controls: HFlowContainer
var _grid: CheckButton
var _hint: Label
var _list := []
var _elapsed := 0.0
var _circuit: Node3D
var _route_link := {}
var _route: Array = []
var _point := -1
var _dragging := false
var _candidate := {}
var _selected_key := ""
var _terrain: Terrain3D
var _terrain_data: Terrain3DData
var _terrain_revision := 0


func setup(scene: Node3D, actions: RefCounted, get_circuit: Callable, get_draft: Callable, signals: Callable) -> void:
	_scene = scene
	_actions = actions
	_get_circuit = get_circuit
	_get_draft = get_draft
	_signals = signals
	_visuals = Node3D.new()
	_visuals.name = "EmberMechanismWirePreview"
	_visuals.set_meta(&"mechanism_wire_preview", true)
	scene.add_child(_visuals, false, Node.INTERNAL_MODE_BACK)
	_visuals.top_level = true
	_visuals.global_transform = Transform3D.IDENTITY
	_visuals.hide()
	_marker = SphereMesh.new()
	_marker.radius = 0.068
	_marker.height = 0.136
	_marker.radial_segments = 8
	_marker.rings = 4
	var row := HFlowContainer.new()
	add_child(row)
	_wire_controls = row
	row.hide()
	_picker = OptionButton.new()
	_picker.custom_minimum_size.x = 245.0
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.item_selected.connect(func(index: int):
		_selected_key = str(_picker.get_item_metadata(index))
		_picker.tooltip_text = _picker.get_item_text(index)
		_sync())
	row.add_child(_picker)
	_begin = _button(row, "Проложить провод", begin)
	_edit_controls = HFlowContainer.new()
	add_child(_edit_controls)
	_grid = CheckButton.new()
	_grid.text = "Сетка 0,25 м"
	_grid.toggle_mode = true
	_edit_controls.add_child(_grid)
	_button(_edit_controls, "Убрать точку", remove_point)
	_button(_edit_controls, "Сбросить маршрут", reset_route)
	_button(_edit_controls, "Применить", apply)
	_button(_edit_controls, "Отмена", cancel)
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_hint)
	cancel()
	set_process(false)


func _exit_tree() -> void:
	_connect_terrain(null)
	if is_instance_valid(_visuals) and _visuals.is_inside_tree(): _visuals.queue_free()


func editing() -> bool:
	return not _route_link.is_empty()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < SYNC_INTERVAL:
		return
	_elapsed = 0.0
	_sync()


func begin() -> void:
	if not enabled or not is_instance_valid(_circuit) or _picker.selected < 0:
		return
	for link in _circuit.links:
		if Wire.key(link) == _selected_key:
			_route_link = link.duplicate(true)
			break
	if _route_link.is_empty():
		return
	var routes: Dictionary = _circuit.get_meta(Wire.METADATA, {})
	_route = routes.get(_selected_key, []).duplicate(true)
	_edit_controls.show()
	_picker.disabled = true
	_begin.disabled = true
	_hint.text = "Поставь точки от источника к цели. Их можно перетащить. Enter — сохранить маршрут, Esc — отменить."
	_hint.show()
	_sync()


func cancel() -> void:
	_route_link = {}
	_route.clear()
	_candidate = {}
	_point = -1
	_dragging = false
	_edit_controls.hide()
	_picker.disabled = false
	_begin.disabled = _list.is_empty()
	_hint.text = ""
	_hint.hide()


func apply() -> void:
	if not editing():
		return
	if not _actions.set_mechanism_wire_route(_circuit, _route_link, _route):
		_hint.text = "Не удалось сохранить маршрут. Проверь опоры и выбранную связь."
		return
	cancel()


func remove_point() -> void:
	if _route.is_empty(): return
	var index := _point if _point >= 0 else _route.size() - 1
	_route.remove_at(index)
	_point = -1
	_candidate = {}
	_sync()


func reset_route() -> void:
	_route.clear()
	_point = -1
	_candidate = {}
	_sync()


func forward_input(camera: Camera3D, event: InputEvent) -> int:
	if not editing() or not is_instance_valid(camera) or not camera.is_inside_tree():
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE: cancel()
			KEY_ENTER, KEY_KP_ENTER: apply()
			KEY_DELETE, KEY_BACKSPACE: remove_point()
			_: return EditorPlugin.AFTER_GUI_INPUT_PASS
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not event is InputEventMouse or event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is InputEventMouseMotion:
		_candidate = _pick_anchor(camera, event.position)
		_sync()
		return EditorPlugin.AFTER_GUI_INPUT_STOP if _dragging else EditorPlugin.AFTER_GUI_INPUT_PASS
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event.pressed:
		_candidate = _pick_anchor(camera, event.position)
		_point = _point_at(camera, event.position, _candidate)
		_dragging = _point >= 0
		if _dragging: _candidate = {}
	else:
		if _dragging:
			if not _candidate.is_empty(): _route[_point] = _candidate
		elif not _candidate.is_empty() and _route.size() < Wire.MAX_POINTS:
			_route.append(_candidate)
			_point = _route.size() - 1
		_candidate = {}
		_dragging = false
	_sync()
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _pick_anchor(camera: Camera3D, pixel: Vector2) -> Dictionary:
	var origin := camera.project_ray_origin(pixel)
	var direction := camera.project_ray_normal(pixel)
	var reach := minf(camera.far, 300.0)
	var ground := Brush.terrain_intersection(_terrain, origin, direction, reach)
	var ground_hit: Dictionary = {}
	if ground.is_finite():
		reach = ground.distance_to(origin) + 0.005
		ground_hit = {"target": _terrain, "position": ground, "normal": _terrain.data.get_normal(ground)}
	var end := origin + direction * reach
	var best := ground_hit
	var nearest := reach * reach
	for id in RenderingServer.instances_cull_ray(origin, end, camera.get_world_3d().scenario):
		var mesh := instance_from_id(id) as MeshInstance3D
		if not is_instance_valid(mesh) or not mesh.is_visible_in_tree() or not _scene.is_ancestor_of(mesh) or mesh.owner == null:
			continue
		var hit := Brush.PlacementMath.mesh_surface_hit(mesh, origin, end)
		if hit.is_empty(): continue
		var distance := origin.distance_squared_to(hit.position)
		if distance < nearest:
			best = hit
			nearest = distance
	if best.is_empty():
		return {}
	var host: Node3D = best.target
	var position: Vector3 = best.position
	var normal: Vector3 = best.normal
	if not normal.is_finite() or normal.length_squared() < 0.5:
		normal = Vector3.UP
	if _grid.button_pressed:
		position = _snap(host, position, normal)
	return {"host": _circuit.get_path_to(host), "position": host.to_local(position),
		"normal": (host.global_basis.transposed() * normal).normalized()}


func _snap(host: Node3D, position: Vector3, normal: Vector3) -> Vector3:
	if host == _terrain:
		var snapped := Vector3(snappedf(position.x, 0.25), position.y, snappedf(position.z, 0.25))
		var height := _height(snapped)
		return Vector3(snapped.x, height, snapped.z) if is_finite(height) else position
	if not host is MeshInstance3D: return position
	var from := host.to_global(host.to_local(position).snapped(Vector3.ONE * 0.25))
	var hit := Brush.PlacementMath.mesh_surface_hit(host, from + normal * 0.25, from - normal * 0.25)
	return hit.get("position", position) if not hit.is_empty() and normal.dot(hit.normal) > 0.94 else position


func _point_at(camera: Camera3D, pixel: Vector2, support: Dictionary) -> int:
	var nearest := 13.0 * 13.0
	var index := -1
	var visible_anchor := _resolve(support) if not support.is_empty() else {}
	var origin := camera.project_ray_origin(pixel)
	for i in _route.size():
		var world := _resolve(_route[i])
		if world.is_empty() or camera.is_position_behind(world.position): continue
		if not visible_anchor.is_empty() and origin.distance_to(world.position) > origin.distance_to(visible_anchor.position) + 0.18:
			continue
		var distance := camera.unproject_position(world.position).distance_squared_to(pixel)
		if distance < nearest:
			index = i
			nearest = distance
	return index


func _resolve(point: Dictionary) -> Dictionary:
	var host := _circuit.get_node_or_null(point.host) as Node3D
	if not is_instance_valid(host) or not host.is_inside_tree() or is_zero_approx(host.global_basis.determinant()):
		return {}
	var position := host.to_global(point.position)
	var normal := (host.global_basis.inverse().transposed() * Vector3(point.normal)).normalized()
	var ground := host == _terrain
	if ground:
		var height := _height(position)
		if not is_finite(height): return {}
		position.y = height
		normal = Vector3.UP
	return {"position": position + normal * Wire.CLEARANCE, "normal": normal, "host": host, "terrain": ground}


func _sync() -> void:
	if not enabled or not is_instance_valid(_scene) or not _scene.is_inside_tree():
		return
	var map := _scene.get_node_or_null("Map") as EmberMapLoader
	_terrain = map.authored_terrain3d as Terrain3D if map != null else null
	_connect_terrain(_terrain.data if is_instance_valid(_terrain) else null)
	var selected := _get_circuit.call() as Node3D
	if selected != _circuit:
		_circuit = selected
		_selected_key = ""
		if editing():
			cancel()
	var keep := {}
	_draw_circuit(keep)
	for draft in _get_draft.call():
		var id: String = draft.id
		_show_path(id, draft.anchors, SIGNAL if draft.live else SELECTED, keep)
	for id in _meshes.keys():
		if keep.has(id): continue
		_meshes[id].queue_free()
		_meshes.erase(id)


func _draw_circuit(keep: Dictionary) -> void:
	var choices := []
	if not is_instance_valid(_circuit):
		_refresh_picker(choices)
		return
	var document: Dictionary = _circuit.snapshot()
	var routes: Dictionary = _circuit.get_meta(Wire.METADATA, {})
	var endpoints := _endpoints(document)
	var rows := {}
	for row in document.nodes: rows[row.id] = row
	var values: Dictionary = _signals.call(_circuit)
	for link in document.links:
		var id := Wire.key(link)
		var caption := "%s → %s · %s" % [rows[link.from].label, rows[link.to].label,
			Model.input_label(rows[link.to].kind, link.port)]
		if not endpoints.has(link.from) or not endpoints.has(link.to):
			continue
		choices.append([id, caption])
		var route: Array = routes.get(id, [])
		var draft := editing() and id == Wire.key(_route_link)
		if draft:
			route = _route.duplicate()
			if not _candidate.is_empty():
				if _dragging: route[_point] = _candidate
				elif route.size() < Wire.MAX_POINTS: route.append(_candidate)
		var anchors: Array[Dictionary] = []
		var missing := not Wire.valid_route(route)
		if not missing:
			for point in route:
				var anchor := _resolve(point)
				if anchor.is_empty():
					missing = true
					continue
				anchors.append(anchor)
		var first: Dictionary = endpoints[link.from]
		var last: Dictionary = endpoints[link.to]
		var out := endpoint(first, anchors.front().position if not anchors.is_empty() else last.position)
		var entrance := endpoint(last, anchors.back().position if not anchors.is_empty() else first.position)
		anchors.push_front(out)
		anchors.append(entrance)
		var color := SIGNAL if values.get(link.from, false) else SELECTED if id == _selected_key or draft else NO_WIRE
		if missing: color = MISSING
		_show_path(id, anchors, color, keep)
		if draft:
			for i in range(1, anchors.size() - 1):
				_show_marker(id + "/%d" % i, anchors[i].position, SELECTED if i - 1 == _point else NO_WIRE, keep)
	_refresh_picker(choices)
	if editing() and not choices.any(func(choice): return choice[0] == Wire.key(_route_link)):
		cancel()


func _endpoints(document: Dictionary) -> Dictionary:
	var result := {}
	for row in document.nodes:
		var target := _circuit.get_node_or_null(NodePath(row.target)) as Node3D if not str(row.target).is_empty() else null
		if is_instance_valid(target):
			result[row.id] = object_anchor(target)
		elif row.has("world_position"):
			result[row.id] = {"position": _circuit.to_global(row.world_position)}
	# Give an unplaced logic block a world position near its connected objects.
	var neighbours := {}
	for link in document.links:
		if not neighbours.has(link.from): neighbours[link.from] = []
		if not neighbours.has(link.to): neighbours[link.to] = []
		neighbours[link.from].append(link.to)
		neighbours[link.to].append(link.from)
	var pending: Array = document.nodes.filter(func(row: Dictionary):
		return not result.has(row.id) and str(row.kind) in Model.LOGIC_KINDS)
	while not pending.is_empty():
		var positioned := {}
		for row in pending:
			var center := Vector3.ZERO
			var count := 0
			for adjacent in neighbours.get(row.id, []):
				if not result.has(adjacent): continue
				center += result[adjacent].position
				count += 1
			if count > 0:
				positioned[row.id] = {"position": center / count + Vector3.UP * 0.45}
		if positioned.is_empty(): break
		pending = pending.filter(func(row: Dictionary): return not positioned.has(row.id))
		result.merge(positioned)
	return result


static func object_anchor(target: Node3D) -> Dictionary:
	var visual := target as MeshInstance3D
	if visual == null:
		for child in target.get_children():
			if child is MeshInstance3D and child.mesh != null and child.visible:
				visual = child
				break
	return {"position": visual.to_global(visual.get_aabb().get_center()) if is_instance_valid(visual) and visual.mesh != null else target.global_position,
		"visual": visual}


static func endpoint(anchor: Dictionary, toward: Vector3) -> Dictionary:
	var mesh := anchor.get("visual") as MeshInstance3D
	var center: Vector3 = anchor.position
	if not is_instance_valid(mesh) or mesh.mesh == null or center.is_equal_approx(toward):
		return {"position": center}
	var direction := center.direction_to(toward)
	var size := (mesh.global_basis.get_scale().abs() * mesh.get_aabb().size).length()
	var hit := Brush.PlacementMath.mesh_surface_hit(mesh, center + direction * (size + 0.1), center)
	if not hit.is_empty():
		return {"position": hit.position + hit.normal * Wire.CLEARANCE, "normal": hit.normal, "host": mesh}
	return {"position": center}


func _height(at: Vector3) -> float:
	return _terrain.data.get_surface_height(at) if is_instance_valid(_terrain) and _terrain.data != null else NAN


func _connect_terrain(data: Terrain3DData) -> void:
	if data == _terrain_data: return
	if is_instance_valid(_terrain_data):
		_terrain_data.height_maps_changed.disconnect(_terrain_height_changed)
		_terrain_data.maps_edited.disconnect(_terrain_region_edited)
	_terrain_data = data
	_terrain_revision += 1
	if is_instance_valid(data):
		data.height_maps_changed.connect(_terrain_height_changed)
		data.maps_edited.connect(_terrain_region_edited)


func _terrain_height_changed() -> void:
	_terrain_revision += 1


func _terrain_region_edited(_area: AABB) -> void:
	_terrain_height_changed()


func _refresh_picker(choices: Array) -> void:
	if choices == _list: return
	_list = choices
	_wire_controls.visible = not choices.is_empty()
	_picker.clear()
	var selected := -1
	for i in choices.size():
		_picker.add_item(choices[i][1])
		_picker.set_item_metadata(i, choices[i][0])
		if choices[i][0] == _selected_key: selected = i
	if choices.is_empty():
		_selected_key = ""
		_begin.disabled = true
		_picker.disabled = true
		return
	_picker.select(maxi(0, selected))
	_selected_key = _picker.get_selected_metadata()
	_picker.tooltip_text = _picker.get_item_text(_picker.selected)
	_begin.disabled = editing()
	_picker.disabled = editing()


func _show_path(id: String, anchors: Array, color: Color, keep: Dictionary) -> void:
	var visual := _visual(id, color, keep)
	var revision := _terrain_revision if anchors.any(func(anchor: Dictionary): return anchor.get("terrain", false)) else 0
	var signature := [anchors, revision]
	if visual.get_meta(&"wire_anchors", []) != signature:
		visual.mesh = Wire.mesh(Wire.sample(anchors, _height))
		visual.set_meta(&"wire_anchors", signature)


func _show_marker(id: String, position: Vector3, color: Color, keep: Dictionary) -> void:
	var visual := _visual(id, color, keep)
	visual.mesh = _marker
	visual.position = position


func _visual(id: String, color: Color, keep: Dictionary) -> MeshInstance3D:
	keep[id] = true
	if not _meshes.has(id):
		var instance := MeshInstance3D.new()
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visuals.add_child(instance, false, Node.INTERNAL_MODE_BACK)
		_meshes[id] = instance
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_color = color
		_materials[color] = material
	var visual: MeshInstance3D = _meshes[id]
	visual.material_override = _materials[color]
	return visual


func _button(row: HFlowContainer, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	row.add_child(button)
	return button
