extends Control
## Both scales render the same retained chart. Panning moves the ink canvas,
## and movement within an already drawn room only updates the party marker.

const Atlas := preload("res://scenes/ember_dungeon/dungeon_cartography.gd")
const Art := preload("res://scripts/ember_storybook_ui.gd")
const SPRIG := preload("res://assets/ui/compass/gold-leaf-sprig.png")

class ChartInk extends Node2D:
	var atlas: Atlas

	func _draw() -> void:
		var side_vectors := [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]
		var neighbours := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
		for cell in atlas.ink:
			var tint := Color("afc4bd") if atlas.ink[cell] == 2 else Color("dcceb2")
			draw_rect(Rect2(Vector2(cell), Vector2.ONE), tint)
		for cell in atlas.ink:
			var corner := Vector2(cell)
			for index in side_vectors.size():
				var side: Vector2 = side_vectors[index]
				if not atlas.ink.has(cell + neighbours[index]):
					draw_line(corner, corner + side, Color("7a6a55"), 0.095, true)
				corner += side
		for marker in atlas.markers:
			var center := Vector2(marker.cell) + Vector2(0.5, 0.5)
			var kind: StringName = marker.kind
			var ink_color := Color("815733") if kind in [&"locked", &"chest", &"opened"] else Color("385b63")
			draw_circle(center, 0.68, Color("fbf0d7"), true, -1.0, true)
			if kind in [&"chest", &"opened"]:
				draw_rect(Rect2(center - Vector2(0.4, 0.24), Vector2(0.8, 0.55)), ink_color, kind == &"chest", -1.0 if kind == &"chest" else 0.10)
				draw_line(center + Vector2(-0.4, -0.02), center + Vector2(0.4, -0.02), Color("d0a76e"), 0.09, true)
			elif kind in [&"entry", &"descent", &"exit"]:
				var zig := PackedVector2Array([Vector2(-0.44, 0.26), Vector2(-0.14, 0.26), Vector2(-0.14, 0.0),
					Vector2(0.15, 0.0), Vector2(0.15, -0.26), Vector2(0.45, -0.26)])
				for index in zig.size():
					zig[index] = center + zig[index] * (-1.0 if kind == &"descent" else 1.0)
				draw_polyline(zig, ink_color, 0.145, true)
			elif kind in [&"locked", &"door"]:
				draw_rect(Rect2(center - Vector2(0.24, 0.38), Vector2(0.48, 0.76)), ink_color, kind == &"locked", -1.0 if kind == &"locked" else 0.11)
			else:
				var glyph := PackedVector2Array([center + Vector2.UP * 0.46, center + Vector2.RIGHT * 0.38,
					center + Vector2.DOWN * 0.46, center + Vector2.LEFT * 0.38])
				draw_colored_polygon(glyph, ink_color)


var atlas: Atlas
var is_mini := false
var _ink: ChartInk
var _party_marker: Polygon2D
var _center := Vector2.ZERO
var _zoom := 7.0
var _bounds := Rect2()
var _dragging := false
var _stick := Vector2.ZERO
var _stick_device := -1


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE if is_mini else Control.MOUSE_FILTER_STOP
	_ink = ChartInk.new()
	_ink.atlas = atlas
	add_child(_ink)
	_party_marker = Polygon2D.new()
	_party_marker.polygon = PackedVector2Array([Vector2(0, -9), Vector2(6, 6), Vector2(0, 3), Vector2(-6, 6)])
	_party_marker.color = Color("246374")
	var outline := Line2D.new()
	outline.points = _party_marker.polygon
	outline.closed = true
	outline.width = 2.0
	outline.default_color = Color("fff4d8")
	outline.antialiased = true
	_party_marker.add_child(outline)
	add_child(_party_marker)
	atlas.chart_changed.connect(_refresh_chart)
	atlas.party_moved.connect(_update_pose)
	resized.connect(_update_pose)
	resized.connect(queue_redraw)
	visibility_changed.connect(_on_visibility_changed)
	set_process(false)
	_refresh_chart()
	center_on_party(true)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("f5e8ce"))
	var border := 4.0 if is_mini else 8.0
	draw_rect(Rect2(Vector2.ZERO, size).grow(-border), Color("b08e5b55"), false, 1.0)
	var spacing := 24 if is_mini else 43
	for x in range(spacing, int(size.x) - spacing, spacing):
		for y in range(spacing, int(size.y) - spacing, spacing):
			draw_rect(Rect2(Vector2(x, y), Vector2(1.4, 1.4)), Color("ab8c5c58"))
	if not is_mini:
		draw_texture_rect(SPRIG, Rect2(Vector2(12.0, size.y - 90.0), Vector2(102.0, 73.0)), false, Color(1.0, 0.9, 0.78, 0.35))
	var north := Vector2(size.x - (19.0 if is_mini else 36.0), 35.0 if is_mini else 51.0)
	var radius := 8.0 if is_mini else 17.0
	draw_arc(north, radius, 0.0, TAU, 28, Color("a98655a2"), 1.0, true)
	var font := get_theme_default_font()
	draw_string(font, north + Vector2(-4.0, -radius - 4.0), "С", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Art.MUTED)
	draw_colored_polygon(PackedVector2Array([north + Vector2.UP * radius * 0.85, north + Vector2(3.0, 4.0),
		north + Vector2.DOWN * 1.6, north + Vector2(-3.0, 4.0)]), Art.GOLD)


