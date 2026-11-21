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
## Instances are visual state only. Inventory/equipment belongs to the host game.
var mounts:Dictionary={}
var active_id:=""
var equipped_item:=""
var equipment_bound:=false
var available_equipment:PackedStringArray=PackedStringArray()
var handoff_angle_deg:=0.0

func configure(source:AnimationLibrary,root:Node3D)->String:
	var error:=Profile.validate(source,get_skeleton())
	if not error.is_empty():return error
	library=source;profile=Profile.read(source).duplicate(true);actor_root=root
	for id in profile.get("loadout",{}):
		var binding:Dictionary=profile.loadout[id]
		if binding.get("visible",true):
			_ensure_item(id,binding.get("grip","right"),binding.get("holster","back"))
	return ""

func set_context(value:StringName,busy:PackedStringArray=PackedStringArray())->void:
	context=value;occupied=busy
	for layer in actions:
		if not _allowed(layer.data):_cancel(layer)
	if not active_id.is_empty() and not occupied.is_empty():
		var used:=PackedStringArray()
		var bone:String=profile.grips[mounts[active_id].grip].bone
		for side in ["left","right"]:
			if bone==profile.rig.roles.get(side+"Hand",""):used.append(side+"_arm")
		if not stance.is_empty() and stance.data.get("weapon","")==active_id:
			used.append_array(_hands(stance.data))
		if _overlap(used,occupied):
			for layer in actions:
				if layer.data.get("weapon","")==active_id:_cancel(layer)
			active_id=""
			if not stance.is_empty():_cancel(stance)
			_sync_selection();_update_item()

func _allowed(data:Dictionary)->bool:
	if context not in data.contexts:return false
	if context!=&"stand" and data.get("protect_support",true) and Profile.contains_support(data.bones,profile.rig):return false
	if attached and data.get("weapon","").is_empty() and profile.grips[grip_id].bone in data.bones:return false
	if attached and data.get("weapon","").is_empty() and not stance.is_empty():
		for role in ["leftHand","rightHand"]:
			var hand:String=profile.rig.roles.get(role,"")
			if hand in stance.data.bones and hand in data.bones:return false
	for side in occupied:
		if side in _hands(data):return false
	return true

func _hands(data:Dictionary)->PackedStringArray:
	var result:=PackedStringArray(data.get("hands",PackedStringArray()))
	for side in ["left_arm","right_arm"]:
		if _overlap(data.bones,profile.rig.groups.get(side,PackedStringArray())) and side not in result:result.append(side)
	var weapon:String=data.get("weapon","")
	if not weapon.is_empty():
		var bone:String=profile.grips.get(data.get("grip","right"),{}).get("bone","")
		for side in ["left","right"]:
			if bone==profile.rig.roles.get(side+"Hand","") and side+"_arm" not in result:result.append(side+"_arm")
	return result

func _layer(id:StringName)->Dictionary:
	var clip:=library.get_animation(id)
	return {"id":id,"clip":clip,"data":Action.settings(clip).duplicate(true),"seconds":0.0,"cancel":-1.0,"cancel_weight":0.0,"events":{},"weight":0.0}

func copy_preview_state(previous: SkeletonModifier3D) -> void:
	for id in previous.mounts:
		var mount: Dictionary = previous.mounts[id]
		_ensure_item(id,mount.grip,mount.holster)
	active_id=previous.active_id if mounts.has(previous.active_id) else ""
	item_id=previous.item_id if mounts.has(previous.item_id) else ""
	_sync_selection()
	_update_item()
	stance=_copy_preview_layer(previous.stance)
	actions.clear()
	for layer in previous.actions:
		var copy:=_copy_preview_layer(layer)
		if not copy.is_empty():actions.append(copy)
	retiring_stances.clear()
	for layer in previous.retiring_stances:
		var copy:=_copy_preview_layer(layer)
		if not copy.is_empty():retiring_stances.append(copy)

func _copy_preview_layer(previous:Dictionary)->Dictionary:
	if previous.is_empty() or not library.has_animation(previous.id):return {}
	var copy:=_layer(previous.id)
	for key in ["seconds","cancel","cancel_weight","weight"]:copy[key]=previous[key]
	copy.events=previous.events.duplicate()
	return copy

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
		if _overlap(layer.data.bones,data.bones) or _overlap(_hands(layer.data),_hands(data)):
			if data.priority<=layer.data.priority:return "Эти кости уже заняты действием с таким же или большим приоритетом."
	var binding_error:=_select_binding(data)
	if not binding_error.is_empty():return binding_error
	for layer in actions:
		if _overlap(layer.data.bones,data.bones) or _overlap(_hands(layer.data),_hands(data)):_cancel(layer)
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
	var game_id:String=profile.items.get(selected,{}).get("equipment_item","")
	if equipment_bound and not game_id.is_empty() and game_id!=equipped_item:return "Этот предмет не экипирован у выбранного героя."
	if data.get("slot","") in ["cast","strike","guard","held","unequip"] and active_id!=selected:return "Сначала возьми этот предмет движением с маркером «Взять»."
	if not active_id.is_empty() and active_id!=selected:return "Сначала убери текущий предмет через release."
	for layer in actions:
		if layer.cancel<0.0 and layer.data.get("slot")=="equip" and layer.data.get("weapon","")!=selected:return "Другой предмет уже достаётся."
	var error:=_ensure_item(selected,data.get("grip","right"),data.get("holster","back"))
	if not error.is_empty():return error
	item_id=selected;_sync_selection()
	return ""

