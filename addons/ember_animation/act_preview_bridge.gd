@tool
extends RefCounted
## Published ACT appearance shared by the workshop and the game rig.

const ReviewSet = preload("res://addons/animation_workshop/review_set.gd")
const Profile = preload("res://addons/animation_workshop/profile.gd")
const Hair = preload("res://scripts/ember_act_hair.gd")
const BINDING := &"act_appearance_binding"
static var _scene_revisions := {}


static func appearance_directory(scene_path: String) -> String:
	return ProjectSettings.globalize_path(Profile.USER_DIR.path_join("act").path_join(scene_path.sha256_text()))


static func appearance_path(scene_path: String) -> String:
	return appearance_directory(scene_path).path_join("appearance.glb")


static func publish(candidate: String, path: String) -> Error:
	var revision := path.get_basename() + ".revision"
	var pending := revision + ".pending"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	file.store_string("%s-%s" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()])
	file.close()
	var error := DirAccess.rename_absolute(candidate, path)
	if error != OK or DirAccess.rename_absolute(pending, revision) != OK:
		DirAccess.remove_absolute(pending)
	return error


static func revision(path: String) -> String:
	if not FileAccess.file_exists(path): return ""
	var stamp := path.get_basename() + ".revision"
	var written := str(FileAccess.get_modified_time(path))
	return written + ":" + FileAccess.get_file_as_string(stamp) if FileAccess.file_exists(stamp) else written


static func load_visual(path: String) -> Node3D:
	if path.is_empty() or not FileAccess.file_exists(path): return null
	if path.get_extension() == "scn":
		var current := revision(path)
		var cache := ResourceLoader.CACHE_MODE_REUSE
		if _scene_revisions.get(path, "") != current:
			cache = ResourceLoader.CACHE_MODE_REPLACE_DEEP
		var scene := ResourceLoader.load(path, "PackedScene", cache) as PackedScene
		if scene != null: _scene_revisions[path] = current
		return scene.instantiate() as Node3D if scene != null else null
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK: return null
	var node := document.generate_scene(state) as Node3D
	if node == null: return null
	if ReviewSet.skeleton_in(node) == null:
		node.free()
		return null
	return node


static func bone_matches(source: Skeleton3D, target: Skeleton3D) -> Array:
	if source == null or target == null: return []
	for bone: String in Profile.ROLES.values():
		if target.find_bone(bone) < 0 or source.find_bone(bone) < 0: return []
	var matches := []
	for target_index in target.get_bone_count():
		var name := target.get_bone_name(target_index)
		var source_index := source.find_bone(name)
		if source_index < 0: continue
		var source_parent := ReviewSet._parent_name(source, source_index)
		var target_parent := ReviewSet._parent_name(target, target_index)
		if source_parent != target_parent:
			if String(name).begins_with("J_Bip_"): return []
			continue
		var source_rest := source.get_bone_rest(source_index)
		var target_rest := target.get_bone_rest(target_index)
		matches.append([source_index, target_index, source_rest, target_rest])
	return matches


static func _model_frame(node: Node3D, root: Node3D) -> Transform3D:
	var frame := Transform3D.IDENTITY
	var cursor := node
	while cursor != null and cursor != root:
		frame = cursor.transform * frame
		cursor = cursor.get_parent() as Node3D
	return frame


static func native_links(model: Node3D, visual: Node3D, source: Skeleton3D, target: Skeleton3D) -> Array:
	if source == null or target == null or source.get_bone_count() != target.get_bone_count(): return []
	var source_frame := _model_frame(source, model)
	var target_frame := visual.transform * _model_frame(target, visual)
	var links := []
	for index in target.get_bone_count():
		var name := target.get_bone_name(index)
		var from := source.find_bone(name)
		if from < 0 or ReviewSet._parent_name(source, from) != ReviewSet._parent_name(target, index): return []
		var rest := source.get_bone_global_rest(from)
		var mapped := target.get_bone_global_rest(index)
		var location := source_frame * rest.origin
		if location.distance_to(target_frame * mapped.origin) > 0.001 * maxf(1.0, location.length()): return []
		links.append([from, rest.affine_inverse(), mapped])
	return links


static func apply_native(model: Node3D, model_path := "") -> void:
	if model == null or model.has_meta(BINDING): return
	if model_path.is_empty(): model_path = model.scene_file_path
	if model_path.is_empty(): return
	var characters = preload("res://scripts/ember_character_library.gd")
	var visual := load_visual(characters.appearance_path(characters.native_id(model_path)))
	if visual == null: return
	if visual.get_meta("ember_native_rig", false) != true or visual.get_meta("ember_source_model", "") != model_path or not attach(model, visual):
		visual.free()