func _refresh_chart() -> void:
	if atlas.ink.is_empty():
		_bounds = Rect2(atlas.party, Vector2.ONE)
	else:
		_bounds = Rect2(Vector2(atlas.ink.keys()[0]), Vector2.ONE)
		for cell in atlas.ink:
			_bounds = _bounds.expand(Vector2(cell)).expand(Vector2(cell + Vector2i.ONE))
	_ink.queue_redraw()
	_update_pose()


func _update_pose() -> void:
	if is_mini:
		_center = atlas.party
	_ink.scale = Vector2.ONE * _zoom
	_ink.position = size * 0.5 - _center * _zoom
	_party_marker.position = _ink.position + atlas.party * _zoom
	_party_marker.rotation = Vector2.UP.angle_to(atlas.heading) if not atlas.heading.is_zero_approx() else 0.0


func center_on_party(reset_zoom := false) -> void:
	_center = atlas.party
	if reset_zoom and not is_mini:
		var span := _bounds.size.max(Vector2(33.0, 25.0))
		_zoom = clampf(minf(size.x * 0.90 / span.x, size.y * 0.88 / span.y), 5.0, 28.0)
	_update_pose()


func zoom_by(factor: float, anchor := Vector2.INF) -> void:
	var point := anchor if anchor.is_finite() else size * 0.5
	var offset := point - size * 0.5
	var at := _center + offset / _zoom
	_zoom = clampf(_zoom * factor, 2.6, 42.0)
	_pan_to(at - offset / _zoom)


func _pan_to(point: Vector2) -> void:
	var allowed := _bounds.grow(clampf(size.length() / (6.0 * _zoom), 2.0, 14.0))
	_center = point.clamp(allowed.position, allowed.end)
	_update_pose()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_stick = Vector2.ZERO
		_dragging = false
		set_process(false)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_by(1.19 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.19, event.position)
			accept_event()
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
			_dragging = event.pressed
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_pan_to(_center - event.relative / _zoom)
		accept_event()


func handle_navigation(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		if _stick_device != event.device:
			_stick_device = event.device
			_stick = Vector2.ZERO
		_stick[event.axis - JOY_AXIS_LEFT_X] = event.axis_value
		set_process(_stick.length_squared() > 0.0625)
		return true
	if event is InputEventKey and event.pressed:
		match event.physical_keycode if event.physical_keycode != 0 else event.keycode:
			KEY_HOME: center_on_party()
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: zoom_by(1.19)
			KEY_MINUS, KEY_KP_SUBTRACT: zoom_by(1.0 / 1.19)
			KEY_W, KEY_UP: _pan_to(_center + Vector2.UP * 24.0 / _zoom)
			KEY_S, KEY_DOWN: _pan_to(_center + Vector2.DOWN * 24.0 / _zoom)
			KEY_A, KEY_LEFT: _pan_to(_center + Vector2.LEFT * 24.0 / _zoom)
			KEY_D, KEY_RIGHT: _pan_to(_center + Vector2.RIGHT * 24.0 / _zoom)
			_: return false
		return true
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_Y: center_on_party()
			JOY_BUTTON_LEFT_SHOULDER: zoom_by(1.0 / 1.19)
			JOY_BUTTON_RIGHT_SHOULDER: zoom_by(1.19)
			JOY_BUTTON_DPAD_UP: _pan_to(_center + Vector2.UP * 24.0 / _zoom)
			JOY_BUTTON_DPAD_DOWN: _pan_to(_center + Vector2.DOWN * 24.0 / _zoom)
			JOY_BUTTON_DPAD_LEFT: _pan_to(_center + Vector2.LEFT * 24.0 / _zoom)
			JOY_BUTTON_DPAD_RIGHT: _pan_to(_center + Vector2.RIGHT * 24.0 / _zoom)
			_: return false
		return true
	return false


func _process(delta: float) -> void:
	var input := _stick.limit_length()
	var strength := maxf(0.0, input.length() - 0.25) / 0.75
	_pan_to(_center + input.normalized() * strength * 340.0 * delta / _zoom)
