@tool
extends AcceptDialog
## Rehearse draft slot assignments on an isolated copy of the catalog character.
const Series = preload("res://addons/animation_workshop/primary_series.gd")
const Runtime = preload("res://addons/animation_workshop/runtime.gd")

var world := Node3D.new()
var continue_window := SpinBox.new()
var automatic := CheckBox.new()
var status := Label.new()
var strike := Button.new()
var replay := Button.new()
var series := Series.new()
var rig: Skeleton3D
var motion: AnimationPlayer
var runtime: Runtime
var library: AnimationLibrary
var steps: PackedStringArray
var weapon: String
var initial: StringName
var drawing := false
var start_after_draw := false
var error := ""
var view_camera: Camera3D
signal transition_changed(key: String, settings: Dictionary)
var transitions := {}
var edge_row := HFlowContainer.new()
var edge_picker := OptionButton.new()
var point := HSlider.new()
var dragging_point := false
var point_time := Label.new()
var blend_time := SpinBox.new()
var trigger := OptionButton.new()


func build(camera: Camera3D, light: DirectionalLight3D) -> void:
	exclusive = true
	get_ok_button().text = "Закрыть"
	confirmed.connect(queue_free)
	canceled.connect(queue_free)
	var panel := VBoxContainer.new()
	add_child(panel)
	var surface := SubViewportContainer.new()
	surface.stretch = true
	surface.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(surface)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	surface.add_child(viewport)
	viewport.add_child(world)
	var environment := WorldEnvironment.new()
	environment.environment = camera.get_world_3d().environment
	world.add_child(environment)
	world.add_child(light.duplicate())
	view_camera = Camera3D.new()
	world.add_child(view_camera)
	view_camera.transform = camera.global_transform
	view_camera.fov = camera.fov
	surface.gui_input.connect(_viewport_input)
	var controls := HFlowContainer.new()
	panel.add_child(controls)
	replay.text = "С начала"
	replay.pressed.connect(_restart)
	controls.add_child(replay)
	automatic.text = "Вся серия"
	automatic.button_pressed = true
	automatic.tooltip_text = "Выключи, чтобы нажимать ЛКМ по модели или кнопку «Приём» в своём темпе."
	controls.add_child(automatic)
	strike.text = "Приём · ЛКМ"
	strike.button_down.connect(_press)
	strike.button_up.connect(_release)
	controls.add_child(strike)
	var label := Label.new()
	label.text = "Окно после удара"
	controls.add_child(label)
	continue_window.min_value = 0.0
	continue_window.max_value = Series.MAX_WINDOW
	continue_window.step = 0.01
	continue_window.suffix = "с"
	continue_window.tooltip_text = "Сколько времени после конца удара можно начать следующий. Чтобы попробовать своё время нажатия, выключи «Вся серия». Для игры нажми «Сохранить назначения» после просмотра."
	continue_window.value = Series.DEFAULT_WINDOW
	continue_window.value_changed.connect(func(value: float): series.window_seconds = value)
	controls.add_child(continue_window)
	panel.add_child(edge_row)
	edge_row.add_child(edge_picker)
	edge_picker.item_selected.connect(_show_edge)
	var point_label := Label.new()
	point_label.text = "Переход"
	edge_row.add_child(point_label)
	point.min_value = 0
	point.max_value = 100
	point.step = 0.1
	point.custom_minimum_size.x = 130
	point.tooltip_text = "Самый ранний момент перехода внутри первого клипа."
	edge_row.add_child(point)
	edge_row.add_child(point_time)
	point.drag_started.connect(func(): dragging_point = true)
	point.value_changed.connect(func(_v): _edit_edge(not dragging_point))
	point.drag_ended.connect(func(changed):
		dragging_point = false
		if changed: _edit_edge(true))
	var blend_label := Label.new()
	blend_label.text = "Смешивание"
	edge_row.add_child(blend_label)
	blend_time.max_value = 1.0
	blend_time.step = 0.01
	blend_time.suffix = "с"
	edge_row.add_child(blend_time)
	blend_time.value_changed.connect(func(_v): _edit_edge(true))
	trigger.add_item("Нажать ЛКМ")
	trigger.add_item("Отпустить ЛКМ")
	edge_row.add_child(trigger)
	trigger.item_selected.connect(func(_i): _edit_edge(true))
	panel.add_child(status)


func _edge_key(index: int) -> String:
	return Series.edge_key(steps[index], steps[index + 1])


func _show_edge(index: int) -> void:
	var settings: Dictionary = transitions.get(_edge_key(index), {})
	point.set_value_no_signal(float(settings.get("phase", 1.0)) * 100)
	var incoming := Runtime.Action.settings(library.get_animation(steps[index + 1]))
	blend_time.set_value_no_signal(settings.get("blend", incoming.get("fade_in", 0.15)))
	trigger.select(1 if settings.get("trigger") == "release" else 0)
	_update_point_label(index)


