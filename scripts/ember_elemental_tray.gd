extends Node3D
## A small world object with a water supply and direct cooling.

const FREEZE_SECONDS := 0.65
const THAW_SECONDS := 0.45
var wet := false
var frozen := false
var _degree := 0.0


static func advance_degree(degree: float, water: bool, cold: bool, delta: float) -> float:
	if not water: return 0.0
	return move_toward(degree, 1.0 if cold else 0.0, delta / (FREEZE_SECONDS if cold else THAW_SECONDS))


func apply_supply(water: bool, cold: bool, delta: float) -> void:
	_degree = advance_degree(_degree, water, cold, delta)
	var ice := water and is_equal_approx(_degree, 1.0)
	if water == wet and ice == frozen:
		return
	wet = water
	frozen = ice
	$Water.visible = wet and not frozen
	$Ice.visible = frozen
