extends SceneTree
## Native ActionPlan and 3D input probe with the published Ember character models.

const LabScene := preload("res://scenes/combat_lab.tscn")
const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const World := preload("res://scripts/prototypes/ember_combat_grid_3d_world.gd")
const MiraVisual := preload("res://scripts/ember_hoshi_visual.gd")
const Boar := preload("res://content/combat/units/shore_boar.tres")
const Kai := preload("res://content/combat/units/protagonist.tres")
const Fox := preload("res://content/combat/units/lake_forest_fox.tres")
const ORIGIN := Vector2i(1, 2)
const ALLY := Vector2i(0, 4)
const BOAR_ID := "shore_boar"

var _hud: Control
var _world: World
var _camera: Camera3D
var _template: Dictionary
var _hero_models: Dictionary = {}
var _errors: Array[String] = []
var _output := "user://ember-tests/combat-spatial-preview"


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(2560, 1440)
	DirAccess.make_dir_recursive_absolute(_output)
	var lab := LabScene.instantiate()
	_world = lab.get_node("Arena")
	_camera = _world.get_node("CameraRig/CombatCamera3D")
	_hud = lab.get_node("CombatHUDLayer/CombatHUD")
	_hud.request_fullscreen = false
	root.add_child(lab)
	current_scene = lab
	await process_frame
	_add_gameplay_models(lab)
	_template = Grid.initial_state()
	_template.grid.focus = {}
	for tile: Dictionary in _template.grid.cells.values():
		tile.merge({"blocked": false, "elevation": 0, "tags": []}, true)
	var mira: Dictionary = _template.units.mira
	mira.actions = ["strike", "douse", "mira_mend", "defend"]
	mira.nextAt = 0.0
	var ally := Kai.to_definition()
	ally.nextAt = 30.0
	ally.hp = 5
	ally.cell = ALLY
	var boar := Boar.to_definition()
	boar.nextAt = 65.0
	_template.units = {"mira": mira, "protagonist": ally, BOAR_ID: boar}
	var cases := [
		{"label": "01-neighboring-strike", "action": "strike", "target": Vector2i(2, 3), "stop": ORIGIN},
		{"label": "02-diagonal-approach", "action": "strike", "target": Vector2i(3, 4), "stop": Vector2i(2, 3)},
		{"label": "03-blocked-corner", "action": "strike", "target": Vector2i(3, 2), "block": Vector2i(2, 2)},
		{"label": "04-ranged-in-place", "action": "douse", "target": Vector2i(4, 2), "stop": ORIGIN},
		{"label": "05-ranged-approach", "action": "douse", "target": Vector2i(6, 2), "stop": Vector2i(3, 2)},
		{"label": "06-heal-ally", "action": "mira_mend", "target": Vector2i(6, 2), "ally": true, "stop": ORIGIN},
		{"label": "07-no-approach", "action": "strike", "target": Vector2i(6, 2), "ok": false, "stop": ORIGIN},
		{"label": "08-manual-alternative", "action": "strike", "target": Vector2i(3, 4), "manual": Vector2i(3, 3), "stop": Vector2i(3, 3)},
	]
	for test: Dictionary in cases:
		await _scenario(test)
	await _play_staged_detour()
	await _overlapping_units()
	for error in _errors:
		printerr("SPATIAL_PREVIEW FAIL ", error)
	if _errors.is_empty():
		print("SPATIAL_PREVIEW PASS ", ProjectSettings.globalize_path(_output))
	quit(0 if _errors.is_empty() else 1)


func _add_gameplay_models(lab: Node3D) -> void:
	_world.external_actor_ids.assign(["mira", "protagonist", BOAR_ID])
	for hero_id in ["mira", "protagonist"]:
		var holder := Node3D.new()
		lab.add_child(holder)
		var visual := MiraVisual.new()
		holder.add_child(visual)
		var is_mira: bool = hero_id == "mira"
		var avatar := null if is_mira else MiraVisual.kai_avatar()
		if _check(visual.setup(holder, 1.0, null, is_mira, avatar, hero_id), "initialize published " + hero_id + " appearance"):
			_hero_models[hero_id] = holder
			_world.external_label_offsets[hero_id] = visual.height_m + 0.1
	var boar := Boar.field_profile.visual_scene.instantiate() as Node3D
	lab.add_child(boar)
	boar.scale *= Boar.field_profile.model_scale
	_hero_models[BOAR_ID] = boar
	_world.external_label_offsets[BOAR_ID] = 0.88
	process_frame.connect(_position_gameplay_models)


