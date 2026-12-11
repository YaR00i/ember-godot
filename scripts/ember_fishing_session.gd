extends Node3D
## One transient mode per exploration scene. ExploreState commits the catch.

const Rules := preload("res://scripts/ember_fishing_rules.gd")
const Water := preload("res://scripts/ember_fishing_water.gd")
const InputPolicy := preload("res://scripts/ember_fishing_input.gd")
const Presentation := preload("res://scripts/ember_fishing_visual.gd")
const FloatingBody := preload("res://scripts/ember_water_floating_body.gd")
const FLOAT_SCENE_PATH := "res://prefabs/items/fishing_float.tscn"
const TUNING_PATH := "res://content/game_start/fishing_tuning.tres"
const CAST_TIME := 0.74
const LAND_TIME := 1.05
const BREACH_TIME := 0.24
const HOOK_POSE_TIME := 0.27
const NONE := Vector3.INF

signal result_ready(report: Dictionary)
signal phase_changed(phase_name: String)

var player: EmberPlayer
var progress: EmberExploreState
var water: Node
var tuning: Resource
var available := false
var phase := ""
var bait := Rules.STARTER_BAIT
var can_open: Callable
var forced_species := ""
var bite_on_cast := false
var weights := {}
var profiles: Array[Dictionary] = []
var status := ""
var fight: Rules
var fish_position := Vector3.INF
var fish_velocity := Vector3.ZERO
var pull_screen := 0.0
var touch := Vector3.INF
var cast_point := Vector3.INF
var profile: Dictionary = {}
var age := 0.0
var wait_seconds := 0.0
var hook_seconds := 0.0
var bobber: FloatingBody
var using_pad := false
var require_zone := false

var _rng := RandomNumberGenerator.new()
var _site: Dictionary = {}
var _solver: Node3D
var _visual: Presentation
var _preview_float: Node3D
var _float_scene: PackedScene
var _heading := Vector3.FORWARD
var _origin := Vector3.ZERO
var _cast_from := Vector3.ZERO
var _fish_home := Vector3.ZERO
var _last_hook_force := 0.0
var _next_tug := 0.0
var _surge_splashed := false
var _length := 0.0
var _weight := 0.0
var _survey_time := 0.0
var _bait_paid := false
var _bite_armed := false
var _land_from := Vector3.ZERO
var _land_exit := Vector3.ZERO
var _lift_played := false
var _catch_grip := Vector3.ZERO
var _rod_direction := Vector3.FORWARD
var _grip := Vector3.ZERO
var _zone: Area3D


func _ready() -> void:
	# Publish the current tackle pose before the follow camera frames it.
	process_priority = -1
	InputPolicy.install()
	tuning = (load(TUNING_PATH) as Resource).duplicate()
	_float_scene = load(FLOAT_SCENE_PATH) as PackedScene
	_visual = Presentation.new()
	add_child(_visual)
	_preview_float = _float_scene.instantiate() as Node3D
	add_child(_preview_float)
	_preview_float.hide()


func is_active() -> bool:
	return not phase.is_empty()


func _survey() -> void:
	if not is_instance_valid(player) or not player.can_begin_fishing() or not can_open.call():
		available = false
		return
	_site = _find_site()
	available = not _site.is_empty()


func _find_site() -> Dictionary:
	return Water.bank_target(player, water, tuning.cast_range, _zone, require_zone)


func start(zone: Area3D = null) -> bool:
	if is_active(): return true
	_zone = zone
	_survey()
	if not available: return false
	_solver = Water.runoff_of(water)
	if _solver == null: return false
	if not progress.ensure_fishing_starter(Rules.ROD, Rules.STARTER_BAIT, Rules.STARTER_COUNT): return false
	if profiles.is_empty(): profiles = Rules.catalog()
	if profiles.is_empty(): return false
	_origin = player.global_position
	cast_point = _site.point
	_heading = (cast_point - _origin).slide(Vector3.UP).normalized()
	player.face_direction(_heading)
	player.velocity.x = 0.0
	player.velocity.z = 0.0
	player.camera_rig.set_fishing_view(cast_point)
	_rod_direction = (_heading + Vector3.UP).normalized()
	choose_owned_bait()
	_set_phase("ready")
	return true


