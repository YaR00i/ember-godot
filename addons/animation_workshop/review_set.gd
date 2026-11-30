@tool
extends Resource
## A native clip source and its gameplay rig.

const PreviewModels = preload("preview_models.gd")
const Profile = preload("profile.gd")
const Import = preload("character_import.gd")

@export var title: String
@export_file("*.tres", "*.res") var library_path: String
@export_file("*.scn", "*.tscn") var editor_scene: String
@export var default_clip: StringName
@export var reference_pose: StringName
@export var default_model: String
@export var model_catalog: PreviewModels
@export var preview_setup: Script

static func skeleton_in(model: Node) -> Skeleton3D:
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	return skeletons[0] as Skeleton3D if skeletons.size() == 1 else null

func load_library() -> AnimationLibrary:
	return load(library_path) as AnimationLibrary if ResourceLoader.exists(library_path) else null

func load_model(model_id: String) -> PackedScene:
	var path: String = model_catalog.entries.get(model_id, "") if model_catalog != null else ""
	return load(path) as PackedScene if ResourceLoader.exists(path) else null

func library_for(model_id: String, source: AnimationLibrary, skeleton: Skeleton3D, skeleton_path: NodePath) -> AnimationLibrary:
	if model_id == default_model:
		return source.duplicate(true) as AnimationLibrary
	var base_scene := load_model(default_model)
	if base_scene == null:
		return null
	var base := base_scene.instantiate()
	var base_skeleton := skeleton_in(base)
	var motion := base.get_node_or_null("Motion") as AnimationPlayer
	var root := motion.get_node_or_null(motion.root_node) if motion != null else null
	if base_skeleton == null or root == null or root.get_path_to(base_skeleton) != skeleton_path:
		base.free()
		return null
	var copy := source.duplicate() as AnimationLibrary
	for id in source.get_animation_list():
		var adapted := _adapt_clip(source.get_animation(id), base_skeleton, skeleton, skeleton_path, skeleton_path)
		if adapted == null:
			base.free()
			return null
		copy.add_animation(id, adapted)
	base.free()
	return copy

static func profile_for(source: AnimationLibrary, base: Skeleton3D, base_path: NodePath, scene_path: String, model: Node3D, target: Skeleton3D = null) -> AnimationLibrary:
	if target == null: target = skeleton_in(model)
	var motion := model.get_node_or_null("Motion") as AnimationPlayer
	var root := motion.get_node_or_null(motion.root_node) if motion != null else null
	if target == null or root == null:
		return null
	var target_path := root.get_path_to(target)
	var current := Profile.read(source)
	var profile := current.duplicate(true)
	profile.scene = scene_path
	profile.rig = Profile.describe_rig(target)
	if profile.rig.roles != current.rig.roles:
		return null
	var view := source.duplicate() as AnimationLibrary
	for id in source.get_animation_list():
		var clip := _adapt_clip(source.get_animation(id), base, target, base_path, target_path)
		if clip == null:
			return null
		view.add_animation(id, clip)
	Import.adapt_bindings(profile, current, base, target, view)
	view.set_meta(Profile.META, profile)
	return view if Profile.validate(view, target).is_empty() else null

static func _adapt_clip(clip: Animation, base: Skeleton3D, target: Skeleton3D, source_path: NodePath, target_path: NodePath) -> Animation:
	# Keep the authored mask, interpolation, markers and non-skeletal channels.
	var copy := clip.duplicate() as Animation
	for track in range(copy.get_track_count() - 1, -1, -1):
		var track_path := copy.track_get_path(track)
		if track_path.get_subname_count() != 1 or track_path.get_concatenated_names() != String(source_path):
			continue
		var type := copy.track_get_type(track)
		if type not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			continue
		var bone := track_path.get_subname(0)
		var a := base.find_bone(bone)
		var b := target.find_bone(bone)
		# Older clips can key hair bones that only exist on the older model.
		if String(bone).begins_with("J_Sec_"):
			if b < 0 or (a >= 0 and _parent_name(base, a) != _parent_name(target, b)):
				copy.remove_track(track)
				continue
			if a < 0:
				copy.track_set_path(track, NodePath("%s:%s" % [target_path, bone]))
				continue
		if a < 0 or b < 0 or _parent_name(base, a) != _parent_name(target, b):
			return null
		copy.track_set_path(track, NodePath("%s:%s" % [target_path, bone]))
		var from := base.get_bone_rest(a)
		var to := target.get_bone_rest(b)
		match type:
			Animation.TYPE_POSITION_3D:
				for key in copy.track_get_key_count(track):
					var value: Vector3 = copy.track_get_key_value(track, key)
					copy.track_set_key_value(track, key, to.origin + (value - from.origin))
			Animation.TYPE_ROTATION_3D:
				var rest_delta := to.basis.get_rotation_quaternion() * from.basis.get_rotation_quaternion().inverse()
				for key in copy.track_get_key_count(track):
					var value: Quaternion = copy.track_get_key_value(track, key)
					copy.track_set_key_value(track, key, (rest_delta * value).normalized())
	return copy

static func _parent_name(skeleton: Skeleton3D, bone: int) -> StringName:
	var parent := skeleton.get_bone_parent(bone)
	return skeleton.get_bone_name(parent) if parent >= 0 else &""