func _position_gameplay_models() -> void:
	var roots: Dictionary = _world.get("_unit_roots")
	for id in _hero_models:
		var model := _hero_models[id] as Node3D
		var actor := roots.get(id) as Node3D
		model.visible = is_instance_valid(actor)
		if model.visible:
			model.global_position = actor.to_global(Vector3.DOWN * 0.36)


func _reset(enemy_cell: Vector2i, block: Vector2i = Combat.INVALID_CELL) -> void:
	var state := _template.duplicate(true)
	state.units.mira.cell = ORIGIN
	state.units.mira.moveRange = 3
	state.units[BOAR_ID].cell = enemy_cell
	if Grid.is_inside(state, block):
		state.grid.cells[Grid.cell_key(block)].blocked = true
	_hud._clear_selected_action_state()
	_hud._manual_move_selected = false
	_hud._pending_actor_id = ""
	_hud._state = state
	_hud._refresh()
	await create_timer(0.55).timeout


func _scenario(test: Dictionary) -> void:
	await _reset(test.target, test.get("block", Combat.INVALID_CELL))
	var target_id := "protagonist" if test.get("ally", false) else BOAR_ID
	if test.has("manual"):
		_hud._toggle_move_mode()
		_world.choose_cell_at(_world.screen_position_for_cell(test.manual))
		await create_timer(0.85).timeout
	var before: Dictionary = _hud.state_snapshot()
	_hud._select_action(test.action)
	await process_frame
	var roots: Dictionary = _world.get("_unit_roots")
	var actor := roots[target_id] as Node3D
	var nameplate := actor.get_node("TargetName") as Label3D
	var screen := _camera.unproject_position(nameplate.global_position)
	_world.hover_cell_at(screen)
	var plan: Dictionary = _hud.get("_action_plan")
	var expected_ok: bool = test.get("ok", true)
	_check(plan.get("occupantId") == target_id, "%s nameplate pick identifies %s" % [test.label, target_id])
	var path: Array = plan.get("movementPath", [])
	var expected_stop: bool = plan.get("destination") == test.stop if test.has("stop") else path.size() == 4 and test.block not in path
	_check(plan.get("ok") == expected_ok and expected_stop, "%s route and legality %s" % [test.label, path])
	_check(_hud.state_snapshot() == before, "%s hover leaves state intact" % test.label)
	var markers := _world.find_child("CombatActionMarkers", true, false)
	_check(markers != null and markers.get_child_count() > 0, "%s visible target marker" % test.label)
	print("SPATIAL_PREVIEW ", test.label, " ", plan.get("movementPath"), " cost=", plan.get("movementCost"), " reason=", plan.get("reason"))
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(_output.path_join(test.label + ".png")) == OK, "capture " + test.label)
	if test.label.begins_with("02"):
		_world.choose_cell_at(screen)
		await create_timer(0.8).timeout
		var after: Dictionary = _hud.state_snapshot()
		_check(after.units.mira.cell == test.stop and after.turn == before.turn + 1, "model click committed the previewed diagonal strike once")
	elif test.get("ally", false):
		var timeline := _hud.find_child("CombatTimeline", true, false)
		for entry: Button in timeline.get_children():
			if "Кай" in entry.text:
				entry.mouse_entered.emit()
				_check(_hud.get("_action_plan").get("occupantId") == target_id, "timeline hover reuses exact ally target")
				entry.pressed.emit()
				break
		_check(_hud.state_snapshot().units.protagonist.hp > before.units.protagonist.hp, "timeline click casts real healing")
	elif not expected_ok:
		_world.choose_cell_at(screen)
		_check(_hud.state_snapshot() == before, "rejected target click leaves state intact")
	else:
		_hud._cancel_radial_targeting()
		_check(_hud.state_snapshot() == before, "cancel leaves state intact")


