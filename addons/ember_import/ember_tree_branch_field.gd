@tool
extends VBoxContainer

signal edits_changed(edits: Dictionary, revision: String)
signal branch_selected(key: String)

const Layout = preload("res://addons/ember_import/ember_tree_branch_layout.gd")
const Geometry = preload("res://scripts/ember_tree_surface_geometry.gd")

var branches := OptionButton.new()
var local_density := CheckButton.new()
var density := SpinBox.new()
var shift := SpinBox.new()
var reroll := Button.new()
var add_shoot := Button.new()
var remove_shoot := Button.new()
var reset := Button.new()
var _shoot_form := VBoxContainer.new()
var _shoot_controls := {}
var _revision := ""
var _topology := {}
var _edits := {}
var _orders := {}
var _added := 0
var _can_add := false


func _init() -> void:
	branches.fit_to_longest_item = false
	branches.clip_text = true
	branches.tooltip_text = "Выбери ветку в списке или щёлкни по ней в 3D."
	branches.item_selected.connect(func(_index: int):
		_sync()
		branch_selected.emit(selected_key())
	)
	add_child(branches)
	add_child(_shoot_form)
	_add_shoot_control("attachment", "Крепление вдоль ветви", "%")
	_add_shoot_control("yaw", "Поворот в плане", "°")
	_add_shoot_control("pitch", "Наклон", "°")
	_add_shoot_control("length_percent", "Длина", "%")
	_shoot_form.hide()

	var density_row := HBoxContainer.new()
	add_child(density_row)
	local_density.text = "Своя плотность"
	local_density.tooltip_text = "100% заполняет выбранный побег, 0% убирает с него листву."
	local_density.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	density_row.add_child(local_density)
	density.max_value = 100
	density.step = 5
	density.suffix = "%"
	density_row.add_child(density)
	local_density.toggled.connect(func(on: bool): _edit("density", 100 if on else null))
	density.value_changed.connect(func(value: float): _edit("density", int(value)))

	var shift_row := HBoxContainer.new()
	add_child(shift_row)
	var shift_label := Label.new()
	shift_label.text = "Сдвиг листвы"
	shift_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shift_row.add_child(shift_label)
	shift.min_value = -50
	shift.max_value = 50
	shift.step = 5
	shift.suffix = "%"
	shift.tooltip_text = "Минус — к основанию побега, плюс — к концу."
	shift_row.add_child(shift)
	shift.value_changed.connect(func(value: float): _edit("shift", int(value) if value != 0 else null))

	reroll.text = "Переразложить листву"
	reroll.pressed.connect(func(): _edit("variant", int(_current().get("variant", 0)) % 9999 + 1))
	add_child(reroll)
	var shoots := HBoxContainer.new()
	add_child(shoots)
	add_shoot.text = "+ Ответвление"
	add_shoot.tooltip_text = "Добавить боковой побег. До двух на ветвь, в пределах глубины и размера каркаса."
	add_shoot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_shoot.pressed.connect(func(): _edit("shoots", int(_current().get("shoots", 0)) + 1))
	shoots.add_child(add_shoot)
	remove_shoot.text = "−"
	remove_shoot.tooltip_text = "Убрать последнее добавленное ответвление."
	remove_shoot.pressed.connect(_remove_shoot)
	shoots.add_child(remove_shoot)
	reset.text = "Сбросить правки ветви"
	reset.pressed.connect(_reset_branch)
	add_child(reset)


func _add_shoot_control(key: String, title: String, suffix: String) -> void:
	var row := HBoxContainer.new()
	_shoot_form.add_child(row)
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var spin := SpinBox.new()
	var bounds: Vector2i = Layout.SHOOT_TRANSFORM_FIELDS[key]
	spin.min_value = bounds.x
	spin.max_value = bounds.y
	spin.suffix = suffix
	row.add_child(spin)
	spin.value_changed.connect(func(value: float):
		var default := int(Layout.transform_defaults(selected_key())[key])
		_edit(key, null if int(value) == default else int(value))
	)
	_shoot_controls[key] = spin


func selected_key() -> String:
	return str(branches.get_selected_metadata()) if branches.selected > 0 else ""


func select_key(key: String) -> bool:
	if not _orders.has(key):
		return false
	for index in range(1, branches.item_count):
		if branches.get_item_metadata(index) == key:
			if branches.selected != index:
				branches.select(index)
				branches.item_selected.emit(index)
			return true
	return false


func select_from_view(camera: Camera3D, pixel: Vector2, mesh: MeshInstance3D, source: EmberVoxelModelResource) -> bool:
	if source == null or source.tree_surface.is_empty() or mesh == null or not mesh.is_visible_in_tree():
		return false
	var data: Dictionary = source.tree_surface
	var shift := Vector3(data.pivot.x, 0, data.pivot.y)
	var density := float(data.settings.density)
	var frame := mesh.global_transform
	var camera_right := camera.global_basis.x.normalized() * frame.basis.x.length() / density
	var best_key := ""
	var best_gap := INF
	var best_depth := INF
	for line: Dictionary in data.structure.lines:
		var key := str(line.get("edit_key", line.branch_id))
		if not _orders.has(key) or (line.order == 0 and line.t1 < 0.85):
			continue
		var start: Vector3 = frame * ((line.start + shift) / density)
		var end: Vector3 = frame * ((line.finish + shift) / density)
		if camera.is_position_behind(start) or camera.is_position_behind(end):
			continue
		var a := camera.unproject_position(start)
		var b := camera.unproject_position(end)
		var direction := b - a
		var t := clampf((pixel - a).dot(direction) / maxf(direction.length_squared(), 0.001), 0.0, 1.0)
		var center := start.lerp(end, t)
		var radius := lerpf(float(line.r0), float(line.r1), t)
		var projected_radius := camera.unproject_position(center).distance_to(camera.unproject_position(center + camera_right * radius))
		var gap := maxf(0.0, pixel.distance_to(a.lerp(b, t)) - projected_radius)
		if gap > 7.0:
			continue
		var depth := -camera.to_local(center).z
		if gap < best_gap - 0.75 or (absf(gap - best_gap) <= 0.75 and depth < best_depth):
			best_key = key
			best_gap = gap
			best_depth = depth
	return select_key(best_key)