func stop() -> void:
	if not is_active(): return
	_clear_attempt()
	_set_phase("")
	available = false
	_survey_time = 0.0
	_solver = null
	_zone = null
	if is_instance_valid(player) and is_instance_valid(player.camera_rig):
		player.camera_rig.set_fishing_view(NONE)
	if is_instance_valid(player): player.set_fishing_pose({}, {})
	if is_instance_valid(_visual): _visual.clear_rod()


func toggle() -> void:
	if is_active(): stop()
	else: start()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(InputPolicy.START) and not event.is_echo():
		using_pad = event is InputEventJoypadButton
		if is_active():
			stop()
			get_viewport().set_input_as_handled()
		elif start():
			get_viewport().set_input_as_handled()
		return
	if not is_active(): return
	if event.is_action_released(InputPolicy.CAST):
		if phase == "bite" and not Input.is_action_pressed(InputPolicy.CAST): _bite_armed = true
		return
	if event.is_action_pressed(InputPolicy.CAST) and not event.is_echo():
		using_pad = event is InputEventJoypadButton
		if phase != "bite" or _bite_armed: confirm()
		get_viewport().set_input_as_handled()
		return
	if phase == "ready" and event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
		step_bait(-1 if event.button_index == JOY_BUTTON_DPAD_LEFT else 1)
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		cancel()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			cancel()
			get_viewport().set_input_as_handled()
		elif phase == "ready" and event.physical_keycode in [KEY_LEFT, KEY_RIGHT, KEY_BRACKETLEFT, KEY_BRACKETRIGHT]:
			step_bait(-1 if event.physical_keycode in [KEY_LEFT, KEY_BRACKETLEFT] else 1)
			get_viewport().set_input_as_handled()


func confirm() -> void:
	match phase:
		"ready": cast()
		"bite":
			if not _bite_armed: return
			fight = Rules.new(_rng)
			_visual.cue("hook", touch)
			_set_phase("fight")
		"result", "missed", "broken": _ready_again()


func cancel() -> void:
	if phase == "result":
		_ready_again()
	elif phase == "ready":
		stop()
	elif is_active():
		_ready_again("Заброс отменён")


func choose_owned_bait() -> void:
	if int(progress.inventory.get(bait, 0)) > 0: return
	for id: String in Rules.BAITS:
		if int(progress.inventory.get(id, 0)) > 0:
			bait = id
			return


func step_bait(direction: int) -> void:
	var index := Rules.BAITS.find(bait)
	for i in range(1, Rules.BAITS.size() + 1):
		var id: String = Rules.BAITS[posmod(index + i * direction, Rules.BAITS.size())]
		if int(progress.inventory.get(id, 0)) > 0:
			select_bait(id)
			return


func select_bait(id: String) -> void:
	if phase != "ready" or id == bait or id not in Rules.BAITS or int(progress.inventory.get(id, 0)) < 1: return
	bait = id
	_visual.cue("select", _grip)


