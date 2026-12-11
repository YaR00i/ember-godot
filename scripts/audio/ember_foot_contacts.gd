extends RefCounted
## Reads authored gait markers and the rendered pose, then resolves the physical support.

const FLOOR_MASK := 1
const VISUAL_FRESHNESS := 5
const CONTACT_RECOVERY_DELAY := 0.13
const Bridge := preload("res://addons/ember_import/ember_plot_construction.gd")
var terrain: Node3D
var water: Node
var audio: Node3D
var _actors: Dictionary = {}


func sample(actor: Node3D, rig: Node3D, hero: String, leader: bool, dt: float) -> Dictionary:
	var id := actor.get_instance_id()
	var feet := actor.global_position
	if not _actors.has(id) or _actors[id].hero != hero:
		_actors[id] = {"at": feet, "speed": 0.0, "direction": Vector3.ZERO, "clock": 0.0, "cycle": -1,
			"phase": 0.0, "clip": "", "distance": 0.0, "side": 1, "grounded": false, "air": 0.0,
			"last": [-2.0, -2.0], "planted": [false, false], "lifted": [false, false], "wet": false,
			"visual_contact": 0.0, "last_contact": -2.0, "hero": hero}
	var state: Dictionary = _actors[id]
	var change := feet - (state.at as Vector3)
	state.at = feet
	state.clock += dt
	var unit := float(actor.tile_size) if actor is EmberPlayer else float(actor.get_parent().tile_size)
	var speed := change.slide(Vector3.UP).length() / maxf(dt * unit, 0.001)
	if change.length() > 0.8 * unit or not actor.is_visible_in_tree() or speed > 12.0:
		state.distance = 0.0
		state.cycle = -1
		state.air = 0.0
		state.speed = 0.0
		return {}
	var moves := speed > 0.30
	var direction := change.slide(Vector3.UP).normalized() if moves else state.direction as Vector3
	var acceleration := (speed - float(state.speed)) / maxf(dt, 0.001)
	var turning := maxf(0.0, 1.0 - direction.dot(state.direction as Vector3)) if moves else 0.0
	state.speed = speed
	state.direction = direction
	var frame: Dictionary = rig.audio_contact_pose() if is_instance_valid(rig) and rig.visible and rig.has_method("audio_contact_pose") else {}
	var grounded: bool = actor.is_on_floor() or actor._step_active if actor is EmberPlayer else true
	var water_here := _water_at(feet)
	var wet: bool = water_here.get("wet", false) and (water_here.position as Vector3).y >= feet.y + unit * 0.035
	if wet and not state.wet and moves:
		audio.emit_event(_binding("water_enter"), {"position": water_here.position, "force": clampf(speed / 5.0, 0.25, 1.0), "emitter": hero})
	state.wet = wet
	if not grounded:
		state.air += dt
		state.distance = 0.0
		state.grounded = false
		return {"speed": speed, "acceleration": acceleration, "turn": turning, "direction": direction}
	if not state.grounded and float(state.air) > 0.18:
		var landed := _fallback_point(feet, direction, 0, unit, true)
		if not frame.is_empty(): landed = frame.feet[0]
		_emit(actor, landed, hero, 0, speed, "landing", "landing", true, leader, unit)
		state.last = [state.clock, state.clock]
	state.air = 0.0
	state.grounded = true
	if not moves:
		state.distance = 0.0
		state.cycle = -1
		state.visual_contact = state.clock
		return {"speed": speed, "acceleration": acceleration, "turn": turning, "direction": direction}
	if not frame.is_empty() and Engine.get_physics_frames() - int(frame.physics) < VISUAL_FRESHNESS:
		if state.cycle != int(frame.frame):
			_rendered(actor, frame, hero, speed, unit, leader, state)
			state.distance = 0.0
			state.visual_contact = state.clock
		return {"speed": speed, "acceleration": acceleration, "turn": turning, "direction": direction}
	# Recover only when the rendered gait is absent. Distance and a real floor
	# contact keep the recovery tied to movement across the current support.
	state.distance += change.slide(Vector3.UP).length()
	var has_rig := is_instance_valid(rig) and rig.visible
	var stride := lerpf(0.62, 1.10, smoothstep(0.7, 4.0, speed)) * unit
	var age: float = state.clock - state.visual_contact
	if float(state.distance) >= stride and (not has_rig or age >= CONTACT_RECOVERY_DELAY) \
			and float(state.clock) - float(state.last_contact) >= 0.16:
		state.distance = fmod(float(state.distance), stride)
		var side := 1 - int(state.side)
		var at := _fallback_point(feet, direction, side, unit, false)
		var source := "support_fallback" if has_rig else "capsule_fallback"
		_emit(actor, at, hero, side, speed, "run" if speed > 2.85 else "walk", source, false, leader, unit)
	return {"speed": speed, "acceleration": acceleration, "turn": turning, "direction": direction}