func configure(parameters: Dictionary, seed: int) -> void:
	var revision := Layout.revision(parameters, seed)
	var topology := Layout.topology_edits(parameters, seed)
	_edits = Layout.active_branch_edits(parameters, seed)
	if revision != _revision or topology != _topology:
		var selected := selected_key() if revision == _revision else ""
		_revision = revision
		_topology = topology
		branches.clear()
		branches.add_item("Выбери ветвь или побег")
		branches.select(0)
		_orders.clear()
		_added = 0
		var plan := Layout.plan(parameters, seed)
		var children := {}
		for branch: Dictionary in plan:
			if branch.order >= 0:
				if not children.has(branch.parent):
					children[branch.parent] = []
				children[branch.parent].append(branch)
			if branch.has("edit_key"):
				_added += 1
		_can_add = _added < Layout.shoot_capacity(plan, parameters)
		_add_items(children, -1, selected, int(parameters.get("oak_branch_form", 0)) in [2, 4] or int(parameters.tree_type) == 4)
	_sync()


func _add_items(children: Dictionary, parent: int, selected: String, show_leader: bool) -> void:
	for branch: Dictionary in children.get(parent, []):
		if branch.order == 0 and not show_leader:
			_add_items(children, branch.id, selected, show_leader)
			continue
		var key := str(branch.get("edit_key", branch.id))
		var label := "Верхушка ствола" if branch.order == 0 else ("Ветвь %s" if branch.order == 1 else "Побег %s") % key
		if branch.has("edit_key"):
			label = "Новый побег %s" % key
		branches.add_item("    ".repeat(int(branch.order)) + label)
		var index := branches.item_count - 1
		branches.set_item_metadata(index, key)
		_orders[key] = branch.order
		if key == selected:
			branches.select(index)
		_add_items(children, branch.id, selected, show_leader)


func _current() -> Dictionary:
	return _edits.get(selected_key(), {})


func _sync() -> void:
	var key := selected_key()
	var enabled := not key.is_empty()
	var values := _current()
	var count := int(values.get("shoots", 0))
	var order := int(_orders.get(key, 0))
	_shoot_form.visible = enabled and order >= 1
	if _shoot_form.visible:
		var defaults := Layout.transform_defaults(key)
		var limits := Layout.SHOOT_TRANSFORM_FIELDS if key.contains("/") else Layout.BRANCH_TRANSFORM_FIELDS
		for parameter in _shoot_controls:
			var control: SpinBox = _shoot_controls[parameter]
			control.get_parent().visible = limits.has(parameter)
			if not limits.has(parameter):
				continue
			var bounds: Vector2i = limits[parameter]
			control.set_block_signals(true)
			control.min_value = bounds.x
			control.max_value = bounds.y
			control.value = values.get(parameter, defaults[parameter])
			control.set_block_signals(false)
	local_density.disabled = not enabled
	local_density.set_pressed_no_signal(values.has("density"))
	density.editable = enabled and values.has("density")
	density.set_value_no_signal(values.get("density", 100))
	shift.editable = enabled
	shift.set_value_no_signal(values.get("shift", 0))
	reroll.disabled = not enabled
	add_shoot.disabled = not enabled or order < 1 or order >= 4 or count >= 2 or not _can_add
	remove_shoot.disabled = not enabled or count == 0
	reset.disabled = not enabled or values.is_empty()


func _edit(field: String, value: Variant) -> void:
	var key := selected_key()
	if key.is_empty():
		return
	var next := _edits.duplicate(true)
	var values := _current().duplicate()
	if value == null:
		values.erase(field)
	else:
		values[field] = value
	if field == "shoots" and int(_current().get("shoots", 0)) > int(value if value != null else 0):
		_erase_subtree(next, "%s/%d" % [key, int(_current().shoots)])
	if values.is_empty():
		next.erase(key)
	else:
		next[key] = values
	edits_changed.emit(next, _revision)


func _remove_shoot() -> void:
	var count := int(_current().get("shoots", 0))
	_edit("shoots", count - 1 if count > 1 else null)


func _reset_branch() -> void:
	var next := _edits.duplicate(true)
	_erase_subtree(next, selected_key())
	edits_changed.emit(next, _revision)


func _erase_subtree(edits: Dictionary, key: String) -> void:
	for entry in edits.keys():
		if entry == key or str(entry).begins_with(key + "/"):
			edits.erase(entry)


static func highlight(source: EmberVoxelModelResource, key: String) -> MeshInstance3D:
	if key.is_empty() or source == null or source.tree_surface.is_empty():
		return null
	var data: Dictionary = source.tree_surface
	for branch: Dictionary in Geometry.branches(data.structure):
		if str(branch.get("edit_key", branch.id)) != key:
			continue
		var offset := Vector3(data.pivot.x, 0, data.pivot.y)
		branch.radii = branch.radii.map(func(radius: float) -> float: return maxf(radius * 1.03, 0.18))
		var result := MeshInstance3D.new()
		result.name = "SelectedTreeBranch"
		result.mesh = Geometry.wood_mesh([branch], offset, float(data.settings.density), 6)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color("ffbd63")
		material.no_depth_test = true
		result.material_override = material
		result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return result
	return null
