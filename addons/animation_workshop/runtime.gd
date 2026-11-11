@tool
extends SkeletonModifier3D
## A pose layer of the existing visual. Never advances/seeks its locomotion player.
const Action=preload("action.gd")
const Profile=preload("profile.gd")
signal marker_reached(marker:StringName,action:StringName)
signal diagnostic(message:String)
var library:AnimationLibrary
var profile:Dictionary
var actor_root:Node3D
var context:=&"stand"
var occupied:=PackedStringArray()
var stance:Dictionary={}
var retiring_stances:Array[Dictionary]=[]
var actions:Array[Dictionary]=[]
var item:Node3D
var item_id:=""
var grip_id:="right"
var holster_id:="back"
var attached:=false
var contact_error_mm:=0.0
var handoff_error_mm:=0.0
var last_error:=""

func configure(source:AnimationLibrary,root:Node3D)->String:
	var error:=Profile.validate(source,get_skeleton())
	if not error.is_empty():return error
	library=source;profile=Profile.read(source);actor_root=root
	return ""

func set_context(value:StringName,busy:PackedStringArray=PackedStringArray())->void:
	context=value;occupied=busy
	for layer in actions:
		if not _allowed(layer.data):_cancel(layer)

func _allowed(data:Dictionary)->bool:
	if context not in data.contexts:return false
	if context!=&"stand" and data.get("protect_support",true) and Profile.contains_support(data.bones,profile.rig):return false
	if attached and data.get("weapon","").is_empty() and profile.grips[grip_id].bone in data.bones:return false
	if attached and data.get("weapon","").is_empty() and not stance.is_empty():
		for role in ["leftHand","rightHand"]:
			var hand:String=profile.rig.roles.get(role,"")
			if hand in stance.data.bones and hand in data.bones:return false
	for side in occupied:
		var role: String = "leftHand" if side=="left_arm" else "rightHand"
		if profile.rig.roles.get(role,"") in data.bones:return false
	return true

func _layer(id:StringName)->Dictionary:
	var clip:=library.get_animation(id)
	return {"id":id,"clip":clip,"data":Action.settings(clip),"seconds":0.0,"cancel":-1.0,"cancel_weight":0.0,"events":{},"weight":0.0}

func set_stance(id:StringName)->String:
	if id.is_empty():
		if not stance.is_empty():_cancel(stance)
		return ""
	if not library.has_animation(id):return "Стойка не найдена."
	var clip:=library.get_animation(id);var data:=Action.settings(clip)
	var error:=Action.validate(clip,get_skeleton())
	if not error.is_empty():return error
	if data.get("role")!="stance":return "Для стойки выбери движение с ролью «Стойка»."
	if not _allowed(data):return "Стойка недоступна в текущем контексте или занимает опоры/занятую руку."
	var binding_error:=_select_binding(data)
	if not binding_error.is_empty():return binding_error
	if not stance.is_empty():
		_cancel(stance);retiring_stances.append(stance)
	stance=_layer(id)
	return ""

func play(id:StringName)->String:
	if not library.has_animation(id):return "Действие не найдено."
	var clip:=library.get_animation(id);var data:=Action.settings(clip)
	var error:=Action.validate(clip,get_skeleton())
	if not error.is_empty():return error
	if data.get("role")!="action":return set_stance(id)
	if not _allowed(data):return "Недоступно: проверь контекст, занятые руки и защиту опор. Полное тело запускается стоя."
	for layer in actions:
		if layer.cancel>=0.0:continue
		if _overlap(layer.data.bones,data.bones):
			if data.priority<=layer.data.priority:return "Эти кости уже заняты действием с таким же или большим приоритетом."
	var binding_error:=_select_binding(data)
	if not binding_error.is_empty():return binding_error
	for layer in actions:
		if _overlap(layer.data.bones,data.bones):_cancel(layer)
	actions.append(_layer(id))
	return ""

func _overlap(a:PackedStringArray,b:PackedStringArray)->bool:
	for bone in a:
		if bone in b:return true
	return false

func cancel(id:StringName=&"")->void:
	for layer in actions:
		if id.is_empty() or layer.id==id:_cancel(layer)

func _cancel(layer:Dictionary)->void:
	if layer.cancel<0.0:layer.cancel=0.0;layer.cancel_weight=layer.weight

func _select_binding(data:Dictionary)->String:
	var selected:String=data.get("weapon","")
	if selected.is_empty():return ""
	if data.get("slot","") in ["cast","strike","guard","held"] and (not attached or item_id!=selected):return "Сначала возьми этот предмет движением с маркером «Взять»."
	if selected!=item_id:
		if attached:return "Сначала убери текущий предмет через release."
		var error:=select_item(selected,data.get("grip","right"),data.get("holster","back"))
		if not error.is_empty():return error
	grip_id=data.get("grip","right");holster_id=data.get("holster","back")
	return ""