func cast() -> void:
	choose_owned_bait()
	if int(progress.inventory.get(bait, 0)) < 1:
		status = "Нужна наживка. Её можно купить в лавке у причала."
		return
	var current := _find_site()
	if current.is_empty():
		status = "Здесь больше нет места для заброса."
		return
	_site = current
	cast_point = current.point
	_heading = (cast_point - _origin).slide(Vector3.UP).normalized()
	player.face_direction(_heading)
	player.camera_rig.set_fishing_view(cast_point)
	profile = Rules.roll(profiles, current.habitat, current.depth, bait, _rng, weights, forced_species)
	if profile.is_empty():
		status = "Попробуйте другую наживку или место глубже."
		return
	var size := _rng.randf()
	_length = lerpf(profile.length.x, profile.length.y, size)
	_weight = lerpf(profile.weight.x, profile.weight.y, clampf(size + _rng.randf_range(-0.15, 0.15), 0.0, 1.0))
	var bait_data := EmberItemCatalog.definition(bait)
	var preference := clampf(float(profile.baits.get(bait, 0.32)), 0.3, 2.4)
	var low: float = minf(tuning.wait_min, tuning.wait_max)
	var high: float = maxf(tuning.wait_min, tuning.wait_max)
	wait_seconds = clampf(_rng.randf_range(low, high) * float(bait_data.get("fishing_wait", 1.0)) / pow(preference, 0.30), low, high)
	hook_seconds = tuning.hook_window * float(profile.hook)
	_cast_from = _visual.rod_tip(_grip, _rod_direction, tuning.rod_length, 0, Vector3.ZERO)
	touch = _cast_from
	_preview_float.show()
	_visual.cue("cast", _cast_from)
	status = ""
	_set_phase("cast")


func force_bite() -> void:
	if phase != "wait": return
	_swim_to(Vector3(touch.x, touch.y - 0.29, touch.z), 0.1, 0.0)
	_bite()


func _physics_process(dt: float) -> void:
	if not is_active():
		_survey_time -= dt
		if _survey_time <= 0.0:
			_survey_time = 0.32
			_survey()
		return
	if not is_instance_valid(_solver) or progress.combat_party_locked or player.is_defeated() 			or not can_open.call() or player.global_position.distance_squared_to(_origin) > 0.85:
		stop()
		return
	age += dt
	match phase:
		"cast": _update_cast()
		"wait": _update_wait(dt)
		"bite":
			_update_float(touch - Vector3.UP * 0.27, dt, true)
			if not Input.is_action_pressed(InputPolicy.CAST): _bite_armed = true
			if age >= hook_seconds: _fail("missed", "Рыба ушла")
		"fight": _update_fight(dt)
		"landing": _update_landing(dt)
		"broken":
			if age >= 1.1: _ready_again(status)
		"missed":
			if age >= 1.35: _ready_again(status)


func _process(dt: float) -> void:
	if not is_active(): return
	_pose(dt)
	if phase in ["wait", "bite", "fight", "landing"] and fish_position.is_finite():
		_visual.show_fish(profile, _length, fish_position, fish_velocity, Time.get_ticks_msec() * 0.001, _lift_played)
	elif phase == "result":
		_visual.hold_fish_at(_held_fish_position(), _heading)
	var pull := (touch - _grip).normalized() if touch.is_finite() else Vector3.ZERO
	var load_value: float = fight.tension if fight != null else (0.47 if phase == "bite" else 0.0)
	if phase == "landing": load_value = lerpf(0.86, 0.26, smoothstep(0.45, LAND_TIME, age))
	var slack: float = tuning.line_slack * pow(1.0 - load_value, 2.35)
	if phase == "cast": slack *= 0.25
	var joint := touch
	if is_instance_valid(bobber):
		joint = bobber.global_position + bobber.global_basis.y * bobber.hull.y * 0.30
	if is_instance_valid(_preview_float) and _preview_float.visible:
		_preview_float.global_position = touch
	var terminal := fish_position if phase in ["bite", "fight", "landing"] else joint - Vector3.UP * 0.42
	var snap := clampf(age * 1.9, 0.01, 1.0) if phase == "broken" else 0.0
	var flex: float = tuning.rod_flex * load_value
	var lift_frame := smoothstep(0.0, 0.09, age) * (1.0 - smoothstep(0.47, 0.9, age)) if phase == "landing" else 0.0
	var rod_tip := _visual.rod_tip(_grip, _rod_direction, tuning.rod_length, flex, pull)
	player.camera_rig.set_fishing_lift_framing(lift_frame, rod_tip)
	_visual.draw_tackle(_grip, _rod_direction, tuning.rod_length, flex, pull, joint, terminal, slack, snap, load_value)


