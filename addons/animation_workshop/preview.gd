@tool
extends Node3D
const Profile=preload("profile.gd")
const Runtime=preload("runtime.gd")
var avatar:Node3D
var motion:AnimationPlayer
var skeleton:Skeleton3D
var assignments:Runtime
var library:AnimationLibrary
var context:=&"stand"
var player_path:NodePath
var skeleton_path:NodePath

func prepare_source(source:AnimationLibrary)->Dictionary:
	var error:=Profile.source_error(source)
	if not error.is_empty():return {"error":error}
	var profile:=Profile.read(source)
	if is_instance_valid(avatar) and library!=null and Profile.read(library).get("scene")==profile.scene:
		return {"error":Profile.validate(source,skeleton),"avatar":null}
	var packed:=load(profile.scene) as PackedScene
	if packed==null or not packed.can_instantiate():return {"error":"Модель выбранного профиля не является сценой."}
	var model=packed.instantiate()
	var skeletons:=model.find_children("*","Skeleton3D",true,false)
	if not model is Node3D or not model.get_node_or_null("Motion") is AnimationPlayer or skeletons.is_empty():
		model.free();return {"error":"Модели профиля нужны AnimationPlayer Motion и скелет мастерской."}
	error=Profile.validate(source,skeletons[0])
	if not error.is_empty():model.free();return {"error":error}
	return {"error":"","avatar":model}

func open(source:AnimationLibrary,prepared:Dictionary={})->String:
	var profile:=Profile.read(source)
	var same:bool=is_instance_valid(avatar) and library!=null and Profile.read(library).get("scene")==profile.get("scene","")
	if prepared.is_empty() or (not same and not is_instance_valid(prepared.get("avatar"))):prepared=prepare_source(source)
	if not str(prepared.get("error","")).is_empty():return prepared.error
	var next_avatar=prepared.get("avatar")
	if same and is_instance_valid(next_avatar):next_avatar.free()
	var previous_context:=context
	var phase:=motion.current_animation_position/maxf(.001,motion.current_animation_length) if same and motion.is_playing() else 0.0
	if not same:
		if is_instance_valid(avatar):remove_child(avatar);avatar.queue_free()
		avatar=next_avatar;add_child(avatar)
	elif is_instance_valid(assignments):
		assignments.clear_items()
		assignments.get_parent().remove_child(assignments);assignments.queue_free()
	library=source
	skeleton=avatar.find_children("*","Skeleton3D",true,false)[0]
	preload("humanoid_clavicles.gd").install(skeleton)
	motion=avatar.get_node("Motion")
	motion.stop()
	if motion.has_animation_library(&""):motion.remove_animation_library(&"")
	motion.add_animation_library(&"",library)
	assignments=Runtime.new();skeleton.add_child(assignments)
	var error:=assignments.configure(library,avatar)
	if not error.is_empty():return error
	player_path=get_path_to(motion);skeleton_path=get_path_to(skeleton)
	set_context(previous_context if same and previous_context in Profile.supported(library) else &"stand")
	if same:motion.seek(phase*motion.current_animation_length,true)
	return ""

func set_context(value:StringName)->void:
	if library==null:return
	var profile:=Profile.read(library)
	if not profile.contexts.has(value) or not library.has_animation(profile.contexts[value]):return
	context=value;assignments.set_context(context)
	var clip:StringName=profile.contexts[value]
	if motion.current_animation==clip:return
	var phase:=motion.current_animation_position/maxf(.001,motion.current_animation_length) if motion.is_playing() else 0.0
	motion.play(clip,.15);motion.seek(phase*library.get_animation(clip).length,true)

func copy_playback_from(previous: Node3D) -> void:
	set_context(previous.context)
	var clip: StringName = previous.motion.assigned_animation
	if motion.has_animation(clip):
		motion.play(clip)
		motion.seek(previous.motion.current_animation_position, true)
		if not previous.motion.is_playing(): motion.pause()
	assignments.copy_preview_state(previous.assignments)
