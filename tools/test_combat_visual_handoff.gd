extends "res://tools/test_combat_exploration_resume.gd"
## Native live-dungeon proof of visual ownership, route facing and intent lifetime.

var _entry_angles := {}


func _opening() -> Node:
	var hud := await super._opening()
	if hud == null:
		return null
	var arena: Node3D = hud._external_3d_world
	var units: Dictionary = hud.state_snapshot().units
	for id in _host._world_actors:
		var visual := _visual(id)
		var origin: Vector2i = units[id].cell
		var target := origin
		var distance := INF
		for other: Dictionary in units.values():
			if other.team == units[id].team or not other.has("cell"):
				continue
			var candidate := origin.distance_squared_to(other.cell)
			if candidate < distance:
				target = other.cell
				distance = candidate
		var world_heading := arena.to_global(arena._world_position(target)) - arena.to_global(arena._world_position(origin))
		_entry_angles[id] = rad_to_deg(visual.combat_forward().angle_to(_flat(world_heading).normalized()))
	print("VISUAL_ENTRY ", _entry_angles)
	if not _check(_entry_angles.values().all(func(angle: float) -> bool: return angle < 5.0),
			"the live heroes and enemy face the actual opposing formation at entry"):
		return null
	return hud


func _visual(id: String) -> Node3D:
	var actor: Node3D = _host._world_actors[id]
	if actor is FieldEnemy: return actor
	if actor is EmberPlayer: return actor._hoshi_visual
	return actor.get_node("HeroVisual")


