extends SceneTree

const ActorAnimations = preload("res://scripts/ember_actor_animations.gd")
const TOLERANCE := 0.0001 # metres


func _initialize() -> void:
	test.call_deferred()


func test() -> void:
	var actor := (load(ActorAnimations.MIRA_MODEL) as PackedScene).instantiate()
	root.add_child(actor)
	var skirt := actor.find_child("SkirtFollowsLegs", true, false)
	if skirt == null:
		push_error("Mira has no skirt modifier")
		quit(1)
		return
	var rig := skirt.get_parent() as Skeleton3D
	var max_error := 0.0
	var min_lift := INF
	var attachment_drift := 0.0
	for side in ["L", "R"]:
		for angle in [0.0, 80.0, 20.0, 80.0, 0.0]:
			rig.reset_bone_poses()
			var leg := rig.find_bone("J_Bip_%s_UpperLeg" % side)
			var rest := rig.get_bone_global_rest(leg)
			var rotation := Basis(Vector3.LEFT, deg_to_rad(angle)) * rest.basis
			var parent := rig.get_bone_global_pose(rig.get_bone_parent(leg))
			rig.set_bone_pose_rotation(leg, (parent.basis.inverse() * rotation).get_rotation_quaternion())
			skirt._process_modification_with_delta(0.0)
			var bag := rig.find_bone("Mira_Bag")
			var first_pose := rig.get_bone_pose_rotation(bag)
			for tick in 5: skirt._process_modification_with_delta(1. / 60.)
			attachment_drift = maxf(attachment_drift, first_pose.angle_to(rig.get_bone_pose_rotation(bag)))
			var lift := 0.0
			for chain: PackedInt32Array in skirt.panels:
				for j in range(1, chain.size()):
					var link := rig.get_bone_global_pose(chain[j]).origin - rig.get_bone_global_pose(chain[j-1]).origin
					var length := rig.get_bone_rest(chain[j]).origin.length()
					max_error = maxf(max_error, absf(link.length() - length))
				var end := chain[-1]
				var offset := rig.get_bone_global_pose(end).origin - rig.get_bone_global_rest(end).origin
				if angle == 0.0: max_error = maxf(max_error, offset.length())
				lift = maxf(lift, offset.y)
			if angle == 80.0: min_lift = minf(min_lift, lift)
	print("Mira skirt · length/neutral error ", max_error, " m, hem lift ", min_lift, " m")
	actor.free()
	var visual := (load("res://content/characters/act/mira/appearance.scn") as PackedScene).instantiate()
	var valid := true
	for label in ["Длинное полотнище", "Короткий конец", "Бахрома длинного конца", "Бахрома короткого конца",
			"Золотой шов длинного полотнища", "Золотой шов короткого конца", "Вышивка с маяком"]:
		var mesh := visual.find_child("Перевязь · " + label, true, false) as MeshInstance3D
		valid = valid and _uses_skirt_skin(mesh)
	visual.free()
	print("Mira sash render skins ", valid, " pouch drift radians ", attachment_drift)
	quit(0 if valid and attachment_drift < 0.002 and max_error < TOLERANCE and min_lift > 0.04 else 1)


func _uses_skirt_skin(mesh: MeshInstance3D) -> bool:
	if mesh == null or mesh.skin == null: return false
	var rig := mesh.get_node(mesh.skeleton) as Skeleton3D
	var used := {}
	for surface in mesh.mesh.get_surface_count():
		var data := mesh.mesh.surface_get_arrays(surface)
		var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		for i in bones.size():
			if weights[i] > 0.0001: used[bones[i]] = true
	var has_skirt := false
	for bind: int in used:
		var name := mesh.skin.get_bind_name(bind)
		if name == &"": name = rig.get_bone_name(mesh.skin.get_bind_bone(bind))
		if name == &"neutral_bone": return false
		if str(name).begins_with("Mira_Skirt_"): has_skirt = true
	return has_skirt

