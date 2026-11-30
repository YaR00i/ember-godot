@tool
extends SubViewportContainer
## The combat arena inside an isolated viewport, driven by the draft probe.

signal cell_chosen(cell: Vector2i)

const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const ARENA_PATH := "res://scenes/combat/arenas/colored_crossing.tscn"
const MODELS := {
	"lake_forest_fox": "res://prefabs/creatures/forest_fox.tscn",
	"lake_armored_beetle": "res://prefabs/creatures/armored_beetle.tscn",
}

var _arena: EmberCombatGrid3DWorld
var _viewport: SubViewport
var _frame: Dictionary = {}


func _ready() -> void:
	name = "CombatDraftArena3D"
	stretch = true
	custom_minimum_size.y = 238
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tooltip_text = "Щелчок — выбрать клетку. ПКМ — повернуть камеру. Колесо — масштаб."
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	var scene := load(ARENA_PATH) as PackedScene
	_arena = scene.instantiate() as EmberCombatGrid3DWorld
	_arena.authoring_replay = true
	_arena.editor_preview_enabled = false
	_arena.battlefield = null
	for id in MODELS:
		_arena.unit_visual_scenes[id] = load(MODELS[id]) as PackedScene
	_viewport.add_child(_arena)
	_arena.cell_chosen.connect(func(cell: Vector2i, _unit: String): cell_chosen.emit(cell))


func show_frame(frame: Dictionary, animate: bool) -> void:
	if not is_visible_in_tree() or frame.is_empty() or _arena == null:
		return
	if animate and not _frame.is_empty() and not frame.result.is_empty():
		_arena.queue_action_animation(_frame.state, frame.result)
	elif not animate:
		_arena.configure({}, "", "", Combat.INVALID_CELL, false)
	var state: Dictionary = frame.state
	_arena.configure(state, "", "", Combat.INVALID_CELL, false, {
		"footprint": frame.zone, "movementCells": [], "castCells": [], "validTargetIds": [], "validTargetCells": [],
	})
	_frame = frame


func _gui_input(event: InputEvent) -> void:
	if _arena == null: return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _arena.choose_cell_at(event.position): accept_event()
	elif _arena.handle_camera_input(event):
		accept_event()
