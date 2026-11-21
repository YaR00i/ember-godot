extends SkeletonModifier3D
## Small eye-direction offsets layered over the authored facial pose.
const EYE_NAMES := [&"J_Adj_L_FaceEye", &"J_Adj_R_FaceEye"]
const FIXATIONS: Array[Vector2] = [
	Vector2(-3.4, 0.4), Vector2(3.6, -0.6), Vector2(1.6, -1.9),
	Vector2(-3.0, -0.8), Vector2(-0.8, 0.9),
]
const SHIFTS: Array[float] = [0.46, 1.35, 2.64, 3.82, 5.26]
const CYCLE := 6.7

var elapsed := 0.0
var weight := 0.0
var _eyes: Array[int] = []

func _ready() -> void:
	var rig := get_skeleton()
	var head := rig.find_bone(&"J_Bip_C_Head")
	for eye in EYE_NAMES:
		var bone := rig.find_bone(eye)
		if bone >= 0 and rig.get_bone_parent(bone) == head:
			_eyes.append(bone)

func _process_modification_with_delta(_delta: float) -> void:
	if _eyes.size() != EYE_NAMES.size() or weight <= 0.0:
		return
	var rig := get_skeleton()
	var time := fposmod(elapsed, CYCLE)
	var gaze: Vector2 = FIXATIONS.back()
	for i in SHIFTS.size():
		if time < SHIFTS[i] - 0.06:
			break
		gaze = gaze.lerp(FIXATIONS[i], smoothstep(SHIFTS[i] - 0.06, SHIFTS[i] + 0.07, time))
	# Both eye bones are children of the head. Apply the same head-local turn.
	var yaw := Quaternion(Vector3.UP, deg_to_rad(gaze.x * weight))
	var pitch := Quaternion(Vector3.RIGHT, deg_to_rad(gaze.y * weight))
	for bone in _eyes:
		var pose := rig.get_bone_pose_rotation(bone)
		rig.set_bone_pose_rotation(bone, yaw * pitch * pose)