func _pose(dt: float) -> void:
	var camera := player.camera_rig.view_camera()
	var across := _heading.cross(Vector3.UP)
	if camera != null: across = camera.global_basis.x.slide(Vector3.UP).normalized()
	var force := fight.effort if fight != null else 0.0
	var fish_lean := pull_screen * fight.tension * float(tuning.rod_fish_pull) if phase == "fight" else 0.0
	var handoff := 1.0 if phase == "result" else smoothstep(0.55, 0.89, age / LAND_TIME) if phase == "landing" else 0.0
	var pitch := 0.46
	match phase:
		"cast":
			var time := age / CAST_TIME
			pitch = lerpf(1.46, 0.17, smoothstep(0.05, 0.67, time))
		"wait": pitch = 0.37 + sin(age * 2.2) * 0.036
		"bite": pitch = 0.08 - sin(age * 21.0) * 0.075
		"fight": pitch = 0.37 + 0.66 * exp(-age * 9.0) + absf(force) * 0.10
		"landing":
			pitch = lerpf(0.43, 1.18, smoothstep(0.045, 0.205, age))
			pitch = lerpf(pitch, 0.48, smoothstep(0.39, 0.95, age))
		"result": pitch = 0.48
	var right := _heading.cross(Vector3.UP)
	var swing := _heading + across * (force * 1.38 + fish_lean) + right * 0.84 * handoff
	var forward := swing.dot(_heading)
	if forward < 0.22: swing += _heading * (0.22 - forward)
	var horizontal := swing.normalized()
	var goal := horizontal * cos(pitch) + Vector3.UP * sin(pitch)
	_rod_direction = _rod_direction.lerp(goal, 1.0 - exp(-dt * (31.0 if phase == "landing" else 17.0))).normalized()
	var grip_base := player.global_position + Vector3.UP * (0.98 if player.controlled_hero_id == "mira" else 1.09)
	var grip_goal := grip_base + _heading * (0.37 + cos(pitch) * 0.11) + right * 0.16 + across * (force * 0.30 + fish_lean * 0.14)
	if phase in ["cast", "landing", "result"]: grip_goal.y += clampf(sin(pitch), 0, 1) * 0.18
	grip_goal += (right * 0.21 - Vector3.UP * 0.18) * handoff
	var hold := grip_base + _heading * 0.52 + right * 0.10 + Vector3.UP * 0.35
	var catch_hand := {"position": hold, "weight": handoff, "curl": 0.81} if handoff > 0.0 else {}
	var slot := StringName("fishing_" + phase)
	var phase_duration := 0.0
	var fallback := &""
	match phase:
		"cast": phase_duration = CAST_TIME
		"bite": phase_duration = hook_seconds
		"fight":
			fallback = &"fishing_fight"
			if age < HOOK_POSE_TIME:
				slot = &"fishing_hook"
				phase_duration = HOOK_POSE_TIME
			elif absf(force) >= 0.28:
				slot = &"fishing_fight_left" if force < 0.0 else &"fishing_fight_right"
		"landing": phase_duration = LAND_TIME
		"broken": phase_duration = 1.10
		"missed": phase_duration = 1.35
	var poses := player.set_fishing_pose({"position": grip_goal}, catch_hand, slot, phase_duration, fallback)
	_rod_direction = poses.get("direction", _rod_direction)
	_grip = poses.get("position", grip_goal)
	_catch_grip = poses.get("left_position", hold)


func _held_fish_position() -> Vector3:
	return _catch_grip