static func attach(model: Node3D, visual: Node3D, source: Skeleton3D = null, original_meshes: Array = [], parts: Array = []) -> bool:
	var old: Dictionary = model.get_meta(BINDING, {})
	if source == null: source = old.get("source") if not old.is_empty() else ReviewSet.skeleton_in(model)
	var target := ReviewSet.skeleton_in(visual)
	var native: bool = visual.get_meta("ember_native_rig", false)
	var matches := native_links(model, visual, source, target) if native else bone_matches(source, target)
	if matches.is_empty(): return false
	var source_frame := _model_frame(source, model)
	var target_frame := visual.transform * _model_frame(target, visual)
	var originals: Dictionary = old.get("visibility", {}) if not old.is_empty() else {}
	if old.is_empty():
		# Runtime passes its authored render meshes before it creates equipment.
		var meshes := original_meshes if not original_meshes.is_empty() else model.find_children("*", "MeshInstance3D", true, false)
		for mesh: MeshInstance3D in meshes:
			if not parts.is_empty() and String(mesh.name) not in parts: continue
			originals[mesh] = mesh.visible
			mesh.hide()
	else:
		var previous: Node3D = old.visual
		source.skeleton_updated.disconnect(old.transfer)
		model.remove_child(previous)
		previous.queue_free()
	model.add_child(visual)
	model.set_meta("act_preview_visual", visual)
	if not native: Hair.attach_exported(visual, target)
	var joints := [] if native else _joint_rules(visual, target)
	var target_inverse := target_frame.affine_inverse()
	var target_to_rest := source_frame.affine_inverse() * target_frame
	var poses: Array[Transform3D] = []
	if native: poses.resize(matches.size())
	var transfer := func():
		if not is_instance_valid(target): return
		if native:
			var source_to_target := target_inverse * _model_frame(source, model)
			for index in matches.size():
				var link: Array = matches[index]
				var pose: Transform3D = source_to_target * source.get_bone_global_pose(link[0]) * link[1] * target_to_rest * link[2]
				var parent := target.get_bone_parent(index)
				poses[index] = pose
				target.set_bone_pose(index, pose if parent < 0 else poses[parent].affine_inverse() * pose)
			return
		for link in matches:
			var from := int(link[0])
			var to := int(link[1])
			var original: Transform3D = link[2]
			var bind: Transform3D = link[3]
			var change := original.affine_inverse() * source.get_bone_pose(from)
			target.set_bone_pose(to, bind * change)
		_apply_joints(target, joints)
	source.skeleton_updated.connect(transfer)
	model.set_meta(BINDING, {"source":source, "visual":visual, "transfer":transfer, "visibility":originals})
	transfer.call()
	return true


static func detach(model: Node3D) -> void:
	var old: Dictionary = model.get_meta(BINDING, {})
	if old.is_empty(): return
	old.source.skeleton_updated.disconnect(old.transfer)
	model.remove_child(old.visual)
	old.visual.queue_free()
	for mesh: MeshInstance3D in old.visibility:
		if is_instance_valid(mesh): mesh.visible = old.visibility[mesh]
	model.remove_meta(BINDING)
	model.remove_meta("act_preview_visual")


static func _joint_rules(model: Node3D, skeleton: Skeleton3D) -> Array:
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	var rules := {}
	for mesh in meshes:
		var extras: Dictionary = mesh.get_meta("extras", {})
		if extras.has("act_joint_pose_rules"):
			var value: Variant = JSON.parse_string(extras["act_joint_pose_rules"])
			if value is Dictionary: rules.merge(value)
	var bindings := []
	for key in rules:
		var rule: Dictionary = rules[key]
		var index := skeleton.find_bone(rule["bone"])
		if index < 0: continue
		var blend_shapes := []
		for mesh: MeshInstance3D in meshes:
			var shape := mesh.find_blend_shape_by_name(key)
			if shape >= 0: blend_shapes.append([mesh, shape])
		if blend_shapes.is_empty(): continue
		var axis_model: Array = rule["axis_model"]
		var axis := Vector3(axis_model[0], axis_model[2], -axis_model[1])
		axis = skeleton.get_bone_global_rest(index).basis.orthonormalized().inverse() * axis
		bindings.append([index, axis.normalized(), rule, blend_shapes])
	return bindings


static func _apply_joints(skeleton: Skeleton3D, bindings: Array) -> void:
	for binding in bindings:
		var index: int = binding[0]
		var rule: Dictionary = binding[2]
		var rest := skeleton.get_bone_rest(index).basis.orthonormalized().get_rotation_quaternion()
		var delta := (rest.inverse() * skeleton.get_bone_pose_rotation(index)).normalized()
		if delta.w < 0: delta = -delta
		var component := Vector3(delta.x, delta.y, delta.z).dot(binding[1])
		var value: float
		if rule.mode == "roll":
			value = float(rule.sign) * 2.0 * atan2(component, delta.w) / float(rule.peak)
		else:
			if rule.mode == "positive": component = maxf(0.0, component)
			value = pow(component / sin(0.5 * float(rule.peak)), 2.0)
		var weight := float(rule.gain) * clampf(value, 0.0, 1.0)
		for pair in binding[3]:
			(pair[0] as MeshInstance3D).set_blend_shape_value(pair[1], weight)