func _play_staged_detour() -> void:
	var blocker := Vector2i(2, 2)
	var goal := Vector2i(2, 3)
	await _reset(Vector2i(6, 2), blocker)
	var state: Dictionary = _hud.state_snapshot()
	var plan := Grid.action_plan(state, "__move", goal)
	_check(plan.movementPath == [ORIGIN, Vector2i(1, 3), goal], "manual movement goes around the blocked flank")
	_hud._toggle_move_mode()
	_world.hover_cell_at(_world.screen_position_for_cell(goal))
	_world.choose_cell_at(_world.screen_position_for_cell(goal))
	var corner: Vector3 = _world.call("_world_position", Vector2i(1, 3), World.UNIT_Y_OFFSET)
	var origin: Vector3 = _world.call("_world_position", ORIGIN, World.UNIT_Y_OFFSET)
	var stop: Vector3 = _world.call("_world_position", goal, World.UNIT_Y_OFFSET)
	await create_timer(0.20).timeout
	var projected := _world.get("_action_ghost") as Node3D
	_check(is_instance_valid(projected) and projected.position.distance_to(stop) < 0.02
		and _world._presentation_root("mira").position.distance_to(origin) < 0.02
		and _hud.state_snapshot() == state, "staging shows a ghost without moving the real actor")
	_hud._select_action("defend")
	if _hud.state_snapshot().turn == state.turn:
		_hud._confirm_action()
	var reached_corner := false
	var max_error := 0.0
	var last_position := origin
	for frame in 48:
		await physics_frame
		var roots: Dictionary = _world.get("_unit_roots")
		var actor := roots.get("mira") as Node3D
		if not is_instance_valid(actor):
			continue
		var position := Vector3(actor.position.x, origin.y, actor.position.z)
		last_position = position
		reached_corner = reached_corner or position.distance_to(corner) < 0.19
		var first := Geometry3D.get_closest_point_to_segment(position, origin, corner)
		var second := Geometry3D.get_closest_point_to_segment(position, corner, stop)
		max_error = maxf(max_error, minf(position.distance_to(first), position.distance_to(second)))
	print("SPATIAL_PREVIEW staged detour path error=", max_error)
	_check(reached_corner and max_error <= 0.03 and last_position.distance_to(stop) < 0.02, "confirmed movement follows both physical segments")
	_check(_hud.state_snapshot().turn == state.turn + 1 and _world._action_ghost == null,
		"the route commits with the action and dismisses the projection")


func _overlapping_units() -> void:
	var fox := Fox.to_definition()
	fox.cell = Vector2i(3, 2)
	fox.nextAt = 50.0
	_template.units[fox.id] = fox
	_world.unit_visual_scenes[fox.id] = Fox.field_profile.visual_scene
	await _reset(Vector2i(3, 3))
	var rig := _world.get_node("CameraRig") as Node3D
	rig.projection_mode = 0
	rig.yaw_degrees = 0.0
	rig.pitch_degrees = 16.0
	rig.apply_settings()
	_hud._select_action("strike")
	await create_timer(0.35).timeout
	var roots: Dictionary = _world.get("_unit_roots")
	var near := roots[BOAR_ID] as Node3D
	var far := roots[fox.id] as Node3D
	var near_screen := _screen_band(near)
	var far_screen := _screen_band(far)
	var top := maxf(near_screen.x, far_screen.x)
	var bottom := minf(near_screen.y, far_screen.y)
	_check(bottom > top, "native actor target bands overlap in the camera")
	var overlap := Vector2(_camera.unproject_position(near.global_position).x, (top + bottom) * 0.5)
	var picked := _world.target_at(overlap, true)
	_check(picked.unitId == BOAR_ID, "mouse chooses the foremost actor when the projected areas overlap")
	_world.hover_cell_at(overlap)
	_check(_hud.get("_action_plan").get("occupantId") == BOAR_ID, "overlap hover preserves exact target in ActionPlan")
	var queue := _hud.find_child("CombatTimeline", true, false)
	for badge: Button in queue.get_children():
		if Fox.display_name in badge.text:
			badge.focus_entered.emit()
			_check(_hud.get("_action_plan").get("occupantId") == fox.id, "keyboard focus in the queue reaches the covered target")
			return
	_check(false, "covered enemy is present in the queue")


func _screen_band(actor: Node3D) -> Vector2:
	var label := actor.get_node("TargetName") as Label3D
	var top := _camera.unproject_position(label.global_position).y
	var foot := _camera.unproject_position(actor.to_global(Vector3.DOWN * 0.25)).y
	return Vector2(minf(top, foot), maxf(top, foot))


func _check(ok: bool, label: String) -> bool:
	if not ok:
		_errors.append(label)
	return ok