func select_item(id:String,grip:String="right",holster:String="back")->String:
	if not active_id.is_empty() and id!=active_id:return "Сначала убери предмет."
	if id.is_empty():item_id="";_sync_selection();return ""
	var error:=_ensure_item(id,grip,holster)
	if not error.is_empty():return error
	if id!=active_id:mounts[id].grip=grip;mounts[id].holster=holster
	item_id=id;_sync_selection();_update_item()
	return ""

func _ensure_item(id:String,grip:String,holster:String)->String:
	if not id.is_empty() and (not profile.items.has(id) or not profile.grips.has(grip) or not profile.holsters.has(holster)):return "Предмет или сохранённое крепление не совместимы с профилем."
	if mounts.has(id):return ""
	var packed:=load(profile.items[id].scene) as PackedScene
	if packed==null:return "Не удалось открыть сцену предмета."
	var node:=packed.instantiate() as Node3D
	if node==null:return "Корень предмета должен быть Node3D."
	node.name="WorkshopItem_"+id;actor_root.add_child(node)
	mounts[id]={"node":node,"grip":grip,"holster":holster}
	_update_item()
	return ""

func _sync_selection()->void:
	if not active_id.is_empty():item_id=active_id
	item=mounts.get(item_id,{}).get("node")
	grip_id=mounts.get(item_id,{}).get("grip","right");holster_id=mounts.get(item_id,{}).get("holster","back")
	attached=not active_id.is_empty()

func clear_items()->void:
	for mount in mounts.values():
		if is_instance_valid(mount.node):mount.node.get_parent().remove_child(mount.node);mount.node.queue_free()
	mounts.clear();active_id="";item_id="";_sync_selection()

func sync_equipment(weapon_id:String,inventory:Dictionary={})->void:
	var available:=PackedStringArray([weapon_id])
	for id in inventory:
		if int(inventory[id])>0:available.append(id)
	available.sort()
	if equipment_bound and equipped_item==weapon_id and available_equipment==available:return
	available_equipment=available
	equipment_bound=true;equipped_item=weapon_id
	for layer in actions:
		var game_id:String=profile.items.get(layer.data.get("weapon",""),{}).get("equipment_item","")
		if not game_id.is_empty() and game_id!=weapon_id:_cancel(layer)
	if not active_id.is_empty():
		var game_id:String=profile.items[active_id].get("equipment_item","")
		if not game_id.is_empty() and game_id!=weapon_id:
			active_id=""
			if not stance.is_empty():_cancel(stance)
	_sync_selection();_update_item()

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
		var id:String=layer.data.get("weapon","")
		if marker in [&"grip",&"release"]:
			if id.is_empty() or not mounts.has(id):continue
			if marker==&"grip" and not active_id.is_empty() and active_id!=id:continue
			if marker==&"release" and active_id!=id:continue
			var node:Node3D=mounts[id].node
			var before:=node.global_transform
			mounts[id].grip=layer.data.get("grip","right");mounts[id].holster=layer.data.get("holster","back")
			active_id=id if marker==&"grip" else "";item_id=id;_sync_selection()
			_update_item()
			handoff_error_mm=before.origin.distance_to(node.global_position)*1000.0
			handoff_angle_deg=rad_to_deg(before.basis.orthonormalized().get_rotation_quaternion().angle_to(node.global_basis.orthonormalized().get_rotation_quaternion()))
			if handoff_error_mm>5.0 or handoff_angle_deg>5.0:
				last_error="%s · маркер %s: скачок %.1f мм / %.1f°. В Blender выставь руку и поворот предмета на этом кадре под выбранное крепление; либо явно перенастрой точку."%[id,marker,handoff_error_mm,handoff_angle_deg]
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
	var sk:=get_skeleton()
	for id in mounts:
		var mount:Dictionary=mounts[id];var node:Node3D=mount.node
		var game_id:String=profile.items[id].get("equipment_item","")
		node.visible=not equipment_bound or game_id.is_empty() or game_id in available_equipment
		var held:bool=id==active_id
		var binding:Dictionary=profile.grips[mount.grip] if held else profile.holsters[mount.holster]
		var bone:=sk.find_bone(binding.bone)
		var contact:Transform3D=profile.items[id].primary if held else profile.items[id].get("stow",profile.items[id].primary)
		var target:Transform3D=sk.global_transform*sk.get_bone_global_pose(bone)*binding.frame
		node.global_transform=target*contact.affine_inverse()
		if held:contact_error_mm=target.origin.distance_to((node.global_transform*contact).origin)*1000.0
