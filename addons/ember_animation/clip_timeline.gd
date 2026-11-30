@tool
extends Control

signal seek_requested(time: float)

const EDGE := 12.0
const STEPS := [1.0, 2.0, 5.0, 10.0, 15.0, 30.0, 60.0, 120.0, 300.0, 600.0, 1800.0]
const LINE := Color("4b4a4f")
const MUTED := Color("aba8ae")
const ACCENT := Color("f3a45b")

var duration := 0.0
var playhead := 0.0
var frame_step := 1.0 / 30.0
var markers := PackedFloat32Array()


func _ready() -> void:
	custom_minimum_size.y = 41
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_default_cursor_shape = CURSOR_HSIZE
	tooltip_text = "Перетащи указатель времени. ← / → — на один кадр."


func set_clip(clip: Animation) -> void:
	duration = clip.length if clip != null else 0.0
	frame_step = clip.step if clip != null and clip.step > 0.0001 else 1.0 / 30.0
	markers.clear()
	if clip != null:
		for marker in clip.get_marker_names():
			markers.append(clip.get_marker_time(marker))
	queue_redraw()


func set_time(time: float) -> void:
	if not is_equal_approx(playhead, time):
		playhead = time
		queue_redraw()


func _x(time: float) -> float:
	return EDGE + (size.x - EDGE * 2.0) * clampf(time / duration, 0.0, 1.0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("1d1d21"))
	draw_line(Vector2(0, size.y - 1), Vector2(size.x, size.y - 1), LINE)
	if duration <= 0.0 or size.x <= EDGE * 2.0:
		return
	var target := duration / maxf(1.0, (size.x - EDGE * 2.0) / 76.0) / frame_step
	var stride := STEPS[-1] as float
	for candidate: float in STEPS:
		if candidate >= target:
			stride = candidate
			break
	var major := frame_step * maxf(stride, ceilf(target))
	var minor := major / (5.0 if stride >= 5.0 else maxf(1.0, stride))
	var font := get_theme_default_font()
	for i in mini(500, floori(duration / minor) + 1):
		var time := i * minor
		var x := _x(time)
		var labeled := is_equal_approx(time / major, roundf(time / major))
		draw_line(Vector2(x, size.y - 1), Vector2(x, size.y - (13.0 if labeled else 7.0)), LINE)
		if labeled and x < size.x - 34:
			draw_string(font, Vector2(x + 4, 17), "%.2f" % time, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, MUTED)
	for time in markers:
		var x := _x(time)
		draw_circle(Vector2(x, size.y - 9), 3.0, MUTED)
	var head := _x(playhead)
	draw_line(Vector2(head, 5), Vector2(head, size.y), ACCENT, 2.0, true)
	draw_colored_polygon(PackedVector2Array([Vector2(head - 5, 2), Vector2(head + 5, 2), Vector2(head, 9)]), ACCENT)


func _gui_input(event: InputEvent) -> void:
	if duration <= 0.0 or size.x <= EDGE * 2.0:
		return
	var drag: bool = event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if drag or click:
		var phase := clampf((event.position.x - EDGE) / (size.x - EDGE * 2.0), 0.0, 1.0)
		seek_requested.emit(phase * duration)
		accept_event()