func _rendered(actor: Node3D, frame: Dictionary, hero: String, speed: float, unit: float, leader: bool, state: Dictionary) -> void:
	var phase: float = frame.phase
	var previous: float = state.phase
	var started: bool = state.cycle < 0
	var continuous: bool = state.clip == frame.clip and not started and int(frame.frame) <= int(state.cycle) + 2
	var travel := fposmod(phase - previous, 1.0)
	state.phase = phase
	state.clip = frame.clip
	state.cycle = frame.frame
	for side in 2:
		var marker: float = frame.contacts[side]
		var point: Vector3 = frame.feet[side]
		var velocity: Vector3 = frame.velocities[side]
		var min_interval := 0.16 if frame.gait == "run" else 0.23
		var clock: float = state.clock
		if marker >= 0.0:
			var release: float = frame.releases[side]
			if continuous and travel > 0.00001 and travel < 0.30 and _crossed(previous, release, travel):
				state.planted[side] = false
				_emit_release(point, hero, side, speed)
			var contact := continuous and travel > 0.00001 and travel < 0.30 and _crossed(previous, marker, travel)
			if not continuous:
				state.planted[side] = fposmod(phase - marker, 1.0) < fposmod(release - marker, 1.0)
				contact = started and fposmod(phase - marker, 1.0) < 0.12
			if contact and clock - float(state.last[side]) >= min_interval:
				state.planted[side] = true
				state.last[side] = clock
				var source := "marker" if bool(frame.markers[side]) else "gait_phase"
				_emit(actor, point, hero, side, speed, frame.gait, source, false, leader, unit)
		else:
			var height := point.y - actor.global_position.y
			if height > 0.18 * unit or velocity.y > 0.17 * unit:
				if state.planted[side]: _emit_release(point, hero, side, speed)
				state.planted[side] = false
				state.lifted[side] = true
			if state.lifted[side] and velocity.y <= 0.04 * unit and height < 0.20 * unit and clock - float(state.last[side]) >= min_interval:
				var ground := support(actor, point, unit)
				if not ground.is_empty() and point.y - (ground.position as Vector3).y <= 0.18 * unit:
					state.last[side] = clock
					state.planted[side] = true
					state.lifted[side] = false
					_emit(actor, point, hero, side, speed, frame.gait, "sole_support", false, leader, unit, ground)


func _crossed(previous: float, marker: float, travel: float) -> bool:
	var beat := fposmod(marker - previous, 1.0)
	return beat > 0.000001 and beat <= travel + 0.000001


func _fallback_point(feet: Vector3, direction: Vector3, side: int, unit: float, landing: bool) -> Vector3:
	var across := Vector3.UP.cross(direction).normalized()
	return feet + across * (0.12 if side == 0 else -0.12) * unit + direction * (0.10 if landing else 0.19) * unit


func _binding(id: String) -> String:
	return str(audio.bank.payload.bindings.get(id, ""))


func _emit_release(point: Vector3, hero: String, side: int, speed: float) -> void:
	audio.emit_event(_binding("foot_release"), {"position": point, "actor": hero, "emitter": hero,
		"foot": "left" if side == 0 else "right", "speed": speed, "kind": "release"})