func select_item(id:String,grip:String="right",holster:String="back")->String:
	if attached and id!=item_id:return "Сначала убери предмет."
	if not id.is_empty() and (not profile.items.has(id) or not profile.grips.has(grip) or not profile.holsters.has(holster)):return "Предмет или сохранённое крепление не совместимы с профилем."
	if is_instance_valid(item):item.get_parent().remove_child(item);item.queue_free()
	item=null;item_id=id;grip_id=grip;holster_id=holster;attached=false
	if id.is_empty():return ""
	item=(load(profile.items[id].scene) as PackedScene).instantiate();item.name="WorkshopItem";actor_root.add_child(item)
	_update_item()
	return ""

func _sample(layer:Dictionary,dt:float,is_stance:bool)->void:
	var clip:Animation=layer.clip;var data:Dictionary=layer.data
	if layer.cancel>=0.0:
		layer.cancel+=maxf(0,dt)
		layer.weight=layer.cancel_weight*(1.0-smoothstep(0.0,maxf(.001,data.fade_out),layer.cancel))
	else:
		layer.seconds+=maxf(0,dt)
		var enter:=1.0 if data.fade_in<=0 else smoothstep(0,data.fade_in,layer.seconds)
		var leave:=1.0 if is_stance or data.fade_out<=0 or not data.get("next_stance","").is_empty() else 1.0-smoothstep(clip.length-data.fade_out,clip.length,layer.seconds)
		layer.weight=enter*leave
	var at:float=fposmod(layer.seconds,clip.length) if is_stance and clip.loop_mode!=Animation.LOOP_NONE else clampf(layer.seconds,0,clip.length)
	var sk:=get_skeleton()
	for track in clip.get_track_count():
		if not clip.track_is_enabled(track):continue
		var path:=clip.track_get_path(track)
		if path.get_subname_count()!=1 or String(path.get_subname(0)) not in data.bones:continue
		var bone:=sk.find_bone(path.get_subname(0))
		match clip.track_get_type(track):
			Animation.TYPE_ROTATION_3D:sk.set_bone_pose_rotation(bone,sk.get_bone_pose_rotation(bone).slerp(clip.rotation_track_interpolate(track,at),layer.weight))
			Animation.TYPE_POSITION_3D:sk.set_bone_pose_position(bone,sk.get_bone_pose_position(bone).lerp(clip.position_track_interpolate(track,at),layer.weight))
			Animation.TYPE_SCALE_3D:sk.set_bone_pose_scale(bone,sk.get_bone_pose_scale(bone).lerp(clip.scale_track_interpolate(track,at),layer.weight))

func _events(layer:Dictionary)->void:
	if layer.cancel>=0.0:return
	var clip:Animation=layer.clip
	for marker in clip.get_marker_names():
		if layer.events.has(marker) or layer.seconds<clip.get_marker_time(marker):continue
		layer.events[marker]=true
		if marker in [&"grip",&"release"] and is_instance_valid(item):
			var before:=item.global_transform
			attached=marker==&"grip"
			_update_item()
			handoff_error_mm=before.origin.distance_to(item.global_position)*1000.0
			if handoff_error_mm>5.0:
				last_error="На маркере %s крепления расходятся на %.1f мм. Исправь контакт в клипе."%[marker,handoff_error_mm]
				diagnostic.emit(last_error)
		marker_reached.emit(marker,layer.id)

func _finished(layer:Dictionary,is_stance:bool)->bool:
	return (layer.cancel>=0.0 and layer.cancel>=maxf(.001,layer.data.fade_out)) or (not is_stance and layer.seconds>=layer.clip.length)

func _process_modification_with_delta(dt:float)->void:
	if library==null:return
	for old in retiring_stances:_sample(old,dt,true)
	retiring_stances=retiring_stances.filter(func(old):return not _finished(old,true))
	if not stance.is_empty():
		if _allowed(stance.data):_sample(stance,dt,true)
		elif stance.cancel<0.0:_cancel(stance)
		else:_sample(stance,dt,true)
	for layer in actions:_sample(layer,dt,false)
	_update_item()
	if not stance.is_empty():_events(stance)
	for layer in actions:_events(layer)
	var next:=""
	for index in range(actions.size()-1,-1,-1):
		var layer:=actions[index]
		if _finished(layer,false):
			if layer.cancel<0.0:next=layer.data.get("next_stance","")
			elif actions.size()==1:
				if layer.data.get("slot")=="equip" and attached:next=layer.data.get("next_stance","")
				elif layer.data.get("slot")=="unequip" and not attached:next="@base"
			actions.remove_at(index)
	if not stance.is_empty() and _finished(stance,true):stance={}
	if next=="@base":stance={}
	elif not next.is_empty():
		set_stance(next)
		if not stance.is_empty():stance.seconds=stance.data.fade_in

func _update_item()->void:
	if not is_instance_valid(item):return
	var sk:=get_skeleton()
	var binding:Dictionary=profile.grips[grip_id] if attached else profile.holsters[holster_id]
	var bone:=sk.find_bone(binding.bone)
	var contact:Transform3D=profile.items[item_id].primary
	var target:Transform3D=sk.global_transform*sk.get_bone_global_pose(bone)*binding.frame
	item.global_transform=target*contact.affine_inverse()
	contact_error_mm=target.origin.distance_to((item.global_transform*contact).origin)*1000.0