func _retry_and_restart(hud: Node, seed: int) -> bool:
	var arena: Node3D = hud._external_3d_world
	var mira := _visual(MIRA)
	var kai := _visual(KAI)
	var pose := _limb_pose(mira)
	var torso := _limb_pose(mira, true)
	var idle_delta := 0.0
	var torso_delta := 0.0
	for frame in 24:
		await process_frame
		idle_delta = maxf(idle_delta, _pose_delta(pose, _limb_pose(mira)))
		torso_delta = maxf(torso_delta, _pose_delta(torso, _limb_pose(mira, true)))
	print("VISUAL_IDLE legs_deg=", idle_delta, " torso_deg=", torso_delta, " clip=", mira.current_motion)
	if not _check(idle_delta > 0.25 and torso_delta > 0.25 and mira._gait_leg_ik.all(func(ik): return ik.influence == 0.0),
			"Mira's lower rig advances during combat idle with no exploration footholds"):
		return false
	var state: Dictionary = hud.state_snapshot()
	state.units[MIRA].merge({"cell": Vector2i(0, 2), "nextAt": -12.0}, true)
	state.units[KAI].merge({"cell": Vector2i(1, 3), "nextAt": 5.0}, true)
	state.units[ENEMY].merge({"cell": Vector2i(4, 2), "hp": 100, "maxHp": 100, "nextAt": 300.0}, true)
	var wet := Vector2i(0, 0)
	state.grid.cells[Grid.cell_key(wet)].tags = ["wet"]
	var warning := Vector2i(3, 1)
	state["charges"] = {ENEMY: {"origin": state.units[ENEMY].cell, "cells": [warning], "name": "Рывок кабана"}}
	hud._state = state
	hud._pending_actor_id = ""
	hud._refresh()
	await create_timer(0.55).timeout
	hud._select_action("mira_water_shot")
	hud._on_grid_cell_hovered(state.units[ENEMY].cell, ENEMY)
	print("VISUAL_HOVER dimensions=", state.grid.width, "×", state.grid.height, " path=",
		arena._preview.get("approachPath", []), " reason=", hud._action_plan.get("reason", ""))
	if not _check(arena._preview.get("approachPath", []).size() > 1, "Mira's real hover shows her route"):
		return false
	hud._on_grid_cell_chosen(state.units[ENEMY].cell, ENEMY)
	await _wait_for_combat_show(hud)
	var markers: Node = arena.find_child("CombatActionMarkers", true, false)
	if not _check(Combat.current_unit_id(hud.state_snapshot()) == KAI
			and arena._preview.get("approachPath", []).is_empty()
			and not is_instance_valid(arena.find_child("CombatApproachStopRing", true, false))
			and (markers == null or markers.get_child_count() == 0)
			and arena.find_child("CombatThreatLabels", true, false) != null
			and arena.find_child("WorldSurfaceStates", true, false) != null
			and "wet" in Grid.cell_definition(arena.projected_state(), wet).tags,
			"handoff to Kai clears Mira's path and retains the live warning and water"):
		return false
	var follower: Node3D = _host._world_actors[KAI]
	follower.rotation.y = PI / 2.0
	state = hud.state_snapshot()
	var begin: Vector2i = state.units[KAI].cell
	var path: Array = []
	var resolved := {}
	for stop: Vector2i in Grid.reachable_cells(state, KAI):
		var candidate: Array = Grid.movement_path(state, KAI, stop)
		if candidate.size() >= 3 and candidate[1] - begin != candidate[2] - candidate[1] and _has_diagonal(candidate):
			resolved = Grid.command_preview(state, "defend", KAI, stop)
			if resolved.get("ok", false):
				path = candidate
				break
	if not _check(not path.is_empty(), "the field offers a resolved path with a diagonal and a turn"):
		return false
	hud._current_preview = resolved
	hud._confirm_action()
	var previous := follower.global_position
	var angles: Array[float] = []
	var turn_angles: Array[float] = []
	var segments := {}
	var moving_context := false
	var initial := _limb_pose(kai)
	var leg_delta := 0.0
	while hud._action_presenting():
		await process_frame
		var displacement := _flat(follower.global_position - previous)
		if displacement.length() > 0.012:
			var heading := displacement.normalized()
			var angle := rad_to_deg(kai.combat_forward().angle_to(heading))
			segments[Vector2i(roundi(heading.x), roundi(heading.z))] = true
			if kai.animation_runtime.context in [&"walk", &"run"]:
				moving_context = true
				angles.append(angle)
			else:
				turn_angles.append(angle)
			leg_delta = maxf(leg_delta, _pose_delta(initial, _limb_pose(kai)))
		previous = follower.global_position
	print("VISUAL_ROUTE steps=", path, " travel_yaw_deg=", angles.max(), " corner_sample_yaw_deg=", turn_angles.max(), " segments=", segments.keys(),
		" leg_delta_deg=", leg_delta, " ACT_moving=", moving_context)
	if not _check(segments.size() >= 2 and not angles.is_empty() and angles.max() < 15.0
			and leg_delta > 5.0 and moving_context and kai.animation_runtime.context == &"stand",
			"Kai faces the live route including the turn, plays legs and returns ACT to stand"):
		return false
	if not await super._retry_and_restart(hud, seed):
		return false
	var facing_error := rad_to_deg(kai.combat_forward().angle_to(_flat(follower.global_basis.z).normalized()))
	print("VISUAL_EXIT follower_vs_model_deg=", facing_error)
	return _check(facing_error < 5.0 and not kai._combat_pose_active,
		"following direction is owned by exploration after the battle and Tab round trip")


func _has_diagonal(path: Array) -> bool:
	for step in range(1, path.size()):
		var delta: Vector2i = path[step] - path[step - 1]
		if delta.x != 0 and delta.y != 0:
			return true
	return false


func _limb_pose(visual: Node, torso := false) -> Array[Quaternion]:
	var result: Array[Quaternion] = []
	var rig: Skeleton3D = visual.skeleton
	for bone in rig.get_bone_count():
		var label := String(rig.get_bone_name(bone)).to_lower()
		if torso and ("chest" in label or "spine" in label):
			result.append(rig.get_bone_pose_rotation(bone))
		elif not torso and ("upperleg" in label or "lowerleg" in label or "thigh" in label or "calf" in label or "hips" in label):
			result.append(rig.get_bone_pose_rotation(bone))
	return result


func _pose_delta(before: Array[Quaternion], after: Array[Quaternion]) -> float:
	var maximum := 0.0
	for bone in before.size():
		maximum = maxf(maximum, before[bone].angle_to(after[bone]))
	return rad_to_deg(maximum)
