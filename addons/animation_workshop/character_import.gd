@tool
extends RefCounted
## Body Editor export adapter. The GLB and its adjacent rig/maps are one import.
const Character=preload("body_editor/character.gd")
const Profile=preload("profile.gd")

static func import_character(host:Node,glb:String,id:String,title:String,directory:String)->Dictionary:
	var rig_path:=glb.get_basename()+"_rig.json"
	if not FileAccess.file_exists(glb) or not FileAccess.file_exists(rig_path):return {"error":"Выбери GLB штатного экспорта вместе с соседним _rig.json и картами."}
	if not id.is_valid_identifier():return {"error":"Имя библиотеки: латинские буквы, цифры и подчёркивание."}
	var rig:Variant=JSON.parse_string(FileAccess.get_file_as_string(rig_path))
	if not rig is Dictionary or not rig.has_all(["skin","springs","blink_hide"]):return {"error":"Соседний _rig.json не соответствует экспорту редактора."}
	var document:=GLTFDocument.new();var state:=GLTFState.new()
	if document.append_from_file(glb,state)!=OK:return {"error":"Не удалось прочитать GLB."}
	var model:=document.generate_scene(state)
	var skeletons:=model.find_children("*","Skeleton3D",true,false)
	if skeletons.size()!=1 or model.find_child("SkinBaked",true,false)==null or model.find_child("Face",true,false)==null:
		model.free();return {"error":"Нужен штатный экспорт редактора: один скелет, SkinBaked и Face."}
	for bone in Profile.ROLES.values():
		if skeletons[0].find_bone(bone)<0:model.free();return {"error":"Отсутствует кость общего VRoid-профиля: "+bone}
	DirAccess.make_dir_recursive_absolute(directory)
	for file in DirAccess.get_files_at(glb.get_base_dir()):
		if file.begins_with(glb.get_file().get_basename()) and file.get_extension() in ["png","json","glb"]:
			var error:=DirAccess.copy_absolute(glb.get_base_dir().path_join(file),directory.path_join(file))
			if error!=OK:return {"error":"Не удалось скопировать комплект персонажа."}
	var character:=Character.new();character.name="Character"
	character.glb_path=directory.path_join(glb.get_file());character.rig_path=directory.path_join(rig_path.get_file())
	model.name="Model";character.add_child(model)
	host.add_child(character)
	var sk:Skeleton3D=character.skeleton
	var profile:={"version":1,"id":id,"title":title,"scene":directory.path_join("avatar.tscn"),"rig":Profile.describe_rig(sk),
		"contexts":{"stand":"idle","walk":"walk"},"items":{},"grips":{},"holsters":{},"walk_speed_mps":1.2,
		"source":{"format":"body_editor_lab","glb":character.glb_path,"rig":character.rig_path}}
	var indices:={}
	for role in profile.rig.roles:indices[role]=sk.find_bone(profile.rig.roles[role])
	# Neutral geometry/role metadata; each game adapts it to its visual owner.
	character.set_meta("rig_roles",indices)
	var bound:=AABB();var first:=true
	for mesh:MeshInstance3D in character.model.find_children("*","MeshInstance3D",true,false):
		var box:=mesh.transform*mesh.get_aabb()
		if first:bound=box;first=false
		else:bound=bound.merge(box)
	character.set_meta("character_height",bound.size.y)
	character.set_meta("character_floor",bound.position.y)
	character.set_meta("character_center",Vector3(bound.get_center().x,0,bound.get_center().z))
	var motion:=AnimationPlayer.new();motion.name="Motion";character.add_child(motion)
	motion.add_animation_library(&"",AnimationLibrary.new())
	# Springs are reconstructed from the rig, never packed twice.
	if is_instance_valid(character.springs):
		character.springs.get_parent().remove_child(character.springs);character.springs.free()
	for node in character.find_children("*","",true,false):
		# Skeleton3D creates this compatibility simulator internally. Serializing it
		# as an authored child duplicates it when the packed avatar is reopened.
		if node is PhysicalBoneSimulator3D:continue
		node.owner=character
	var packed:=PackedScene.new();var error:=packed.pack(character)
	if error==OK:error=ResourceSaver.save(packed,profile.scene)
	if error!=OK:character.queue_free();return {"error":"Не удалось сохранить модель для библиотеки."}
	return {"error":"","character":character,"profile":profile,"skeleton":sk,"path":character.get_path_to(sk)}