func _emit(actor: Node3D, bone: Vector3, hero: String, side: int, speed: float, gait: String, method: String,
		landing: bool, leader: bool, unit: float, known := {}) -> void:
	var probe := support(actor, bone, unit) if known.is_empty() else known
	if probe.is_empty(): return
	var state: Dictionary = _actors[actor.get_instance_id()]
	state.side = side
	state.last_contact = state.clock
	state.last[side] = state.clock
	var point: Vector3 = probe.position
	var surface := _surface(probe, unit)
	var profile: Dictionary = audio.bank.profile(hero)
	var force := clampf((0.31 + pow(clampf(speed / 4.2, 0.0, 1.0), float(profile.curve)) * 0.59) * float(profile.weight), 0.17, 1.0)
	if landing: force = maxf(force, 0.88)
	var id: String = audio.bank.foot_event(surface, str(profile.shoe))
	if surface == "water": id = _binding("water_step")
	if landing and not audio.bank.event(_binding("landing")).variants.is_empty(): id = _binding("landing")
	var info := {"position": point, "normal": probe.normal, "actor": hero, "emitter": hero, "surface": surface,
		"foot": "left" if side == 0 else "right", "speed": speed, "gait": gait, "force": force, "shoe": profile.shoe,
		"source": method, "gain": float(profile.gain) + (0.0 if leader else float(profile.companion_gain)),
		"pitch": float(profile.pitch), "priority": 2 if leader else 0}
	if surface == "water" and not landing:
		var runoff: Node = water.get("runoff")
		var direction: Vector3 = _actors[actor.get_instance_id()].direction
		runoff.emit_wading_footprint(point, direction, force, unit, info.foot)
	audio.emit_event(id, info)
	if actor is EmberPlayer and gait == "run" and surface != "water":
		if actor.emit_ground_leaf_contact(point, speed, unit):
			audio.emit_event(audio.bank.foot_event("leaf", str(profile.shoe)), info.merged({"gain": float(info.gain) - 13.0}, true))


func support(actor: Node3D, point: Vector3, unit: float) -> Dictionary:
	var skip: Array[RID] = []
	if actor is CollisionObject3D: skip.append(actor.get_rid())
	var start := point
	start.y = maxf(point.y, actor.global_position.y) + 0.19 * unit
	var ray := PhysicsRayQueryParameters3D.create(start,
		point - Vector3.UP * 0.44 * unit, FLOOR_MASK, skip)
	var result := actor.get_world_3d().direct_space_state.intersect_ray(ray)
	if not result.is_empty() and (result.normal as Vector3).y >= 0.46: return result
	if not is_instance_valid(terrain): return {}
	var y: float = terrain.data.get_surface_height(point)
	if not is_finite(y) or absf(y - point.y) > 0.38 * unit: return {}
	return {"position": Vector3(point.x, y, point.z), "normal": Vector3.UP, "collider": terrain}


func _surface(probe: Dictionary, unit: float) -> String:
	var point: Vector3 = probe.position
	var sample := _water_at(point)
	var depth := ((sample.get("position", point) as Vector3).y - point.y) / unit
	if sample.get("wet", false) and depth > 0.035 and depth < 0.65: return "water"
	var collider := probe.get("collider") as Node
	if collider != null and collider != terrain:
		if collider.has_meta("ember_audio_surface"): return str(collider.get_meta("ember_audio_surface"))
		if collider.is_in_group(&"island_wood_surface"): return "wood"
		# The generated deck body owns the collision and its authored covering.
		if collider.get_meta(Bridge.BRIDGE_DECK_META, "") == "wood": return "wood"
		return "stone"
	if terrain == null: return "stone"
	var layers: Vector3 = terrain.data.get_texture_id(point)
	if not layers.is_finite(): return "stone"
	var texture_id := int(layers.x if layers.z < 0.5 else layers.y)
	var asset: Terrain3DTextureAsset = terrain.assets.get_texture_asset(texture_id) if terrain.assets != null else null
	if asset != null and (asset.get_meta(&"ember_road_soil", false) or asset.get_meta(&"ember_road_gravel", false)):
		return "dirt"
	match texture_id:
		1: return "sand"
		2: return "stone"
		3, 7, 9: return "dirt"
	for road: Node in terrain.get_tree().get_nodes_in_group(&"ember_dirt_road"):
		if road.covers_track(terrain, point): return "dirt"
	return "grass"


func _water_at(point: Vector3) -> Dictionary:
	if water == null: return {}
	var runoff: Node = water.get("runoff")
	if runoff == null or not runoff.initialized: return {}
	return runoff.water_surface_sample(point)
