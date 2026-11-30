@tool
extends SkeletonModifier3D
## Fit each quarter of a skirt panel to the posed thigh in pelvis space.
## The neutral leg envelope is already present in the authored silhouette.
const SECTORS := 8
const SEGMENTS := 4
var panels: Array[PackedInt32Array] = []
var rest_clearances: Array[PackedVector3Array] = []
var hips := -1
var thighs := PackedInt32Array()
var knees := PackedInt32Array()
var ankles := PackedInt32Array()

func _bind(rig: Skeleton3D) -> bool:
	hips = rig.find_bone("J_Bip_C_Hips")
	if hips < 0: return false
	thighs.clear()
	knees.clear()
	ankles.clear()
	for side in ["L", "R"]:
		thighs.append(rig.find_bone("J_Bip_%s_UpperLeg" % side))
		knees.append(rig.find_bone("J_Bip_%s_LowerLeg" % side))
		ankles.append(rig.find_bone("J_Bip_%s_Foot" % side))
	if -1 in thighs or -1 in knees or -1 in ankles: return false
	var found: Array[PackedInt32Array] = []
	for i in SECTORS:
		var prefix := "Mira_Skirt_%02d" % i
		var chain := PackedInt32Array([rig.find_bone(prefix)])
		for j in range(2, SEGMENTS + 1): chain.append(rig.find_bone(prefix + "_%02d" % j))
		chain.append(rig.find_bone(prefix + "_End"))
		if -1 in chain: return false
		found.append(chain)
	panels = found
	var neutral := PackedVector3Array()
	for leg in 2:
		for bone in [thighs[leg], knees[leg], ankles[leg]]:
			neutral.append(rig.get_bone_global_rest(bone).origin)
	var samples := _sample_legs(neutral)
	for i in SECTORS:
		var row := PackedVector3Array()
		for bone in panels[i]:
			row.append(_envelope(samples, rig.get_bone_global_rest(bone).origin, i))
		rest_clearances.append(row)
	return true

## Sample a capsule over the strip of fabric influenced by the panel, including
## the space between adjacent ring weights and between vertical sample levels.
func _sample_legs(legs: PackedVector3Array) -> PackedVector4Array:
	var samples := PackedVector4Array()
	for leg in [0, 3]:
		for part in 2:
			for i in 7:
				var u := i / 6.0
				var center := legs[leg+part].lerp(legs[leg+part+1], u)
				var radius := lerpf(0.079, 0.054, u) if part == 0 else lerpf(0.054, 0.032, u)
				samples.append(Vector4(center.x, center.y, center.z, radius))
	return samples


func _push(samples: PackedVector4Array, point: Vector3, axis: Vector3) -> float:
	var reach := 0.0
	var lateral_axis := Vector3.UP.cross(axis)
	for sample in samples:
		var vertical := maxf(0.0, absf(sample.y - point.y) - 0.038)
		if vertical >= sample.w: continue
		var offset := Vector3(sample.x, sample.y, sample.z) - point
		var lateral := maxf(0.0, absf(offset.dot(lateral_axis)) - 0.085)
		var cross_section := sample.w * sample.w - lateral * lateral - vertical * vertical
		if cross_section > 0.0:
			reach = maxf(reach, offset.dot(axis) + sqrt(cross_section))
	return reach


func _envelope(samples: PackedVector4Array, point: Vector3, sector: int) -> Vector3:
	var radial := Vector3(cos(TAU * sector / SECTORS), 0.0, -sin(TAU * sector / SECTORS))
	var envelope := Vector3.ZERO
	if absf(radial.x) > 0.4:
		envelope.x = _push(samples, point, Vector3.RIGHT * signf(radial.x))
	if absf(radial.z) > 0.4:
		envelope.z = _push(samples, point, Vector3.BACK * signf(radial.z))
	return envelope


func _process_modification_with_delta(_delta: float) -> void:
	var rig := get_skeleton()
	if rig == null or (panels.is_empty() and not _bind(rig)): return
	var to_neutral := rig.get_bone_global_rest(hips) * rig.get_bone_global_pose(hips).affine_inverse()
	var to_pose := to_neutral.affine_inverse()
	var posed := PackedVector3Array()
	for leg in 2:
		for bone in [thighs[leg], knees[leg], ankles[leg]]:
			posed.append(to_neutral * rig.get_bone_global_pose(bone).origin)
	var samples := _sample_legs(posed)
	var upper_swings: Array[Quaternion] = []
	for i in SECTORS:
		var chain := panels[i]
		var radial := Vector3(cos(TAU * i / SECTORS), 0.0, -sin(TAU * i / SECTORS))
		var point := rig.get_bone_global_rest(chain[0]).origin

		for j in SEGMENTS:
			var bone := chain[j]
			var rest := rig.get_bone_global_rest(bone)
			var next := rig.get_bone_global_rest(chain[j+1]).origin
			var edge := next - rest.origin
			var target := point + edge
			var allowance := rest_clearances[i][j+1] + Vector3(0.005, 0.0, 0.005)
			var contact := (_envelope(samples, target, i) - allowance).max(Vector3.ZERO)
			if contact.length_squared() > 0.000001:
				var outward := Vector3(signf(radial.x) * contact.x, 0.0, signf(radial.z) * contact.z).normalized()
				# Swing this link along its arc until the cloth clears the leg.
				# Projecting a knee onto a fixed-height row would elongate the strip.
				var axis := Vector3.DOWN.cross(outward)
				var lo := 0.0
				var hi := PI * 0.67
				for iteration in 7:
					var angle := (lo + hi) * 0.5
					var trial := point + edge.rotated(axis, angle)
					var overlap := (_envelope(samples, trial, i) - allowance).max(Vector3.ZERO)
					if overlap.length_squared() > 0.000001: lo = angle
					else: hi = angle
				target = point + edge.rotated(axis, hi)
			var parent := rig.get_bone_global_pose(rig.get_bone_parent(bone))
			var global := to_pose * rest
			var direction := rest.basis.inverse() * (target - point)
			var turn := Quaternion(rig.get_bone_rest(chain[j+1]).origin.normalized(), direction.normalized())
			rig.set_bone_pose_rotation(bone, (parent.basis.inverse() * global.basis).orthonormalized().get_rotation_quaternion() * turn)
			if j == 0:
				upper_swings.append(Quaternion(edge.normalized(), (target - point).normalized()))
			point = target

	# Swing the hanging pieces on the same slope as the cloth beneath each pin.
	# Use the bind pose so looping or seeking to a paused frame always gives the same fit.
	for name in ["Mira_Bag", "Mira_Sash_Long_01", "Mira_Sash_Short_01"]:
		var bone := rig.find_bone(name)
		if bone < 0: continue
		var rest := rig.get_bone_global_rest(bone)
		var radial := rest.origin - rig.get_bone_global_rest(hips).origin
		var sector := fposmod(atan2(-radial.z, radial.x) / TAU, 1.0) * SECTORS
		var first := floori(sector) % SECTORS
		var swing := upper_swings[first].slerp(upper_swings[(first + 1) % SECTORS], sector - floorf(sector))
		var parent := rig.get_bone_global_pose(rig.get_bone_parent(bone))
		var orientation := parent.basis.inverse() * to_pose.basis * Basis(swing) * rest.basis
		rig.set_bone_pose_rotation(bone, orientation.orthonormalized().get_rotation_quaternion())
