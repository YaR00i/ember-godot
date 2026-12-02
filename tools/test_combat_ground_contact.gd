extends "res://tools/test_dungeon_live_encounter.gd"

const Stock := preload("res://addons/animation_workshop/stock_locomotion.gd")
var _rig: Skeleton3D
var _soles: Dictionary
var _last_sole_points := PackedVector3Array()

func _run() -> void:
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	Dungeon.next_seed = 101
	change_scene_to_file(EmberMapTransition.scene_path(MAP_ID))
	await scene_changed
	var ok := await _case(101,"enemy")
	quit(0 if ok else 1)

func _sample_rendered_soles() -> void:
	_last_sole_points.clear()
	for bone: int in _soles:
		var transform := _rig.global_transform * _rig.get_bone_global_pose(bone)
		for point: Array in _soles[bone].values():
			_last_sole_points.append(transform * point[1])


func _feet() -> float:
	var lowest := INF
	var space := _player.get_world_3d().direct_space_state
	for at in _last_sole_points:
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.68,
			at - Vector3.UP * 0.70, 1, [_player.get_rid(), _boar.get_rid()])
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			lowest = minf(lowest, at.y - float(hit.position.y))
	return lowest


func _sample_phase(stage: String, frames: int) -> bool:
	var heights: Array[float] = []
	for frame in frames:
		await physics_frame
		var distance := _feet()
		if is_finite(distance):
			heights.append(distance)
	print("A_FEET stage=", stage, " min=", heights.min(), " max=", heights.max(), " samples=", heights.size())
	return _check(heights.size() == frames and heights.min() >= -0.035, "Mira sole clearance during " + stage)


func _retry_and_restart(hud: Node, _seed: int) -> bool:
	var mira := _player._hoshi_visual
	_rig = mira.skeleton
	var published := mira.avatar.get_meta("act_preview_visual", null) as Node3D
	if published != null and published.get_meta("ember_replace_parts",mira._act_parts).is_empty():
		var rigs: Array = published.find_children("*","Skeleton3D",true,false)
		if rigs.size() == 1: _rig = rigs[0]
	_soles = Stock.sole_points(mira.avatar,_rig)
	if not _check(not _soles.is_empty(),"Mira visible skin supplies foot sole extrema"): return false
	_rig.skeleton_updated.connect(_sample_rendered_soles)
	if not await _sample_phase("idle", 62):
		return false
	var root_ground := _player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		_player.global_position+Vector3.UP*0.6,_player.global_position-Vector3.UP*0.6,1,[_player.get_rid(),_boar.get_rid()]))
	print("A_ROOT actor_y=", _player.global_position.y, " physical_floor=", root_ground.get("position"), " clip=", mira.motion.current_animation)
	if not await _check_step_support():
		return false
	var state: Dictionary = hud.state_snapshot()
	state.units[ENEMY].merge({"cell":Vector2i(1,3),"nextAt":-10.0,"moveRange":4},true)
	state.units.mira.merge({"cell":Vector2i(4,2),"nextAt":15.0},true)
	state.units[KAI].merge({"cell":Vector2i(4,4),"nextAt":20.0},true)
	hud._state = state
	hud._pending_actor_id = ""
	hud._refresh()
	await create_timer(0.55).timeout
	var result := Grid.command_preview(state, "enemy_strike", "mira", Vector2i(3, 2))
	if not _check(result.get("ok",false) and result.get("movementPath", []).size()>2,"boar uses a resolved route"):
		print(result.get("error",""))
		return false
	hud._current_preview = result
	hud._confirm_action()
	var boar_rig := _boar._model.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	var head := boar_rig.find_bone("Mouth")
	var tail := boar_rig.find_bone("Tail")
	var previous := _boar.global_position
	var dots: Array[float] = []
	var clips := {}
	while hud._action_presenting():
		await process_frame
		var delta := _flat(_boar.global_position-previous)
		previous = _boar.global_position
		if delta.length() < 0.012 or _boar._motion.current_animation != _boar._clips.walk:
			continue
		var ahead := _flat(boar_rig.global_basis*(boar_rig.get_bone_global_pose(head).origin-boar_rig.get_bone_global_pose(tail).origin)).normalized()
		dots.append(ahead.dot(delta.normalized()))
		clips[_boar._motion.current_animation]=_boar._motion.speed_scale
	print("A_BOAR path=",result.movementPath, " visible_dot=",dots.min(),"/",dots.max()," samples=",dots.size()," clips=",clips,
		" model_yaw=",_boar._model.rotation_degrees.y," pivot_yaw=",_boar._visual.rotation_degrees.y)
	if not _check(not dots.is_empty() and dots.min() > 0.85,
			"the boar's visible mouth leads the body on the resolved route"):
		return false
	return await _mira_route_and_return(hud)


func _check_step_support() -> bool:
	var pad := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.19, 0.12, 0.27)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	pad.add_child(collider)
	var mesh := BoxMesh.new()
	mesh.size = shape.size
	var visible_pad := MeshInstance3D.new()
	visible_pad.mesh = mesh
	pad.add_child(visible_pad)
	_dungeon.add_child(pad)
	var low := _last_sole_points[0]
	pad.global_position = Vector3(low.x, _player.global_position.y + shape.size.y * 0.5, low.z)
	await physics_frame
	await physics_frame
	var clear := await _sample_phase("physical step", 34)
	pad.queue_free()
	await physics_frame
	return clear


func _mira_route_and_return(hud: Node) -> bool:
	var state: Dictionary = hud.state_snapshot()
	state.units.mira.merge({"cell": Vector2i(0, 3), "nextAt": -12.0, "moveRange": 4}, true)
	state.units[ENEMY].merge({"cell": Vector2i(4, 1), "nextAt": 200.0, "hp": 1}, true)
	state.units[KAI].merge({"cell": Vector2i(0, 4), "nextAt": 150.0}, true)
	var strike := {}
	for seed in range(1, 120):
		state.rngSeed = seed
		strike = Grid.command_preview(state, "mira_water_shot", ENEMY, Vector2i(2, 2))
		if strike.get("ok", false) and int(strike.get("damage", {}).get(ENEMY, 0)) > 0:
			break
	if not _check(strike.get("movementPath", []).size() >= 3 and int(strike.get("damage", {}).get(ENEMY, 0)) > 0,
			"Mira resolves a staged straight and diagonal route plus a staff attack"):
		return false
	hud._state = state
	hud._pending_actor_id = ""
	hud._refresh()
	await create_timer(0.55).timeout
	hud._current_preview = strike
	hud._confirm_action()
	var clearances: Array[float] = []
	while hud._action_presenting():
		await physics_frame
		var clearance := _feet()
		if is_finite(clearance):
			clearances.append(clearance)
	print("A_FEET stage=route and cast min=", clearances.min(), " samples=", clearances.size(), " path=", strike.movementPath)
	if not _check(not clearances.is_empty() and clearances.min() >= -0.035, "route, stop and cast preserve sole clearance"):
		return false
	if not await _win(hud, "enemy"):
		return false
	return _check(not _player._hoshi_visual._combat_pose_active and _player.can_process(),
		"Mira releases battle support on return to exploration")