static func adapt_common(clip:Animation,source:Skeleton3D,target:Skeleton3D,path:NodePath)->Animation:
	# Same VRoid roles/topology: preserve rest-relative global orientation, but use
	# the target's limb lengths. This is not a foreign-rig retargeter.
	var result:=Animation.new();result.length=clip.length;result.loop_mode=clip.loop_mode
	var tracks:={};var source_tracks:={}
	for track in clip.get_track_count():
		var p:=clip.track_get_path(track)
		if p.get_subname_count()==1:source_tracks[str(p.get_subname(0))+":"+str(clip.track_get_type(track))]=track
	for bone in target.get_bone_count():
		var name:=target.get_bone_name(bone)
		if source.find_bone(name)<0:continue
		var rotation:=result.add_track(Animation.TYPE_ROTATION_3D);result.track_set_path(rotation,NodePath("%s:%s"%[path,name]))
		var position:=result.add_track(Animation.TYPE_POSITION_3D);result.track_set_path(position,NodePath("%s:%s"%[path,name]))
		tracks[bone]=[rotation,position]
	var hip_a:=source.find_bone("J_Bip_C_Hips");var hip_b:=target.find_bone("J_Bip_C_Hips")
	var ratio:=target.get_bone_global_rest(hip_b).origin.y/source.get_bone_global_rest(hip_a).origin.y
	for frame in int(ceil(clip.length*60))+1:
		var at:=minf(frame/60.0,clip.length);var source_global:Array[Quaternion]=[]
		for bone in source.get_bone_count():
			var rest:=source.get_bone_rest(bone);var key:=str(source.get_bone_name(bone))+":"+str(Animation.TYPE_ROTATION_3D)
			var q:=clip.rotation_track_interpolate(source_tracks[key],at) if source_tracks.has(key) else rest.basis.get_rotation_quaternion()
			var parent:=source.get_bone_parent(bone)
			source_global.append(source_global[parent]*q if parent>=0 else q)
		var target_global:Array[Quaternion]=[]
		for bone in target.get_bone_count():
			var from:=source.find_bone(target.get_bone_name(bone));var parent:=target.get_bone_parent(bone)
			var rest:=target.get_bone_rest(bone);var global_q:=target.get_bone_global_rest(bone).basis.get_rotation_quaternion()
			if from>=0:global_q=source_global[from]*source.get_bone_global_rest(from).basis.get_rotation_quaternion().inverse()*global_q
			target_global.append(global_q)
			if not tracks.has(bone):continue
			var local_q:=target_global[parent].inverse()*global_q if parent>=0 else global_q
			var position:=rest.origin
			if bone==hip_b:
				var key:="J_Bip_C_Hips:"+str(Animation.TYPE_POSITION_3D)
				if source_tracks.has(key):position+=(clip.position_track_interpolate(source_tracks[key],at)-source.get_bone_rest(from).origin)*ratio
			result.rotation_track_insert_key(tracks[bone][0],at,local_q.normalized())
			result.position_track_insert_key(tracks[bone][1],at,position)
	for marker in clip.get_marker_names():result.add_marker(marker,clip.get_marker_time(marker))
	return result

static func adapt_binding(value: Dictionary, source: Skeleton3D, target: Skeleton3D) -> Dictionary:
	var binding := value.duplicate(true)
	var bone: String = binding.bone
	var a:=source.get_bone_global_rest(source.find_bone(bone));var b:=target.get_bone_global_rest(target.find_bone(bone))
	var ratio:=1.0
	var reference:=bone.replace("Hand","Index1")
	if reference!=bone and source.find_bone(reference)>=0 and target.find_bone(reference)>=0:
		ratio=b.origin.distance_to(target.get_bone_global_rest(target.find_bone(reference)).origin)/maxf(.001,a.origin.distance_to(source.get_bone_global_rest(source.find_bone(reference)).origin))
	binding.frame=Transform3D(b.basis.inverse()*a.basis*binding.frame.basis,b.basis.inverse()*a.basis*binding.frame.origin*ratio)
	return binding

