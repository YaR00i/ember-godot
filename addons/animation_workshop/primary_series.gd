@tool
extends RefCounted
## Live input chain shared by the field player and the editor rehearsal.
const Runtime = preload("runtime.gd")
const DEFAULT_WINDOW := 0.35
const MAX_WINDOW := 2.0

var runtime: Runtime
var steps := PackedStringArray()
var next := 0
var queued := false
var elapsed := 0.0
var window_seconds := DEFAULT_WINDOW
var layer := {}
var _weapon := ""
var edge := {}
var _play_slot: Callable


static func edge_key(source: String, destination: String) -> String:
	return source + ">" + destination


func refresh_edge() -> void:
	edge = {}
	if layer.is_empty(): return
	layer.erase("hold_at")
	if next >= steps.size(): return
	var key := edge_key(steps[next - 1], steps[next])
	edge = runtime.primary_transitions.get(_weapon, {}).get(key, {})
	if waits_for_release() or (queued and not edge.is_empty()): layer.hold_at = transition_time()


func waits_for_release() -> bool:
	return edge.get("trigger", "press") == "release"


func transition_time() -> float:
	return layer.clip.length * clampf(edge.get("phase", 1.0), 0.0, 1.0)


func begin(rig: Runtime, slots: PackedStringArray, window: float, play_slot: Callable) -> bool:
	clear()
	if slots.is_empty(): return false
	runtime = rig
	_weapon = rig.equipped_visual
	steps = slots
	window_seconds = window
	_play_slot = play_slot
	return _play_next()


func is_empty() -> bool:
	return steps.is_empty()


func clear() -> void:
	if layer.has("hold_at"):
		layer.erase("hold_at")
		if is_instance_valid(runtime) and runtime.actions.has(layer): runtime.cancel(layer.id)
	edge = {}
	runtime = null
	steps = PackedStringArray()
	layer = {}
	next = 0
	queued = false
	elapsed = 0.0
	_play_slot = Callable()


func press() -> bool:
	return _request(false)


func release() -> bool:
	return _request(true)


func _request(released: bool) -> bool:
	if next >= steps.size() or released != waits_for_release(): return false
	if runtime.actions.has(layer) and (edge.is_empty() or layer.seconds + 0.000001 < transition_time()):
		queued = true
		if not edge.is_empty(): layer.hold_at = transition_time()
		return true
	return _play_next()


func _play_next() -> bool:
	var previous := layer if not edge.is_empty() and runtime.actions.has(layer) else {}
	var blend := float(edge.get("blend", -1.0))
	if not _play_slot.call(runtime, StringName(steps[next]), previous, blend):
		clear()
		return false
	next += 1
	layer = runtime.actions.back()
	queued = false
	refresh_edge()
	elapsed = 0.0
	return true


func advance(dt: float) -> void:
	if is_empty(): return
	if not is_instance_valid(runtime) or runtime.equipped_visual != _weapon or runtime.active_id != _weapon or layer.cancel >= 0.0:
		clear()
	elif runtime.actions.has(layer):
		if queued and not edge.is_empty() and layer.seconds + 0.000001 >= transition_time(): _play_next()
	elif not runtime.actions.is_empty() or next >= steps.size():
		clear()
	elif queued:
		_play_next()
	else:
		elapsed += dt
		if elapsed >= window_seconds: clear()