func _update_cast() -> void:
	var t := minf(1.0, age / CAST_TIME)
	touch = _cast_from.lerp(cast_point, t) + Vector3.UP * sin(t * PI) * 1.36
	if t < 1.0: return
	_preview_float.hide()
	var physics_contact: Dictionary = _solver.water_surface_sample(cast_point)
	if physics_contact.wet: _solver.disturb(physics_contact.position, 3.2, 0.59, 1.0)
	var surface: Vector4 = _solver.sample_visible_flotation(Vector2(cast_point.x, cast_point.z))
	if is_finite(surface.x): cast_point.y = surface.x
	_visual.cue("splash", cast_point)
	bobber = FloatingBody.new()
	bobber.name = "FishingBobber"
	bobber.setup(_solver, _float_scene, tuning.float_radius / 0.062, true)
	bobber.set_density(tuning.float_density)
	bobber.current_drag = tuning.float_current_drag
	bobber.follow_visible_surface = true
	bobber.collision_layer = 0
	bobber.collision_mask = 1
	add_child(bobber)
	bobber.global_position = cast_point + Vector3.UP * 0.024
	bobber.linear_velocity = _heading * 0.27 + Vector3.DOWN * 0.75
	_fish_home = cast_point + _heading * 1.8
	var origin := _fish_home + _heading.cross(Vector3.UP) * _rng.randf_range(-1.9, 1.9)
	fish_position = _wet_fish(origin, cast_point - Vector3.UP * 0.30, 0.51)
	_set_phase("wait")
	if bite_on_cast:
		bite_on_cast = false
		force_bite()


func _update_wait(dt: float) -> void:
	_update_float(cast_point, dt, false)
	var ratio := clampf(age / wait_seconds, 0.0, 1.0)
	var orbit := _heading.rotated(Vector3.UP, age * 0.83)
	var radius := lerpf(1.60, 0.04, smoothstep(0.19, 0.98, ratio))
	var target := touch + orbit * radius
	var speed: float = (0.72 + ratio * 0.65) * float(profile.speed) * tuning.fish_speed
	_swim_to(target, dt, speed)
	if age >= wait_seconds and fish_position.distance_to(touch) < 0.8:
		_bite()
	elif age > wait_seconds + 2.5:
		_fail("missed", "Рыба не подошла к наживке")


func _bite() -> void:
	if _bait_paid or not bool(progress.exchange_items({bait: 1}, {}, true).ok):
		_ready_again("Наживка закончилась")
		return
	_bait_paid = true
	_bite_armed = not Input.is_action_pressed(InputPolicy.CAST)
	_splash(2.2, 0.76)
	_visual.cue("bite", touch)
	_set_phase("bite")


func _update_fight(dt: float) -> void:
	var sway := fight.fish_motion(dt, profile, tuning)
	var across := _heading.cross(Vector3.UP)
	var pace: float = tuning.fish_speed * float(profile.speed)
	var sweep: float = tuning.fish_run_gain
	var outward := (across * sway.x * sweep - _heading * sway.y * 0.34) * pace
	var correction := (_fish_home.lerp(cast_point, 0.65) - fish_position).slide(Vector3.UP) * 0.53
	var camera := player.camera_rig.view_camera()
	var screen_right := camera.global_basis.x if camera != null else across
	var grip_force := screen_right.slide(Vector3.UP) * (fight.effort * fight.tension * 0.28)
	var movement := outward + correction + grip_force
	_swim_to(fish_position + movement, dt, maxf(0.22, movement.length()))
	var world_pull := fish_velocity.dot(screen_right)
	var pull_speed := world_pull / sweep
	pull_screen = clampf(world_pull * 1.32, -1.0, 1.0)
	var stretch := (fish_position - touch).slide(Vector3.UP).length()
	var fish_load := smoothstep(0.18, 1.02, absf(pull_speed) + minf(stretch, 0.40) * 0.48)
	fight.advance(dt, Input.get_axis(InputPolicy.LEFT, InputPolicy.RIGHT),
		clampf(pull_speed * 1.32, -1.0, 1.0), fish_load, profile, tuning)
	_update_float(fish_position, dt, true)
	var surge := fight.surge * float(tuning.burst_force) > 0.20
	if not surge: _surge_splashed = false
	var fresh_tug := _last_hook_force < 0.65 or (surge and not _surge_splashed)
	if fight.tension >= 0.65 and fresh_tug and absf(world_pull) > 0.68 and age >= _next_tug:
		_solver.emit_surface_burst(touch, fish_velocity, 0.25, 0.47)
		_surge_splashed = surge
		_visual.cue("tug", touch)
		_next_tug = age + 0.64
	_last_hook_force = fight.tension
	if fight.integrity <= 0.0:
		_visual.cue("snap", touch)
		_fail("broken", "Леска оборвалась")
	elif fight.fatigue >= 1.0:
		_land_from = fish_position
		var level: Vector4 = _solver.sample_visible_flotation(Vector2(_land_from.x, _land_from.z))
		var surface_y := level.x if is_finite(level.x) else maxf(_land_from.y, touch.y)
		_land_exit = Vector3(_land_from.x, surface_y + 0.37, _land_from.z)
		_lift_played = false
		_set_phase("landing")


