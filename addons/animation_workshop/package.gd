@tool
extends RefCounted
## Derived exchange format, never a second editable library. Metres, Y up,
## quaternion xyzw; tracks are local bone transforms and markers are seconds.
const Profile=preload("profile.gd")
const Action=preload("action.gd")
const TYPES={Animation.TYPE_POSITION_3D:"translation",Animation.TYPE_ROTATION_3D:"rotation",Animation.TYPE_SCALE_3D:"scale"}

static func encode(value:Variant)->Variant:
	if value is Transform3D:return {"$type":"transform","basis":[encode(value.basis.x),encode(value.basis.y),encode(value.basis.z)],"origin":encode(value.origin)}
	if value is Vector3:return {"$type":"vector3","value":[value.x,value.y,value.z]}
	if value is Quaternion:return {"$type":"quaternion","value":[value.x,value.y,value.z,value.w]}
	if value is PackedStringArray:return {"$type":"strings","value":Array(value)}
	if value is Dictionary:
		var result:={}
		for key in value:result[String(key)]=encode(value[key])
		return result
	if value is Array:
		var result:=[]
		for item in value:result.append(encode(item))
		return result
	return value

static func decode(value:Variant)->Variant:
	if value is Dictionary:
		match value.get("$type",""):
			"vector3":return Vector3(value.value[0],value.value[1],value.value[2])
			"quaternion":return Quaternion(value.value[0],value.value[1],value.value[2],value.value[3])
			"transform":return Transform3D(Basis(decode(value.basis[0]),decode(value.basis[1]),decode(value.basis[2])),decode(value.origin))
			"strings":return PackedStringArray(value.value)
		var result:={}
		for key in value:result[key]=decode(value[key])
		# JSON numbers do not preserve int tags, but assignment priority is integral.
		for key in ["version","priority"]:
			if result.has(key):result[key]=int(result[key])
		return result
	if value is Array:
		var result:=[]
		for item in value:result.append(decode(item))
		return result
	return value

static func _copy_tree(source:String,target:String)->Error:
	DirAccess.make_dir_recursive_absolute(target)
	for file in DirAccess.get_files_at(source):
		if file.ends_with(".uid") or file.ends_with(".import"):continue
		var error:=DirAccess.copy_absolute(source.path_join(file),target.path_join(file))
		if error!=OK:return error
	for directory in DirAccess.get_directories_at(source):
		var error:=_copy_tree(source.path_join(directory),target.path_join(directory))
		if error!=OK:return error
	return OK

static func export_library(library:AnimationLibrary,directory:String)->String:
	if not DirAccess.get_files_at(directory).is_empty() or not DirAccess.get_directories_at(directory).is_empty():return "Для переноса выбери новую пустую папку."
	var profile:=Profile.read(library).duplicate(true)
	if profile.is_empty():return "У библиотеки нет профиля персонажа."
	var original_scene:String=profile.scene
	var actor_dir:="characters/"+String(profile.id)
	if _copy_tree(original_scene.get_base_dir(),directory.path_join(actor_dir))!=OK:return "Не удалось скопировать персонажа."
	var scene_file:=directory.path_join(actor_dir).path_join(original_scene.get_file())
	var scene_text:=FileAccess.get_file_as_string(scene_file)
	scene_text=scene_text.replace(original_scene.get_base_dir()+"/","./")
	FileAccess.open(scene_file,FileAccess.WRITE).store_string(scene_text)
	profile.scene=actor_dir.path_join(original_scene.get_file())
	for key in ["glb","rig"]:
		if profile.get("source",{}).has(key):profile.source[key]=actor_dir.path_join(String(profile.source[key]).get_file())
	DirAccess.make_dir_recursive_absolute(directory.path_join("items"))
	for id in profile.items:
		var path:String=profile.items[id].scene;var to:="items/"+String(id)+".tscn"
		if DirAccess.copy_absolute(path,directory.path_join(to))!=OK:return "Не удалось скопировать предмет."
		profile.items[id].scene=to
		profile.items[id].erase("item_fit_base")
	var document:={"format":"animation-workshop","version":1,"coordinates":"metres; Y up; quaternions xyzw; local bone transforms","profile":encode(profile),"clips":[]}
	for id in library.get_animation_list():
		var clip:=library.get_animation(id)
		var entry:={"id":String(id),"length":clip.length,"loop":clip.loop_mode!=Animation.LOOP_NONE,"assignment":encode(Action.settings(clip)),"markers":{},"tracks":[]}
		for marker in clip.get_marker_names():entry.markers[String(marker)]=clip.get_marker_time(marker)
		for track in clip.get_track_count():
			if not clip.track_is_enabled(track):continue
			var path:=clip.track_get_path(track);var type:=clip.track_get_type(track)
			if not TYPES.has(type) or path.get_subname_count()!=1:return "В клипе есть игровые дорожки. Сначала отдели их от переносимой анимации: "+String(id)
			var channel:={"bone":String(path.get_subname(0)),"target":String(path.get_concatenated_names()),"kind":TYPES[type],"interpolation":clip.track_get_interpolation_type(track),"keys":[]}
			for key in clip.track_get_key_count(track):channel.keys.append([clip.track_get_key_time(track,key),encode(clip.track_get_key_value(track,key))])
			entry.tracks.append(channel)
		document.clips.append(entry)
	FileAccess.open(directory.path_join("library.json"),FileAccess.WRITE).store_string(JSON.stringify(document," "))
	if _copy_tree("res://addons/animation_workshop",directory.path_join("addons/animation_workshop"))!=OK:return "Не удалось скопировать Godot-модуль."
	return ""

static func import_library(file:String)->AnimationLibrary:
	var document:Variant=JSON.parse_string(FileAccess.get_file_as_string(file))
	if not document is Dictionary or document.get("format")!="animation-workshop" or document.get("version")!=1:return null
	var library:=AnimationLibrary.new();var profile:Dictionary=decode(document.profile);var base:=file.get_base_dir()
	profile.scene=base.path_join(profile.scene)
	for key in ["glb","rig"]:
		if profile.get("source",{}).has(key):profile.source[key]=base.path_join(profile.source[key])
	for id in profile.items:profile.items[id].scene=base.path_join(profile.items[id].scene)
	library.set_meta(Profile.META,profile)
	for entry in document.clips:
		var clip:=Animation.new();clip.length=entry.length;clip.loop_mode=Animation.LOOP_LINEAR if entry.loop else Animation.LOOP_NONE
		for channel in entry.tracks:
			if channel.kind not in TYPES.values():return null
			var track:=clip.add_track(TYPES.find_key(channel.kind));clip.track_set_path(track,NodePath(channel.target+":"+channel.bone));clip.track_set_interpolation_type(track,int(channel.interpolation))
			for key in channel.keys:clip.track_insert_key(track,key[0],decode(key[1]))
		for marker in entry.markers:clip.add_marker(marker,entry.markers[marker])
		if not entry.assignment.is_empty():clip=Action.configure_general(clip,decode(entry.assignment))
		library.add_animation(entry.id,clip)
	return library