static func adapt_bindings(profile:Dictionary,source_profile:Dictionary,source:Skeleton3D,target:Skeleton3D,library:AnimationLibrary)->void:
	if source_profile.has("loadout"):profile.loadout=source_profile.loadout.duplicate(true)
	for key in ["primary_action","pickup_action"]:
		if source_profile.has(key):profile[key]=source_profile[key]
	for category in ["grips","holsters"]:
		profile[category]={}
		for key in source_profile[category]:
			profile[category][key]=adapt_binding(source_profile[category][key],source,target)
	# Derive a morphed character's holster from the authored contact pose. This
	# keeps marker handoff exact without hidden per-character offsets.
	for id in library.get_animation_list():
		var clip:=library.get_animation(id);var data:=Profile.Action.settings(clip)
		if data.get("slot")!="equip" or not clip.has_marker(&"grip"):continue
		var grip:String=data.get("grip","right");var holster:String=data.get("holster","back")
		if not profile.grips.has(grip) or not profile.holsters.has(holster) or profile.holsters[holster].get("authored",false):continue
		target.reset_bone_poses()
		for track in clip.get_track_count():
			var path:=clip.track_get_path(track)
			if path.get_subname_count()!=1:continue
			var bone:=target.find_bone(path.get_subname(0));var at:=clip.get_marker_time(&"grip")
			if bone<0:continue
			if clip.track_get_type(track)==Animation.TYPE_ROTATION_3D:target.set_bone_pose_rotation(bone,clip.rotation_track_interpolate(track,at))
			elif clip.track_get_type(track)==Animation.TYPE_POSITION_3D:target.set_bone_pose_position(bone,clip.position_track_interpolate(track,at))
		var hand:=target.get_bone_global_pose(target.find_bone(profile.grips[grip].bone))
		var parent:=target.get_bone_global_pose(target.find_bone(profile.holsters[holster].bone))
		var item:Dictionary=profile.items.get(data.get("weapon",""),{})
		var anchor:Transform3D=item.get("primary",Transform3D.IDENTITY)
		profile.holsters[holster].frame=parent.affine_inverse()*hand*profile.grips[grip].frame*anchor.affine_inverse()*item.get("stow",anchor)
	target.reset_bone_poses()
	var a:=source.get_bone_global_rest(source.find_bone("J_Bip_C_Hips")).origin.y
	var b:=target.get_bone_global_rest(target.find_bone("J_Bip_C_Hips")).origin.y
	profile.walk_speed_mps=source_profile.get("walk_speed_mps",1.2)*b/maxf(.01,a)

static func fit_holster(library:AnimationLibrary,id:String,sk:Skeleton3D)->Dictionary:
	var clip:=library.get_animation(id);var data:=Profile.Action.settings(clip)
	if data.get("weapon","").is_empty() or not clip.has_marker(&"grip"):return {"error":"Выбери доставание предмета с маркером «Взять»."}
	var next:=library.duplicate(true) as AnimationLibrary;var profile:=Profile.read(next)
	var old:Dictionary=profile.holsters[data.get("holster","back")]
	var saved:=[]
	for bone in sk.get_bone_count():saved.append(sk.get_bone_pose(bone))
	sk.reset_bone_poses()
	for track in clip.get_track_count():
		var path:=clip.track_get_path(track)
		if path.get_subname_count()!=1:continue
		var bone:=sk.find_bone(path.get_subname(0));var at:=clip.get_marker_time(&"grip")
		if bone<0:continue
		if clip.track_get_type(track)==Animation.TYPE_ROTATION_3D:sk.set_bone_pose_rotation(bone,clip.rotation_track_interpolate(track,at))
		elif clip.track_get_type(track)==Animation.TYPE_POSITION_3D:sk.set_bone_pose_position(bone,clip.position_track_interpolate(track,at))
	var grip:Dictionary=profile.grips[data.get("grip","right")]
	var item:Dictionary=profile.items[data.weapon]
	var frame:Transform3D=sk.get_bone_global_pose(sk.find_bone(old.bone)).affine_inverse()*sk.get_bone_global_pose(sk.find_bone(grip.bone))*grip.frame*item.primary.affine_inverse()*item.get("stow",item.primary)
	for bone in sk.get_bone_count():sk.set_bone_pose(bone,saved[bone])
	var mount_id:String=data.weapon+"_mount"
	profile.holsters[mount_id]={"bone":old.bone,"frame":frame,"title":"Крепление · "+profile.items[data.weapon].title}
	if profile.get("loadout",{}).has(data.weapon):profile.loadout[data.weapon].holster=mount_id
	for name in next.get_animation_list():
		var source:=next.get_animation(name);var assignment:=Profile.Action.settings(source)
		if assignment.get("weapon","")==data.weapon:
			assignment=assignment.duplicate(true);assignment.holster=mount_id;next.add_animation(name,Profile.Action.configure_general(source,assignment))
	next.set_meta(Profile.META,profile)
	return {"error":"","library":next}