func _update_landing(dt: float) -> void:
	var previous := fish_position
	if age <= BREACH_TIME:
		# Lift from the fish's current position before moving towards the hands.
		var lift := smoothstep(0.015, BREACH_TIME, age)
		fish_position = _land_from.lerp(_land_exit, lift)
	else:
		var swing := smoothstep(BREACH_TIME, LAND_TIME - 0.09, age)
		fish_position = _land_exit.lerp(_held_fish_position(), swing)
		fish_position.y += sin(PI * swing) * 0.88
	fish_velocity = (fish_position - previous) / maxf(dt, 0.001)
	if not _lift_played: _play_lift_at_waterline()
	if is_instance_valid(bobber):
		if _lift_played:
			bobber.freeze = true
			var beside_fish := fish_position + Vector3.UP * 0.31
			var jump := smoothstep(0.0, 0.17, maxf(0.0, age - 0.10))
			bobber.global_position = bobber.global_position.lerp(beside_fish, jump)
			touch = bobber.global_position
		else:
			_update_float(fish_position, dt, true)
	if age < LAND_TIME: return
	var saved_fish := profile.duplicate()
	saved_fish["kg"] = _weight
	saved_fish["m"] = _length
	var bonus := str(profile.get("bonus_item", "")) if _rng.randf() < float(profile.get("bonus_chance", 0.0)) else ""
	var commit := progress.commit_fishing_catch(profile.id, _weight, _length, bonus,
		str(_site.zone.caught_flag_id) if is_instance_valid(_site.zone) else "")
	_clear_attempt(not commit.ok)
	_set_phase("result")
	if commit.ok: _visual.cue("catch", _grip)
	result_ready.emit(saved_fish.merged(commit))


func _play_lift_at_waterline() -> void:
	var visible: Vector4 = _solver.sample_visible_flotation(Vector2(_land_from.x, _land_from.z))
	var surface_y := visible.x if is_finite(visible.x) else _land_exit.y - 0.37
	if fish_position.y < surface_y + 0.035 and age < BREACH_TIME: return
	var at := Vector3(_land_from.x, surface_y, _land_from.z)
	_solver.emit_surface_burst(at, Vector3.UP * maxf(3.0, fish_velocity.y), clampf(_length * 1.65, 0.40, 0.69), 1.0)
	_lift_played = true
	_visual.cue("lift", at)


