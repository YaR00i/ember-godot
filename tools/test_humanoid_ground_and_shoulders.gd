extends SceneTree
## Evaluate both shoulder limits after modifiers and skin the published boots
## through the same inverse binds and weights as the renderer.
const Visual = preload("res://scripts/ember_hoshi_visual.gd")
const Clavicles = preload("res://addons/animation_workshop/humanoid_clavicles.gd")
const Appearance = preload("res://addons/ember_animation/act_preview_bridge.gd")
const Characters = preload("res://scripts/ember_character_library.gd")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for path in [Visual.MIRA_AVATAR_PATH, Visual.KAI_AVATAR_PATH, Visual.AVATAR_PATH]:
		var model: Node3D = load(path).instantiate()
		root.add_child(model)
		var rig: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
		if path in [Visual.MIRA_AVATAR_PATH, Visual.KAI_AVATAR_PATH]:
			check_published_arms(model, rig, path)
		Clavicles.install(rig)
		Clavicles.install(rig)
		rig.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
		for side in ["L", "R"]:
			var index := rig.find_bone("J_Bip_%s_Shoulder" % side)
			var rest := rig.get_bone_rest(index).basis.get_rotation_quaternion()
			var sign_value := 1.0 if side == "L" else -1.0
			var observed := [INF]
			var capture := func():
				var delta := rest.inverse() * rig.get_bone_pose_rotation(index)
				observed[0] = rad_to_deg(Basis(delta).get_euler(EULER_ORDER_ZYX).z) * sign_value
			rig.skeleton_updated.connect(capture)
			for angle: float in [-30.0, 0.0, 35.0]:
				rig.set_bone_pose_rotation(index, rest * Quaternion(Vector3.BACK, deg_to_rad(angle * sign_value)))
				rig.advance(0)
				await process_frame
				if absf(observed[0] - maxf(-2.0, angle)) > 0.05:
					failures.append("%s %s %s -> %s" % [path, side, angle, observed[0]])
			rig.skeleton_updated.disconnect(capture)
		model.free()
	var actor := preload("res://scripts/ember_player.gd").new()
	actor.tile_size = 1.0
	root.add_child(actor)
	actor.set_physics_process(false)
	actor.controlled_hero_id = "protagonist"
	actor._refresh_active_visual()
	var vis := actor._hoshi_visual as Visual
	if vis == null or not vis.uses_ground_ik():
		failures.append("Kai setup")
	else:
		vis.set_process(false)
		var boot := vis.avatar.find_child("04 · Ботинки", true, false) as MeshInstance3D
		if boot == null or not boot.is_visible_in_tree():
			failures.append("Kai's published boots missing")
		else:
			for id in ["idle", "walk", "run"]:
				vis.motion.play(id)
				var low := INF
				var high := -INF
				for sample in 120:
					vis.motion.seek(vis.motion.get_animation(id).length * sample / 120.0, true)
					vis.skeleton.advance(0)
					await process_frame
					var y := sole_height(boot)
					low = minf(low, y)
					high = maxf(high, y)
				print("Sole %s: %0.1f .. %0.1f mm" % [id, low * 1000, high * 1000])
				if low < -0.005 or low > 0.01 or (high < 0.03 if id == "run" else high > 0.01):
					failures.append("%s contact %s .. %s" % [id, low, high])
		# Drive the real player's physics path on a slope with the ordinary Kai
		# idle. Terrain contacts must work without Mira's stowed transition clips.
		var floor_body := StaticBody3D.new()
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(8, 0.5, 8)
		collider.shape = shape
		floor_body.add_child(collider)
		floor_body.rotation.z = deg_to_rad(8.0)
		floor_body.position.y = -0.25
		root.add_child(floor_body)
		actor.position.y = 0.2
		vis.motion.play("idle")
		vis.set_process(true)
		actor.set_physics_process(true)
		for frame in 75: await physics_frame
		if not actor.is_on_floor() or vis._stance_weight < 0.25:
			failures.append("Kai did not engage foot IK on the slope: %s" % vis._stance_weight)
		floor_body.free()
	actor.free()
	for failure in failures: push_error(failure)
	print("PASS humanoid shoulders and grounded stock" if failures.is_empty() else "FAIL humanoid pose")
	quit(0 if failures.is_empty() else 1)

func check_published_arms(model: Node3D, rig: Skeleton3D, path: String) -> void:
	var record := Characters.by_model(path)
	var appearance := Appearance.load_visual(Characters.appearance_path(record.id))
	if appearance == null or not Appearance.attach(model, appearance, rig):
		failures.append("Cannot attach published costume: " + path)
		return
	var visible: Skeleton3D = appearance.find_children("*", "Skeleton3D", true, false)[0]
	if not visible.has_node("HumanoidArmSkin"):
		failures.append("Published costume has no arm deformation modifier: " + path)
	for side in ["L", "R"]:
		for part in ["UpperArm_Cap", "UpperArm_1", "UpperArm_2", "LowerArm_1", "LowerArm_2"]:
			if visible.find_bone("EmberSkin_%s_%s" % [side, part]) < 0:
				failures.append("Missing %s %s on %s" % [side, part, path])
	if path == Visual.MIRA_AVATAR_PATH:
		for pair in [["Мира · Топ со сшитыми рукавами", "Посадка блузы под плечом жакета"],
				["Мира · Нижняя юбка со складками", "Мягкий вход складок"]]:
			var mesh := appearance.find_child(pair[0], true, false) as MeshInstance3D
			var shape := mesh.find_blend_shape_by_name(pair[1]) if mesh else -1
			if shape < 0 or not is_equal_approx(mesh.get_blend_shape_value(shape), 1.0):
				failures.append("Published costume lost its authored fit: " + pair[1])
	Appearance.detach(model)

func sole_height(mesh: MeshInstance3D) -> float:
	var rig := mesh.get_node(mesh.skeleton) as Skeleton3D
	var matrices: Array[Transform3D] = []
	for bind in mesh.skin.get_bind_count():
		var bone := mesh.skin.get_bind_bone(bind)
		if bone < 0: bone = rig.find_bone(mesh.skin.get_bind_name(bind))
		matrices.append(rig.global_transform * rig.get_bone_global_pose(bone) * mesh.skin.get_bind_pose(bind))
	var result := INF
	for surface in mesh.mesh.get_surface_count():
		var arrays := mesh.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var stride := bones.size() / vertices.size()
		for i in vertices.size():
			var y := 0.0
			for slot in range(i * stride, (i + 1) * stride):
				if weights[slot] > 0.0: y += (matrices[bones[slot]] * vertices[i]).y * weights[slot]
			result = minf(result, y)
	return result
