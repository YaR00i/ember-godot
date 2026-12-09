extends RefCounted
## Pure calculations shared by the session, the tools and the checks.

const STARTER_BAIT := "fishing_bread"
const ROD := "fishing_rod"
const STARTER_COUNT := 16
const BAITS := [STARTER_BAIT, "fishing_worm", "fishing_insect", "fishing_fry"]

var effort := 0.0
var desired := 0.0
var fatigue := 0.0
var integrity := 1.0
var tension := 0.0
var surge := 0.0
var error_time := 0.0
var _heading := 0.0
var _next_heading := 0.0
var _next_turn := 0.0
var _next_burst := 0.0
var _burst_left := 0.0
var _rng: RandomNumberGenerator


static func catalog() -> Array[Dictionary]:
	var profiles: Array[Dictionary] = []
	for id: String in EmberItemCatalog.native_ids():
		var item := EmberItemCatalog.definition(id)
		var data: Variant = item.get("fishing", {})
		if not data is Dictionary or data.is_empty(): continue
		var profile: Dictionary = item.merged(data, true)
		if validation_error(profile).is_empty(): profiles.append(profile)
	return profiles


static func validation_error(profile: Dictionary) -> String:
	for name in ["depth", "weight", "length", "burst_interval"]:
		var range_value: Variant = profile.get(name)
		if not range_value is Vector2 or not range_value.is_finite() or range_value.x <= 0.0 or range_value.y < range_value.x:
			return "invalid " + name
	for name in ["chance", "strength", "endurance", "burst_duration", "turn_rate", "hook", "speed"]:
		var value: Variant = profile.get(name)
		if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(value) or value <= 0.0:
			return "invalid " + name
	if not profile.get("habitats", []) is Array or profile.habitats.is_empty():
		return "missing habitat"
	if not profile.get("baits") is Dictionary:
		return "invalid baits"
	for id: String in profile.baits:
		var multiplier: Variant = profile.baits[id]
		if id not in BAITS or typeof(multiplier) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(multiplier) or multiplier < 0.0:
			return "invalid bait"
	return ""


static func roll(profiles: Array[Dictionary], habitat: String, depth: float, bait: String,
		rng: RandomNumberGenerator, weights: Dictionary, forced: String) -> Dictionary:
	var candidates: Array[Dictionary] = []
	var chances := PackedFloat32Array()
	for profile: Dictionary in profiles:
		if profile.id == forced: return profile
		if habitat not in profile.habitats or depth < profile.depth.x or depth > profile.depth.y: continue
		var chance: float = profile.chance * float(profile.baits.get(bait, 0.32)) * float(weights.get(profile.id, 1.0))
		if chance <= 0.0: continue
		candidates.append(profile)
		chances.append(chance)
	return {} if candidates.is_empty() else candidates[rng.rand_weighted(chances)]


func _init(rng: RandomNumberGenerator) -> void:
	_rng = rng
	_next_burst = rng.randf_range(1.8, 3.0)


func fish_motion(dt: float, profile: Dictionary, tuning: Resource) -> Vector2:
	_next_turn -= dt
	if _next_turn <= 0.0:
		_next_turn = _rng.randf_range(0.72, 1.62) / float(profile.turn_rate)
		var side := -1.0 if _next_heading > 0 else 1.0
		_next_heading = side * _rng.randf_range(0.22, 1.43)
	_heading = move_toward(_heading, _next_heading, float(profile.turn_rate) * dt * 1.6)
	_next_burst -= dt
	if _next_burst <= 0.0:
		_burst_left = profile.burst_duration
		var interval: Vector2 = profile.burst_interval
		_next_burst = _rng.randf_range(interval.x, interval.y) * lerpf(1.0, 1.55, fatigue) / tuning.burst_rate
	_burst_left = maxf(0.0, _burst_left - dt)
	surge = smoothstep(0.0, minf(float(profile.burst_duration), 0.4), _burst_left)
	var force: float = (1.0 + surge * tuning.burst_force * 0.52) * lerpf(1.0, 0.57, fatigue)
	return Vector2(sin(_heading), cos(_heading)) * force


func advance(dt: float, input: float, pull_screen_x: float, fish_load: float, profile: Dictionary, tuning: Resource) -> void:
	effort = move_toward(effort, input, dt * tuning.effort_speed)
	var oppose := clampf(-pull_screen_x * float(profile.strength), -0.94, 0.94)
	desired = lerpf(desired, oppose, 1.0 - exp(-dt * 7.0))
	var error := absf(desired - effort)
	var control_load := clampf(0.22 + absf(desired) * 0.39 + error * 0.39, 0.0, 1.0)
	var line_load := maxf(control_load, lerpf(0.22, 0.96, fish_load))
	tension = lerpf(tension, line_load, 1.0 - exp(-dt * 13.0))
	if error <= tuning.control_half_width:
		fatigue = minf(1.0, fatigue + dt * tuning.fatigue_rate / float(profile.endurance))
		error_time = maxf(0.0, error_time - dt * 2.2)
		return
	error_time += dt
	if error_time > tuning.error_grace:
		var overload := clampf((error - tuning.control_half_width) * 1.3, 0.0, 1.0)
		integrity = maxf(0.0, integrity - dt * tuning.damage_rate * (0.25 + 0.75 * overload))