func _update_float(target: Vector3, dt: float, hooked: bool) -> void:
	if not is_instance_valid(bobber): return
	touch = bobber.global_position
	var flat := (target - touch).slide(Vector3.UP)
	var from_cast := (touch - cast_point).slide(Vector3.UP)
	var velocity := bobber.linear_velocity
	var fight_reach: float = tuning.drift_limit * (2.35 if fight != null else 1.0)
	var force := flat.limit_length(2.2) * (9.5 if hooked else 0.10)
	var upright := Vector3.UP
	if phase == "fight":
		# The float follows the wet end of the line with a velocity lead and a bounded spring correction.
		var run := fish_velocity.slide(Vector3.UP)
		var line_speed := (run * 1.55 + flat * 2.9).limit_length(5.2)
		force = ((line_speed - velocity.slide(Vector3.UP)) * float(tuning.float_pull_response)).limit_length(32.0)
		upright = (Vector3.UP + run.limit_length(2.3) * 0.30).normalized()
	if from_cast.length() > fight_reach:
		force -= from_cast.normalized() * (from_cast.length() - fight_reach) * 10.0
	var point := Vector2(touch.x, touch.z)
	var sample: Vector4 = _solver.sample_visible_flotation(point) if hooked else _solver.sample_flotation(point)
	if not is_finite(sample.x) or sample.w < 0.22:
		force += (cast_point - touch) * 11.0
	elif phase == "fight":
		var surface_target := sample.x + lerpf(0.030, -0.016, fight.tension)
		force.y -= 2.0 + (touch.y - surface_target) * 45.0
	elif hooked:
		var sink := 0.31 if phase == "bite" else 0.020
		force.y -= (8.5 + (touch.y - (sample.x - sink)) * 61.0) * smoothstep(0.0, 0.10, age)
	bobber.apply_central_force((force - velocity * (0.64 if hooked else 0.44)) * bobber.mass)
	var tilt := bobber.global_basis.y.cross(upright)
	bobber.apply_torque((tilt * 0.29 - bobber.angular_velocity * 0.042) * bobber.mass * tuning.float_radius)
	if velocity.length() > 5.7: bobber.linear_velocity = velocity.move_toward(Vector3.ZERO, dt * 12.0)


func _wet_fish(point: Vector3, fallback: Vector3, under: float) -> Vector3:
	var water_sample: Vector4 = _solver.sample_visible_flotation(Vector2(point.x, point.z))
	if not is_finite(water_sample.x) or water_sample.w < 0.24:
		return Vector3(fallback.x, fallback.y, fallback.z)
	return Vector3(point.x, water_sample.x - clampf(under, 0.13, water_sample.w - 0.07), point.z)


func _swim_to(target: Vector3, dt: float, speed: float) -> void:
	var previous := fish_position
	if not previous.is_finite(): previous = _wet_fish(cast_point, cast_point, 0.37)
	var point := previous.move_toward(Vector3(target.x, previous.y, target.z), dt * speed)
	var depth := 0.245 + sin(Time.get_ticks_msec() * 0.002) * 0.055
	var next := _wet_fish(point, previous, depth)
	fish_position = Vector3(next.x, lerpf(previous.y, next.y, 1.0 - exp(-dt * 8.0)), next.z)
	fish_velocity = (fish_position - previous) / maxf(dt, 0.001)


func _splash(speed: float, strength: float) -> void:
	var surface: Dictionary = _solver.water_surface_sample(touch)
	if surface.get("wet", false): _solver.disturb(surface.position, speed, strength, 1.0)


func _fail(next: String, message: String) -> void:
	status = message
	_visual.hide_fish()
	if is_instance_valid(bobber): bobber.queue_free()
	bobber = null
	_set_phase(next)


func _ready_again(message := "") -> void:
	_clear_attempt()
	choose_owned_bait()
	status = message
	_set_phase("ready")


func _clear_attempt(hide_fish := true) -> void:
	if is_instance_valid(bobber): bobber.queue_free()
	bobber = null
	_preview_float.hide()
	if hide_fish: _visual.hide_fish()
	profile = {}
	fight = null
	touch = NONE
	fish_position = NONE
	fish_velocity = Vector3.ZERO
	pull_screen = 0.0
	_bait_paid = false
	_bite_armed = false
	_lift_played = false
	_last_hook_force = 0.0
	_next_tug = 0.0
	_surge_splashed = false
	status = ""


func _set_phase(next: String) -> void:
	phase = next
	age = 0.0
	phase_changed.emit(phase)
