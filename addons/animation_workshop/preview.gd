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

func open(source:AnimationLibrary)->String:
	var profile:=Profile.read(source)
	if not ResourceLoader.exists(profile.get("scene","")):return "Не найдена модель профиля."
	var same:bool=is_instance_valid(avatar) and library!=null and Profile.read(library).get("scene")==profile.scene
	var previous_context:=context
	var phase:=motion.current_animation_position/maxf(.001,motion.current_animation_length) if same and motion.is_playing() else 0.0
	if not same:
		if is_instance_valid(avatar):remove_child(avatar);avatar.queue_free()
		avatar=(load(profile.scene) as PackedScene).instantiate();add_child(avatar)
	elif is_instance_valid(assignments):
		if is_instance_valid(assignments.item):assignments.item.get_parent().remove_child(assignments.item);assignments.item.queue_free()
		assignments.get_parent().remove_child(assignments);assignments.queue_free()
	library=source
	skeleton=avatar.find_children("*","Skeleton3D",true,false)[0]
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
