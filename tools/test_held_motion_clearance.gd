extends SceneTree
## Sample the published outfit and the staff on Mira's actual game rig over a stride.
const Visual = preload("res://scripts/ember_hoshi_visual.gd")
const Actors = preload("res://scripts/ember_actor_animations.gd")

func _initialize() -> void:
	run.call_deferred()


func skirt_surfaces(avatar: Node3D) -> Array:
	var result := []
	for mesh: MeshInstance3D in avatar.find_children("*", "MeshInstance3D", true, false):
		if "юбка" not in String(mesh.name).to_lower() or not mesh.is_visible_in_tree() or mesh.skin == null: continue
		var rig := mesh.get_node(mesh.skeleton) as Skeleton3D
		var bones := PackedInt32Array()
		var poses: Array[Transform3D] = []
		for bind in mesh.skin.get_bind_count():
			var name := mesh.skin.get_bind_name(bind)
			bones.append(rig.find_bone(name) if not name.is_empty() else mesh.skin.get_bind_bone(bind))
			poses.append(mesh.skin.get_bind_pose(bind))
		for surface in mesh.mesh.get_surface_count():
			var data := mesh.mesh.surface_get_arrays(surface)
			result.append({"vertices":data[Mesh.ARRAY_VERTEX], "weights":data[Mesh.ARRAY_WEIGHTS], "joints":data[Mesh.ARRAY_BONES], "indices":data[Mesh.ARRAY_INDEX], "bones":bones, "poses":poses, "rig":rig})
	return result


func hits_skirt(parts: Array, a: Vector3, b: Vector3) -> bool:
	var axis := (b - a).normalized()
	var radial := axis.cross(Vector3.RIGHT).normalized() * 0.013
	var other := axis.cross(radial)
	for part in parts:
		var rig: Skeleton3D = part.rig
		var poses: Array[Transform3D] = []
		for i in part.bones.size():
			poses.append(rig.global_transform * rig.get_bone_global_pose(part.bones[i]) * part.poses[i] if part.bones[i] >= 0 else Transform3D.IDENTITY)
		var vertices := PackedVector3Array()
		vertices.resize(part.vertices.size())
		var influences: int = part.weights.size() / vertices.size()
		for i in vertices.size():
			var v := Vector3.ZERO
			for j in influences:
				var at := i * influences + j
				if part.weights[at] > 0.0: v += (poses[part.joints[at]] * part.vertices[i]) * part.weights[at]
			vertices[i] = v
		for t in range(0,part.indices.size(),3):
			var p := vertices[part.indices[t]]
			var q := vertices[part.indices[t+1]]
			var r := vertices[part.indices[t+2]]
			for offset: Vector3 in [Vector3.ZERO, radial, -radial, other, -other]:
				if Geometry3D.segment_intersects_triangle(a + offset, b + offset, p, q, r) != null: return true
	return false


func run() -> void:
	var state := root.get_node("EmberExploreProgress") as EmberExploreState
	state.persistence_enabled = false
	if not state.reset_new_game():
		quit(1)
		return
	var actor := EmberPlayer.new()
	actor.tile_size = 1.0
	actor.progress_state = state
	root.add_child(actor)
	actor.set_physics_process(false)
	actor.controlled_hero_id = "mira"
	actor._refresh_active_visual()
	var visual := actor._hoshi_visual as Visual
	if visual == null:
		actor.free()
		quit(1)
		return
	visual.set_process(false)
	var runtime := visual.animation_runtime
	var rig: Skeleton3D = visual.skeleton
	rig.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	var parts := skirt_surfaces(visual.avatar)
	var fits: Dictionary = Actors.read().held_fits_for("mira")
	var pairs := []
	for side in ["L", "R"]:
		for link in [["UpperLeg", "LowerLeg"], ["LowerLeg", "Foot"]]:
			pairs.append([rig.find_bone("J_Bip_%s_%s" % [side, link[0]]), rig.find_bone("J_Bip_%s_%s" % [side, link[1]])])
	var error := runtime.play(&"staff_draw")
	if not error.is_empty():
		push_error(error)
		actor.free()
		quit(1)
		return
	visual.motion.play(visual._select_motion())
	for frame in ceili(runtime.library.get_animation("staff_draw").length * 60.0) + 5:
		visual.motion.advance(1.0 / 60.0)
		rig.advance(1.0 / 60.0)
		await process_frame
	var ok: bool = parts.size() >= 2 and runtime.active_id == "staff" and runtime.stance.get("id") == &"staff_held"
	for trial in ["original_run", "walk", "jog", "run"]:
		visual.speed_mps = {"walk":1.1, "jog":2.6}.get(trial, 4.2)
		var ctx := visual.animation_context()
		ok = ok and ctx == (&"walk" if trial == "walk" else &"run")
		runtime.held_motion_fits = {} if trial == "original_run" else fits
		runtime.set_context(ctx)
		var clip := visual._select_motion()
		if trial in ["jog", "run"]: ok = ok and clip.trim_suffix("_stowed") == trial
		visual.motion.play(clip)
		var count := maxi(36, ceili(visual.motion.get_animation(clip).length * 60.0))
		var butt := runtime.item.find_child("Butt", true, false) as Node3D
		var collar := runtime.item.find_child("Collar", true, false) as Node3D
		var metrics := {"frame":0, "sampled":0, "hits":0, "leg":INF}
		var measure := func():
			if metrics.frame < 60: return
			var a := butt.global_position
			var b := collar.global_position
			for pair in pairs:
				var points := Geometry3D.get_closest_points_between_segments(a, b, rig.to_global(rig.get_bone_global_pose(pair[0]).origin), rig.to_global(rig.get_bone_global_pose(pair[1]).origin))
				metrics.leg = minf(metrics.leg, points[0].distance_to(points[1]))
			if (metrics.frame - 60) % 3 == 0:
				metrics.sampled += 1
				if hits_skirt(parts, a, b): metrics.hits += 1
		rig.skeleton_updated.connect(measure)
		for frame in 61 + count:
			metrics.frame = frame
			visual.motion.advance(1.0 / 60.0)
			rig.advance(1.0 / 60.0)
			await process_frame
		rig.skeleton_updated.disconnect(measure)
		print("Held fit ", trial, " · ", clip, " · ", metrics, " · skirt surfaces ", parts.size())
		if trial != "original_run": ok = ok and metrics.sampled >= 10 and metrics.hits == 0 and metrics.leg > 0.085
	var prior := runtime._held_fit_degrees
	visual.speed_mps = 0.0
	runtime.set_context(visual.animation_context())
	visual.motion.play(visual._select_motion())
	for frame in 61:
		visual.motion.advance(1.0 / 60.0)
		rig.advance(1.0 / 60.0)
		await process_frame
		if frame == 0: ok = ok and runtime._held_fit_degrees.length() < prior.length() and runtime._held_fit_degrees.length() > prior.length() * 0.65
	ok = ok and runtime._held_fit_degrees.length() < 0.01
	print("Held fit · run to stand ", prior, " -> ", runtime._held_fit_degrees)
	actor.free()
	quit(0 if ok else 1)