func _update_point_label(index: int) -> void:
	var clip := library.get_animation(steps[index])
	point_time.text = "%.2f / %.2f с" % [clip.length * point.value / 100, clip.length]
	point_time.tooltip_text = ""
	if clip.has_marker(&"impact"):
		point_time.tooltip_text = "Попадание · %.2f с" % clip.get_marker_time(&"impact")


func _edit_edge(commit: bool) -> void:
	var index := edge_picker.selected
	if index < 0: return
	var key := _edge_key(index)
	var settings := {"phase": point.value / 100, "blend": blend_time.value, "trigger": "release" if trigger.selected == 1 else "press"}
	transitions[key] = settings
	if not series.is_empty(): series.refresh_edge()
	_update_point_label(index)
	if commit: transition_changed.emit(key, settings)


func _viewport_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed: _press()
		else: _release()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		var pivot := Vector3.UP * 0.8
		view_camera.position = pivot + (view_camera.position - pivot).rotated(Vector3.UP, -event.relative.x * 0.012)
		view_camera.look_at(pivot)


func setup(parts: Dictionary, source: AnimationLibrary, idle: Animation, item: String, slots: PackedStringArray, starting: StringName) -> String:
	rig = parts.skeleton
	motion = parts.motion
	library = source
	steps = slots
	weapon = item
	initial = starting
	if steps.is_empty(): return "Выбери первый приём по ЛКМ."
	for id in steps:
		if not library.has_animation(id) or not Runtime.Action.primary_eligible(Runtime.Action.settings(library.get_animation(id)), weapon):
			return "Слот серии недоступен: " + id
	edge_row.visible = steps.size() > 1
	for i in range(steps.size() - 1):
		var from := Runtime.Action.settings(library.get_animation(steps[i]))
		var to := Runtime.Action.settings(library.get_animation(steps[i + 1]))
		edge_picker.add_item("%d → %d · %s → %s" % [i + 1, i + 2, from.title, to.title])
	if edge_row.visible: _show_edge(0)
	var base := idle.duplicate() as Animation
	base.loop_mode = Animation.LOOP_LINEAR
	motion.get_animation_library(&"").add_animation(&"series_idle", base)
	_restart()
	return error


func _restart() -> void:
	error = ""
	series.clear()
	if is_instance_valid(runtime):
		runtime.clear_items()
		runtime.free()
	rig.reset_bone_poses()
	motion.play(&"series_idle")
	motion.seek(0.0, true)
	runtime = Runtime.new()
	runtime.primary_transitions[weapon] = transitions
	rig.add_child(runtime)
	runtime.base_stance_source = func() -> Animation: return motion.get_animation(&"series_idle")
	error = runtime.configure(library, motion.get_parent(), initial)
	if error.is_empty():
		runtime.equipment_bound = true
		runtime.equipped_visual = weapon
		if not weapon.is_empty():
			var draw := runtime.item_action(weapon, "equip")
			error = "Для этого оружия не назначено доставание." if draw.is_empty() else runtime.play(draw)
	drawing = error.is_empty() and not weapon.is_empty()
	start_after_draw = true
	_update_status()


func _play_slot(rt: Runtime, slot: StringName, previous: Dictionary, blend: float) -> bool:
	error = rt.play(slot, previous, blend)
	return error.is_empty()


func _press() -> void:
	if not error.is_empty() or drawing or not is_instance_valid(runtime): return
	series.advance(0.0)
	start_after_draw = false
	if series.is_empty():
		series.begin(runtime, steps, continue_window.value, _play_slot)
	else:
		series.press()
	_update_status()


func _release() -> void:
	if not series.is_empty() and series.waits_for_release():
		series.release()
		_update_status()


func _process(dt: float) -> void:
	if not visible or not is_instance_valid(runtime) or not error.is_empty(): return
	if drawing and runtime.actions.is_empty(): drawing = false
	if drawing: return
	if start_after_draw and automatic.button_pressed:
		_press()
	elif automatic.button_pressed and not series.is_empty() and series.next < steps.size():
		if series.waits_for_release(): series.release()
		else: series.press()
	series.advance(dt)
	_update_status()


func _update_status() -> void:
	strike.disabled = drawing or not error.is_empty()
	if not error.is_empty(): status.text = error
	elif drawing: status.text = "Доставание"
	elif series.is_empty(): status.text = "Стойка"
	elif series.waits_for_release() and not series.queued and series.layer.seconds + 0.000001 >= series.transition_time():
		status.text = "%s · отпусти ЛКМ" % series.layer.data.title
	elif runtime.actions.has(series.layer):
		status.text = "Приём %d из %d · %s · %.2f с" % [series.next, steps.size(), series.layer.data.title, series.layer.seconds]
	else:
		status.text = "Стойка · до конца окна %.2f с" % maxf(0.0, continue_window.value - series.elapsed)
