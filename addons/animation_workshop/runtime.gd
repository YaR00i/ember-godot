@tool
extends SkeletonModifier3D
## A pose layer of the existing visual. Never advances/seeks its locomotion player.
const Action=preload("action.gd")
const StanceBoundaries = preload("stance_boundaries.gd")
const Profile=preload("profile.gd")
signal marker_reached(marker:StringName,action:StringName)
signal diagnostic(message:String)
var base_stance_source: Callable
var held_motion_fits: Dictionary = {}
var _held_fit_degrees := Vector3.ZERO
var _motion_preview := &""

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
var item_fit: Dictionary = {}
var _preview_item := ""
var _preview_handoff: Dictionary = {}
var _preview_prop_pose: Dictionary = {}
const Regrip = preload("regrip.gd")
var aim_target := Vector3.INF
var aim_weight := 0.0
var active_id:=""
var equipped_item:=""
var starting_action: StringName
var equipped_visual := ""
var primary_slots: Dictionary = {}
var primary_windows: Dictionary = {}
var primary_transitions: Dictionary = {}
var _item_actions := {}
var equipment_bound:=false
var available_equipment:PackedStringArray=PackedStringArray()
var handoff_angle_deg:=0.0
var _activity_item := ""
var _activity_slot: StringName
var _before_activity := {}


func _enter_tree() -> void:
	# Prewarming can configure a detached rig. Its socket becomes world-space
	# only after the prepared visual is attached to the scene.
	_update_item.call_deferred()


func configure(source:AnimationLibrary,root:Node3D,initial_action: StringName = &"")->String:
	var error:=Profile.validate(source,get_skeleton())
	if not error.is_empty():return error
	library=source;profile=Profile.read(source).duplicate(true);actor_root=root
	if not get_skeleton().skeleton_updated.is_connected(_update_item):
		get_skeleton().skeleton_updated.connect(_update_item)
	for id in profile.get("loadout",{}):
		var binding:Dictionary=profile.loadout[id]
		if binding.get("visible",true):
			error = _ensure_item(id,binding.get("grip","right"),binding.get("holster","back"))
			if not error.is_empty(): return error
	_item_actions.clear()
	for clip_id in library.get_animation_list():
		var data := Action.settings(library.get_animation(clip_id))
		var prop := str(data.get("weapon", ""))
		var slot := str(data.get("slot", ""))
		if prop.is_empty() or slot.is_empty() or data.get("authored_slot", false): continue
		if not _item_actions.has(prop): _item_actions[prop] = {}
		if not _item_actions[prop].has(slot): _item_actions[prop][slot] = clip_id
	starting_action = initial_action
	if starting_action.is_empty(): return ""
	if not library.has_animation(starting_action): return "Не найден стартовый слот предмета: " + String(starting_action)
	var draw := Action.settings(library.get_animation(starting_action))
	if draw.get("slot") != "equip" or not profile.items.has(draw.get("weapon", "")):
		return "Для предмета при появлении нужен слот доставания."
	_item_actions[draw.weapon]["equip"] = starting_action
	return _select_carried(draw.weapon, draw)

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
	if data.get("authored_slot", false) and str(data.get("weapon","")).is_empty() and not active_id.is_empty(): return false
	if context not in data.contexts and not (context == &"run" and &"walk" in data.contexts):return false
	if context!=&"stand" and data.get("protect_support",true) and Profile.contains_support(data.bones,profile.rig):return false
	if attached and data.get("weapon","").is_empty() and profile.grips[grip_id].bone in data.bones:return false
	if attached and data.get("weapon","").is_empty() and not stance.is_empty():
		if stance.data.get("support_contact","off") != "off" and _overlap(_hands(data),_hands(stance.data)): return false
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
		if data.get("support_contact","off") != "off":
			for side in ["left_arm","right_arm"]:
				if side not in result: result.append(side)
	return result

func _layer(id:StringName, transitioning := false)->Dictionary:
	var clip := library.get_animation(id)
	var settings := Action.settings(clip)
	var key := StanceBoundaries.held_slot(library, settings)
	if settings.get("authored_slot", false) and settings.get("role") == "action" and not stance.is_empty() and stance.data.get("slot") == "held" and stance.data.get("weapon") == settings.get("weapon"):
		key = stance.id
	if not key.is_empty():
		var idle: Animation
		if base_stance_source.is_valid():
			idle = base_stance_source.call()
		else:
			var neutral := StringName(profile.contexts.get("stand", ""))
			if not neutral.is_empty() and library.has_animation(neutral): idle = library.get_animation(neutral)
		clip = StanceBoundaries.resolve(clip, library.get_animation(key), idle, transitioning)
	var data := Action.settings(clip).duplicate(true)
	var layer := {"id":id,"clip":clip,"data":data,"seconds":0.0,"cancel":-1.0,"cancel_weight":0.0,"events":{},"weight":0.0}
	layer.waypoint_spans = StanceBoundaries.waypoint_spans(clip)
	if data.get("slot") == "held":
		layer.arm_frame = _held_arm_frame(clip, data)
	var mount: Dictionary = mounts.get(data.get("weapon", ""), {})
	# Reach from the actual attachment into the destination selected by this action.
	if data.get("slot") == "equip": layer.handoff_holster = mount.get("holster", data.get("holster", "back"))
	if data.get("slot") == "unequip": layer.handoff_grip = mount.get("grip", data.get("grip", "right"))
	return layer

func copy_preview_state(previous: SkeletonModifier3D) -> void:
	for id in previous.mounts:
		var mount: Dictionary = previous.mounts[id]
		_ensure_item(id,mount.grip,mount.holster)
		if mounts.has(id): mounts[id].last_regrip = mount.get("last_regrip",[])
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

func play(id:StringName, previous: Dictionary = {}, blend_seconds := -1.0)->String:
	if not library.has_animation(id):return "Действие не найдено."
	var clip:=library.get_animation(id);var data:=Action.settings(clip)
	var error:=Action.validate(clip,get_skeleton())
	if not error.is_empty():return error
	if data.get("role")!="action":return set_stance(id)
	if not _allowed(data):return "Недоступно: проверь контекст, занятые руки и защиту опор. Полное тело запускается стоя."
	for layer in actions:
		if layer.cancel>=0.0 or is_same(layer, previous):continue
		if _overlap(layer.data.bones,data.bones) or _overlap(_hands(layer.data),_hands(data)):
			if data.priority<=layer.data.priority:return "Эти кости уже заняты действием с таким же или большим приоритетом."
	var binding_error:=_select_binding(data)
	if not binding_error.is_empty():return binding_error
	for layer in actions:
		if _overlap(layer.data.bones,data.bones) or _overlap(_hands(layer.data),_hands(data)):_cancel(layer)
	var handoff := not previous.is_empty() and actions.has(previous)
	var incoming := _layer(id, handoff)
	if blend_seconds >= 0.0:
		var blend := minf(blend_seconds, incoming.clip.length)
		incoming.data.fade_in = blend
		incoming.data.fade_out = minf(incoming.data.fade_out, incoming.clip.length - blend)
		if handoff:
			_cancel(previous)
			previous.erase("hold_at")
			previous.data.fade_out = blend
			# Shared channels keep their outgoing pose underneath the incoming fade.
			# Channels owned only by the outgoing clip fade back to their base.
			var shared := {}
			var source: Animation = previous.clip
			for track in source.get_track_count():
				var path := source.track_get_path(track)
				var other: int = incoming.clip.find_track(path, source.track_get_type(track))
				if other >= 0 and path.get_subname_count() == 1 and incoming.clip.track_is_enabled(other) and str(path.get_subname(0)) in incoming.data.bones:
					shared[track] = true
			previous.crossfade_tracks = shared
	actions.append(incoming)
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

## The mechanic supplies the slot and phase duration. The workshop owns the clip and socket.
func play_activity_slot(id: StringName, duration: float = 0.0) -> bool:
	if not id.is_empty() and _activity_slot == id: return true
	if library == null or not library.has_animation(id):
		clear_activity_slot()
		return false
	var clip := library.get_animation(id)
	var data := Action.settings(clip)
	var tool := str(data.get("weapon", ""))
	if not data.get("activity_slot", false) or not profile.items.get(tool, {}).has("activity_binding"):
		clear_activity_slot()
		return false
	if _activity_item != tool:
		clear_activity_slot()
		if not _ensure_item(tool, data.grip, data.holster).is_empty(): return false
		_before_activity = {"active": active_id, "item": item_id, "stance": stance.get("id", &"")}
		for layer in actions: _cancel(layer)
		set_stance(&"")
		_activity_item = tool
		active_id = tool
		_sync_selection()
	var previous := {}
	for layer in actions:
		if layer.id == _activity_slot: previous = layer
	var error := ""
	if data.role == "stance":
		if not previous.is_empty(): _cancel(previous)
		error = set_stance(id)
	else:
		error = play(id, previous, 0.10)
		if error.is_empty():
			set_stance(&"")
			var current: Dictionary = actions.back()
			current.hold_at = current.clip.length
			if duration > 0.0: current.activity_rate = current.clip.length / duration
	if not error.is_empty():
		clear_activity_slot()
		return false
	_activity_slot = id
	_update_item()
	return true


func clear_activity_slot() -> void:
	if _activity_item.is_empty(): return
	actions = actions.filter(func(layer: Dictionary) -> bool: return not layer.data.get("activity_slot", false))
	retiring_stances = retiring_stances.filter(func(layer: Dictionary) -> bool: return not layer.data.get("activity_slot", false))
	stance = {}
	_activity_item = ""
	_activity_slot = &""
	active_id = str(_before_activity.active)
	item_id = str(_before_activity.item)
	_sync_selection()
	var old_stance: StringName = _before_activity.stance
	_before_activity = {}
	if not old_stance.is_empty(): set_stance(old_stance)
	_update_item()


func activity_item_frame() -> Transform3D:
	return mounts[_activity_item].node.global_transform if not _activity_item.is_empty() else Transform3D.IDENTITY


func grip_world(id: String) -> Transform3D:
	var grip: Dictionary = profile.grips[id]
	return _socket_world(get_skeleton().find_bone(grip.bone)) * grip.frame


func _select_binding(data:Dictionary)->String:
	var selected:String=data.get("weapon","")
	if selected.is_empty():return ""
	if equipment_bound and selected != equipped_visual and selected != _activity_item:
		return "Этот предмет не экипирован у выбранного героя."
	if (data.get("authored_slot", false) or data.get("slot","") in ["cast","strike","guard","held","unequip"]) and active_id!=selected:return "Сначала возьми этот предмет движением с маркером «Взять»."
	if not active_id.is_empty() and active_id!=selected:return "Сначала убери текущий предмет через release."
	for layer in actions:
		if layer.cancel<0.0 and layer.data.get("slot")=="equip" and layer.data.get("weapon","")!=selected:return "Другой предмет уже достаётся."
	var error:=_ensure_item(selected,data.get("grip","right"),data.get("holster","back"))
	if not error.is_empty():return error
	var contact: String = data.get("support_contact","off")
	if contact != "off":
		var binding: Dictionary = profile.grips[data.get("grip","right")]
		var side := _support_side(binding.bone)
		if side.is_empty(): return "Для второго хвата выбери ведущую кисть."
		var other: String = data.get("support_grip","")
		if not other.is_empty() and profile.grips.get(other,{}).get("bone","") != profile.rig.roles.get(side+"Hand",""):
			return "Для второй руки выбери хват противоположной ладони."
		for joint in ["UpperArm","LowerArm","Hand"]:
			if get_skeleton().find_bone(profile.rig.roles.get(side+joint,"")) < 0: return "В профиле отсутствует цепочка второй руки."
		if not mounts[selected].contacts.has(contact): return "У предмета отсутствует точка " + ("String.Draw" if contact == "draw" else "Grip.Secondary")
	item_id=selected;_sync_selection()
	return ""

## The clip editor can seek backwards across a grip marker without replaying events.
func preview_attachment(clip: Animation, seconds: float) -> void:
	var data := Action.settings(clip)
	var id := str(data.get("weapon", ""))
	if id.is_empty() or not profile.get("items", {}).has(id): return
	var hand := str(data.get("grip", "right"))
	var holster := str(data.get("holster", "back"))
	if not _ensure_item(id, hand, holster).is_empty(): return
	var held := true
	if data.slot == "equip" and clip.has_marker(&"grip"): held = seconds >= clip.get_marker_time(&"grip")
	elif data.slot == "unequip" and clip.has_marker(&"release"): held = seconds < clip.get_marker_time(&"release")
	# Scrubbing evaluates the same contact pose as playback at that time.
	# Mark both events sampled so seeking past a marker never replays it.
	if data.slot in ["equip", "unequip"]:
		_preview_handoff = {"data":data, "clip":clip, "seconds":seconds, "cancel":-1.0, "events":{&"grip":true, &"release":true}}
	else:
		_preview_handoff.clear()
	_preview_item = id
	_preview_prop_pose = {"id":id, "row":Regrip.sample(data.get("regrip_keys",[]),seconds)}
	active_id = id if held else ""
	item_id = id
	mounts[id].grip = hand
	mounts[id].holster = holster
	_sync_selection()
	_update_item()


## Layer a real held pose over the locomotion playing in the editor.
func preview_motion_stance(id: StringName) -> void:
	if _motion_preview == id: return
	_motion_preview = id
	stance = {}
	retiring_stances.clear()
	if id.is_empty():
		clear_items()
		configure(library, actor_root, starting_action)
		return
	if not library.has_animation(id): return
	var data := Action.settings(library.get_animation(id))
	if data.get("slot") != "held": return
	if not _ensure_item(data.weapon, data.grip, data.holster).is_empty(): return
	active_id = data.weapon
	_preview_item = active_id
	_sync_selection()
	if set_stance(id).is_empty(): stance.seconds = stance.data.fade_in
	_update_item()


func select_action_item(action: Dictionary) -> String:
	return select_item(action.get("weapon", ""), action.get("grip", "right"), action.get("holster", "back"))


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
	var contacts := {}
	for key in profile.items[id].get("contacts",{}):
		var marker := node.get_node_or_null(NodePath(profile.items[id].contacts[key])) as Node3D
		if marker != null: contacts[key] = marker
	# Older saved profiles have marker nodes or a static second grip.
	for marker: Node3D in node.find_children("*","Node3D",true,false):
		var key := preload("item_import.gd").contact_role(marker)
		if not key.is_empty() and not contacts.has(key): contacts[key] = marker
	if not contacts.has("secondary") and profile.items[id].get("secondary") is Transform3D:
		contacts.secondary = profile.items[id].secondary
	var draw := contacts.get("draw") as Node3D
	mounts[id]={"node":node,"grip":grip,"holster":holster,"contacts":contacts,
		"draw_rest":draw.position if draw!=null else Vector3.ZERO,"draw_keyed":false}
	_update_item()
	return ""

func _sync_selection()->void:
	if not active_id.is_empty():item_id=active_id
	item=mounts.get(item_id,{}).get("node")
	grip_id=mounts.get(item_id,{}).get("grip","right");holster_id=mounts.get(item_id,{}).get("holster","back")
	attached=not active_id.is_empty()

func clear_items()->void:
	clear_activity_slot()
	for mount in mounts.values():
		if is_instance_valid(mount.node):mount.node.get_parent().remove_child(mount.node);mount.node.queue_free()
	_preview_item = ""
	_preview_handoff.clear()
	_preview_prop_pose.clear()
	item_fit.clear();mounts.clear();active_id="";item_id="";_sync_selection()

func _select_carried(id: String, draw: Dictionary) -> String:
	var carry: Dictionary = profile.get("loadout", {}).get(id, {})
	return select_item(id, carry.get("grip", draw.get("grip", "right")), carry.get("holster", draw.get("holster", "back")))


func bound_primary_sequence() -> PackedStringArray:
	var steps := PackedStringArray()
	if library == null or (not equipped_item.is_empty() and equipped_visual.is_empty()): return steps
	for id in Action.primary_sequence(primary_slots.get(equipped_visual)):
		if library.has_animation(id) and Action.primary_eligible(Action.settings(library.get_animation(id)), equipped_visual):
			steps.append(id)
	return steps


func item_action(id: String, slot: String) -> StringName:
	return _item_actions.get(id, {}).get(slot, &"")


func _draw_for_item(id: String) -> Dictionary:
	var clip_id := item_action(id, "equip")
	return Action.settings(library.get_animation(clip_id)) if not clip_id.is_empty() else {}


func sync_equipment(weapon_id:String,inventory:Dictionary={},animation_item_id: String = "")->void:
	var available:=PackedStringArray([weapon_id])
	for id in inventory:
		if int(inventory[id])>0:available.append(id)
	available.sort()
	if equipment_bound and equipped_item==weapon_id and available_equipment==available:return
	available_equipment=available
	clear_activity_slot()
	var first_sync := not equipment_bound
	var previous := equipped_visual
	equipment_bound=true;equipped_item=weapon_id
	equipped_visual = ""
	if not weapon_id.is_empty():
		var binding_id := animation_item_id if not animation_item_id.is_empty() else weapon_id
		for id: String in profile.items:
			if profile.items[id].get("equipment_item", "") == binding_id:
				equipped_visual = id
				break
	for layer in actions:
		var prop: String = layer.data.get("weapon","")
		if not prop.is_empty() and prop != equipped_visual:
			_cancel(layer)
	if not active_id.is_empty() and active_id != equipped_visual:
		active_id=""
		if not stance.is_empty():_cancel(stance)
	if active_id.is_empty() and (first_sync or previous != equipped_visual):
		var desired := equipped_visual
		if desired.is_empty():
			item_id = ""
		else:
			var error := _select_carried(desired, _draw_for_item(desired))
			if not error.is_empty(): diagnostic.emit(error)
	_sync_selection();_update_item()

func _sample(layer:Dictionary,dt:float,is_stance:bool)->void:
	var clip:Animation=layer.clip;var data:Dictionary=layer.data
	if layer.cancel>=0.0:
		layer.cancel+=maxf(0,dt)
		layer.weight = 0.0 if data.fade_out <= 0.0 else layer.cancel_weight * (1.0 - smoothstep(0.0, data.fade_out, layer.cancel))
	else:
		layer.seconds+=maxf(0,dt)
		var age: float = layer.seconds
		if layer.has("hold_at"):
			age = layer.get("hold_age", layer.seconds - maxf(0, dt)) + maxf(0, dt)
			layer.hold_age = age
			layer.seconds = minf(layer.seconds, layer.hold_at)
		var enter:=1.0 if data.fade_in<=0 else smoothstep(0,data.fade_in,age)
		var leave:=1.0 if is_stance or layer.has("hold_at") or data.fade_out<=0 or not data.get("next_stance","").is_empty() else 1.0-smoothstep(clip.length-data.fade_out,clip.length,layer.seconds)
		layer.weight=enter*leave
	var at:float=fposmod(layer.seconds,clip.length) if is_stance and clip.loop_mode!=Animation.LOOP_NONE else clampf(layer.seconds,0,clip.length)
	var sk:=get_skeleton()
	for track in clip.get_track_count():
		if not clip.track_is_enabled(track):continue
		var path:=clip.track_get_path(track)
		if path.get_subname_count()!=1:continue
		var masked: bool = String(path.get_subname(0)) in data.bones
		if not masked and not layer.waypoint_spans.has(track):continue
		var bone:=sk.find_bone(path.get_subname(0))
		if bone < 0: continue
		var type := clip.track_get_type(track)
		var base: Variant
		match type:
			Animation.TYPE_ROTATION_3D: base = sk.get_bone_pose_rotation(bone)
			Animation.TYPE_POSITION_3D: base = sk.get_bone_pose_position(bone)
			Animation.TYPE_SCALE_3D: base = sk.get_bone_pose_scale(bone)
			_: continue
		var value: Variant = StanceBoundaries.Pose._sample(clip,track,at) if masked else StanceBoundaries.waypoint_sample(clip,track,at,layer.waypoint_spans[track],base)
		var weight: float = layer.cancel_weight if layer.has("crossfade_tracks") and layer.crossfade_tracks.has(track) and layer.cancel < data.fade_out else layer.weight
		match type:
			Animation.TYPE_ROTATION_3D: sk.set_bone_pose_rotation(bone,base.slerp(value,weight))
			Animation.TYPE_POSITION_3D: sk.set_bone_pose_position(bone,base.lerp(value,weight))
			Animation.TYPE_SCALE_3D: sk.set_bone_pose_scale(bone,base.lerp(value,weight))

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
			mounts[id].erase("last_regrip")
			_update_item()
			handoff_error_mm=actor_root.to_local(before.origin).distance_to(actor_root.to_local(node.global_position))*1000.0
			handoff_angle_deg=rad_to_deg(before.basis.orthonormalized().get_rotation_quaternion().angle_to(node.global_basis.orthonormalized().get_rotation_quaternion()))
			if handoff_error_mm>5.0 or handoff_angle_deg>5.0:
				last_error="%s · маркер %s: скачок %.1f мм / %.1f°. В Blender выставь руку и поворот предмета на этом кадре под выбранное крепление; либо явно перенастрой точку."%[id,marker,handoff_error_mm,handoff_angle_deg]
				diagnostic.emit(last_error)
		marker_reached.emit(marker,layer.id)

func _finished(layer:Dictionary,is_stance:bool)->bool:
	if layer.cancel >= 0.0: return layer.cancel >= layer.data.fade_out
	return not is_stance and not layer.has("hold_at") and layer.seconds >= layer.clip.length

var presentation_rate := 1.0

func _process_modification_with_delta(dt:float)->void:
	dt *= presentation_rate
	if library==null:return
	for old in retiring_stances:_sample(old,dt,true)
	retiring_stances=retiring_stances.filter(func(old):return not _finished(old,true))
	if not stance.is_empty():
		if _allowed(stance.data):_sample(stance,dt,true)
		elif stance.cancel<0.0:_cancel(stance)
		else:_sample(stance,dt,true)
	_apply_held_motion_fit(dt)
	for layer in actions:
		var rate := float(layer.get("activity_rate", 1.0)) if layer.cancel < 0.0 else 1.0
		_sample(layer, dt * rate, false)
	for layer in actions:_reach_handoff(layer)
	if not _preview_handoff.is_empty(): _reach_handoff(_preview_handoff)
	_apply_item_aim()
	_update_item()
	if not stance.is_empty():_events(stance)
	for layer in actions:_events(layer)
	_apply_support()
	var next:=""
	for index in range(actions.size()-1,-1,-1):
		var layer:=actions[index]
		if _finished(layer,false):
			var prop_id: String = layer.data.get("weapon","")
			if layer.cancel<0.0 and mounts.has(prop_id) and not layer.data.get("regrip_keys",[]).is_empty():
				mounts[prop_id].last_regrip = Regrip.sample(layer.data.regrip_keys,layer.clip.length)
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

## Apply before actions and two-hand IK. The stored grip and authored standing pose stay the anchors.
func _held_arm_frame(clip: Animation, data: Dictionary) -> Dictionary:
	var rig := get_skeleton()
	var hand: String = profile.grips.get(data.get("grip", "right"), {}).get("bone", "")
	var side := "right" if hand == profile.rig.roles.get("rightHand") else "left" if hand == profile.rig.roles.get("leftHand") else ""
	if side.is_empty(): return {}
	var arm := rig.find_bone(profile.rig.roles.get(side + "UpperArm", ""))
	if arm < 0: return {}
	var parent := rig.get_bone_parent(arm)
	if parent < 0: return {}
	var idle: Animation = base_stance_source.call() if base_stance_source.is_valid() else null
	var orientation := Quaternion.IDENTITY
	var joint := parent
	while joint >= 0:
		var bone := rig.get_bone_name(joint)
		var rotation := rig.get_bone_rest(joint).basis.orthonormalized().get_rotation_quaternion()
		var motion := clip if String(bone) in data.bones else idle
		if motion != null:
			for tr in motion.get_track_count():
				var path := motion.track_get_path(tr)
				if motion.track_get_type(tr) == Animation.TYPE_ROTATION_3D and path.get_subname_count() == 1 and path.get_subname(0) == bone and motion.track_is_enabled(tr) and motion.track_get_key_count(tr) > 0:
					rotation = motion.rotation_track_interpolate(tr, 0.0)
					break
		orientation = rotation * orientation
		joint = rig.get_bone_parent(joint)
	var inverse := rig.get_bone_global_rest(parent).basis.orthonormalized().inverse()
	var outward := preload("arm_spacing.gd").offset(rig, arm, 90.0)
	return {"arm":arm, "parent":parent, "standing":orientation.normalized(), "forward": (inverse * Vector3.LEFT).normalized(), "outward": outward.get_axis()}


func _apply_held_motion_fit(dt: float) -> void:
	var frame: Dictionary = stance.get("arm_frame", {})
	if frame.is_empty() or stance.data.get("weapon") != active_id:
		_held_fit_degrees = Vector3.ZERO
		return
	var target: Vector3 = held_motion_fits.get(String(stance.id), {}).get(String(context), Vector3.ZERO)
	_held_fit_degrees = _held_fit_degrees.lerp(target, 1.0 - exp(-maxf(0.0, dt) * 12.0))
	var fit := _held_fit_degrees * float(stance.weight)
	if fit.length_squared() < 0.00001: return
	var rig := get_skeleton()
	var outward := Quaternion(frame.outward, deg_to_rad(fit.y))
	var forward := Quaternion(frame.forward, deg_to_rad(fit.x))
	var rotation := outward * forward * rig.get_bone_pose_rotation(frame.arm)
	if fit.z > 0.001:
		var current := rig.get_bone_global_pose(frame.parent).basis.orthonormalized().get_rotation_quaternion()
		var compensate: Quaternion = current.inverse() * frame.standing
		rotation = Quaternion.IDENTITY.slerp(compensate, fit.z / 100.0) * rotation
	rig.set_bone_pose_rotation(frame.arm, rotation.normalized())


func _support_side(leading_bone: String) -> String:
	for side in ["right","left"]:
		if profile.rig.roles.get(side+"Hand","") == leading_bone: return "left" if side == "right" else "right"
	return ""

func _apply_support() -> void:
	if active_id.is_empty(): return
	var layer := stance
	for candidate in actions:
		if candidate.data.get("weapon","") == active_id:
			if layer == stance or candidate.data.priority >= layer.data.priority: layer = candidate
	var mount: Dictionary = mounts[active_id]
	var draw := mount.contacts.get("draw") as Node3D
	var at := 0.0
	var valid_layer: bool = not layer.is_empty() and layer.data.get("weapon","") == active_id
	if valid_layer:
		at = fposmod(layer.seconds,layer.clip.length) if layer.clip.loop_mode != Animation.LOOP_NONE else layer.seconds
	if draw != null:
		var keys: Array = layer.data.get("draw_keys",[]) if valid_layer else []
		if not keys.is_empty() or mount.draw_keyed:
			draw.position = mount.draw_rest + Action.contact_offset(keys,at)
		mount.draw_keyed = not keys.is_empty()
	if not valid_layer: return
	var regrip := _prop_pose(active_id)
	if not regrip.is_empty() and regrip[1] in ["other","free"]: return
	var contact: String = layer.data.get("support_contact","off")
	if contact == "off" or not mounts[active_id].contacts.has(contact): return
	var side := _support_side(profile.grips[mounts[active_id].grip].bone)
	if side.is_empty() or side+"_arm" in occupied: return
	for candidate in actions:
		if candidate != layer and candidate.cancel < 0 and side+"_arm" in _hands(candidate.data): return
	var clip: Animation = layer.clip
	var weight: float = layer.weight * Action.support_weight(clip,at)
	if weight <= 0.0: return
	var marker: Variant = mounts[active_id].contacts[contact]
	var goal: Transform3D = marker.global_transform if marker is Node3D else item.global_transform * marker
	var grip: String = layer.data.get("support_grip","")
	var palm: Dictionary = profile.grips.get(side if grip.is_empty() else grip,{})
	if palm.get("bone","") == profile.rig.roles.get(side+"Hand",""): goal *= palm.frame.affine_inverse()
	solve_arm(get_skeleton(),profile.rig.roles,side,get_skeleton().global_transform.affine_inverse()*goal,weight)

static func solve_arm(sk: Skeleton3D, roles: Dictionary, side: String, goal: Transform3D, weight: float) -> void:
	var arm := sk.find_bone(roles.get(side+"UpperArm", ""))
	var forearm := sk.find_bone(roles.get(side+"LowerArm", ""))
	var hand := sk.find_bone(roles.get(side+"Hand", ""))
	if arm < 0 or forearm < 0 or hand < 0: return
	var shoulder := sk.get_bone_global_pose(arm).origin
	var elbow := sk.get_bone_global_pose(forearm).origin
	var wrist := sk.get_bone_global_pose(hand).origin
	var upper := shoulder.distance_to(elbow)
	var lower := elbow.distance_to(wrist)
	if minf(upper,lower) < 0.0001: return
	var ray := goal.origin-shoulder
	if ray.length_squared() < 0.00000001: return
	var axis := ray.normalized()
	var distance := clampf(ray.length(),absf(upper-lower)+.00001,upper+lower-.00001)
	var along := (upper*upper-lower*lower+distance*distance)/(2.0*distance)
	var bend := (elbow-shoulder).slide(axis)
	if bend.length_squared() < .000001:
		bend = Vector3.DOWN.slide(axis)
		if bend.length_squared() < .000001: bend = Vector3.BACK.slide(axis)
	var elbow_target := shoulder+axis*along+bend.normalized()*sqrt(maxf(0.0,upper*upper-along*along))
	var original := [sk.get_bone_pose_rotation(arm),sk.get_bone_pose_rotation(forearm),sk.get_bone_pose_rotation(hand)]
	_aim_bone(sk,arm,forearm,elbow_target)
	_aim_bone(sk,forearm,hand,shoulder+axis*distance)
	var pose := sk.get_bone_global_pose(hand)
	pose.basis = goal.basis.orthonormalized().scaled_local(pose.basis.get_scale())
	sk.set_bone_global_pose(hand,pose)
	var bones := [arm,forearm,hand]
	for index in bones.size():
		var rotation: Quaternion = original[index]
		sk.set_bone_pose_rotation(bones[index],rotation.slerp(sk.get_bone_pose_rotation(bones[index]),weight))

static func _aim_bone(sk: Skeleton3D, bone: int, child: int, target: Vector3) -> void:
	var pose := sk.get_bone_global_pose(bone)
	var from := (sk.get_bone_global_pose(child).origin-pose.origin).normalized()
	var to := (target-pose.origin).normalized()
	if from.is_zero_approx() or to.is_zero_approx(): return
	pose.basis = Basis(Quaternion(from,to))*pose.basis
	sk.set_bone_global_pose(bone,pose)

func _socket_world(bone: int) -> Transform3D:
	var sk := get_skeleton()
	if sk.has_meta("workshop_socket_pose"):
		return sk.get_meta("workshop_socket_pose").call(bone)
	return sk.global_transform * sk.get_bone_global_pose(bone)

## Orient the arm toward the object's aim marker while retaining the wrist and finger pose.
func _apply_item_aim() -> void:
	if active_id.is_empty() or not _activity_item.is_empty() or not aim_target.is_finite() or aim_weight <= 0.0: return
	var regrip := _prop_pose(active_id)
	if not regrip.is_empty() and regrip[1] in ["other","free"]: return
	var mount: Dictionary = mounts[active_id]
	var tip := mount.contacts.get("aim") as Node3D
	if tip == null: return
	var grip: Dictionary = profile.grips[mount.grip]
	var roles: Dictionary = profile.rig.roles
	var side := "right" if grip.bone == roles.rightHand else "left"
	if grip.bone != roles[side+"Hand"] or side+"_arm" in occupied: return
	var sk := get_skeleton()
	var arm := sk.find_bone(roles[side+"UpperArm"])
	var hand := sk.find_bone(grip.bone)
	var forearm := sk.find_bone(roles[side+"LowerArm"])
	var upper_pose := sk.get_bone_global_pose(arm)
	var elbow := sk.get_bone_global_pose(forearm).origin
	var upper := elbow - upper_pose.origin
	# Bring the elbow in front of the body before sighting down the shaft.
	# The chest and the opposite shoulder define forward for either hand.
	var other := "left" if side == "right" else "right"
	var opposite := sk.find_bone(roles[other+"UpperArm"])
	var outward := upper_pose.origin.direction_to(sk.get_bone_global_pose(opposite).origin) * -1.0
	var up := sk.global_basis.inverse() * Vector3.UP
	up = up.normalized()
	var forward := up.cross(outward).normalized() if side == "right" else outward.cross(up).normalized()
	var reach_direction := (forward*0.85 + outward*0.42 - up*0.34).normalized()
	var reach_rotation := Quaternion.IDENTITY.slerp(Quaternion(upper.normalized(),reach_direction),aim_weight)
	upper_pose.basis = Basis(reach_rotation)*upper_pose.basis
	sk.set_bone_global_pose(arm,upper_pose)
	var palm := sk.global_transform.affine_inverse() * _socket_world(hand) * Transform3D(grip.frame)
	var prop := palm * Transform3D(profile.items[active_id].primary).affine_inverse()
	var node: Node3D = mount.node
	# The marker's local +Y runs out of the tip. Moving the studio grip off
	# the centreline must not change the object's pointing direction.
	var marker := prop * node.global_transform.affine_inverse() * tip.global_transform
	var axis := marker.basis.y.normalized()
	var shaft_at_grip := marker.origin + axis * (palm.origin-marker.origin).dot(axis)
	var pivot := sk.get_bone_global_pose(forearm)
	var offset := shaft_at_grip - pivot.origin
	var target := sk.to_local(aim_target) - pivot.origin
	if axis.is_zero_approx() or target.is_zero_approx(): return
	# Intersect the forward shaft ray with the sphere around the elbow
	# passing through the target, then rotate this point onto the target.
	var along := offset.dot(axis)
	var radius_sq := target.length_squared() - offset.slide(axis).length_squared()
	var reach := maxf(0.0, sqrt(maxf(0.0,radius_sq)) - along)
	var from := (offset + axis*reach).normalized()
	if from.is_zero_approx(): return
	var ray := target.normalized()
	var swing := Quaternion(from,ray)
	# Rotation around the sightline is free. Keep the elbow open and the hand
	# outside the torso instead of folding the forearm back toward the face.
	var lower := sk.get_bone_global_pose(hand).origin - pivot.origin
	var projected := (swing * lower).slide(ray)
	var preferred := (outward + forward*0.65).slide(ray)
	if projected.length_squared() > 0.000001 and preferred.length_squared() > 0.000001:
		var roll := projected.signed_angle_to(preferred,ray)
		swing = Quaternion(ray,roll)*swing
	pivot.basis = Basis(Quaternion.IDENTITY.slerp(swing,aim_weight)) * pivot.basis
	sk.set_bone_global_pose(forearm,pivot)


func _reach_handoff(layer: Dictionary) -> void:
	var slot: String = layer.data.get("slot","")
	if slot not in ["equip","unequip"] or layer.cancel >= 0: return
	var marker := &"grip" if slot == "equip" else &"release"
	var clip: Animation = layer.clip
	if not clip.has_marker(marker): return
	var id: String = layer.data.weapon
	if not mounts.has(id): return
	var override_row := _prop_pose(id)
	if not override_row.is_empty() and override_row[1] in ["other","free"]: return
	var at := clip.get_marker_time(marker)
	var seconds: float = layer.seconds
	var distance := absf(seconds-at)
	# A tick that crosses the marker must reach full contact, including at low FPS.
	var crossed: bool = not layer.events.has(marker) and seconds >= at
	var weight := 1.0 if crossed else 1.0-smoothstep(0.0,0.18,distance)
	if weight <= 0.0: return
	var grip: Dictionary = profile.grips[layer.get("handoff_grip", layer.data.get("grip","right"))]
	var side := "right" if grip.bone == profile.rig.roles.rightHand else "left"
	if grip.bone != profile.rig.roles[side+"Hand"] or side+"_arm" in occupied: return
	var sk := get_skeleton()
	var hand := sk.find_bone(grip.bone)
	var upper := sk.find_bone(profile.rig.roles.get(side+"UpperArm", ""))
	var lower := sk.find_bone(profile.rig.roles.get(side+"LowerArm", ""))
	if hand < 0 or upper < 0 or lower < 0: return
	var socket: Dictionary = profile.holsters[layer.get("handoff_holster", layer.data.get("holster","back"))]
	var socket_bone := sk.find_bone(socket.bone)
	if socket_bone < 0: return
	var item_data: Dictionary = profile.items[id]
	var stow: Transform3D = item_data.get("stow",item_data.primary)
	# Dock the transform that is actually in the palm, including authored regrips.
	# Keep the contact offset during the short IK fade after detaching.
	var palm: Transform3D = layer.get("handoff_palm", grip.frame)
	if not layer.events.has(marker):
		palm = _palm_frame(hand, grip.frame, override_row)
		if crossed: layer.handoff_palm = palm
	var desired: Transform3D = _socket_world(socket_bone) * socket.frame * stow.affine_inverse() * item_data.primary * palm.affine_inverse()
	desired.basis = desired.basis.orthonormalized()
	var to_rig := sk.global_transform.affine_inverse()
	var visible := to_rig * _socket_world(hand)
	var goal := visible.interpolate_with(to_rig * desired, weight)
	var lean_left := deg_to_rad(40.0)
	# The published limb may have different segment lengths. Re-evaluate its
	# actual wrist after posing the driving parents to remove the remaining error.
	for iteration in 4:
		var wrist := sk.get_bone_global_pose(hand)
		var target := goal * visible.affine_inverse() * wrist
		lean_left -= _lean_into_reach(sk, profile.rig.roles, upper, lower, hand, socket_bone, target.origin, lean_left)
		solve_arm(sk,profile.rig.roles,side,target,1.0)
		visible = to_rig * _socket_world(hand)
		if visible.origin.distance_squared_to(goal.origin) < 0.000000001 and visible.basis.orthonormalized().is_equal_approx(goal.basis.orthonormalized()): break


## A low belt socket can sit just beyond the arm at rest. Incline the upper
## body only as far as needed; a socket on the same moving branch must stay put.
static func _lean_into_reach(sk: Skeleton3D, roles: Dictionary, upper: int, lower: int, hand: int, socket: int, target: Vector3, budget: float) -> float:
	if budget <= 0.0: return 0.0
	var shoulder := sk.get_bone_global_pose(upper).origin
	var elbow := sk.get_bone_global_pose(lower).origin
	var length := shoulder.distance_to(elbow) + elbow.distance_to(sk.get_bone_global_pose(hand).origin)
	if shoulder.distance_to(target) <= length: return 0.0
	for role in ["spine", "chest"]:
		var pivot := sk.find_bone(roles.get(role, ""))
		if pivot < 0 or _in_chain(sk, socket, pivot) or not _in_chain(sk, upper, pivot): continue
		var pose := sk.get_bone_global_pose(pivot)
		var from := shoulder - pose.origin
		var to := target - pose.origin
		if minf(from.length_squared(), to.length_squared()) < 0.000001: return 0.0
		var angle := from.angle_to(to)
		if angle < 0.00001: return 0.0
		var cosine := (from.length_squared() + to.length_squared() - length * length) / (2.0 * from.length() * to.length())
		var turn := clampf(angle - acos(clampf(cosine,-1.0,1.0)), 0.0, budget)
		var swing := Quaternion(from.normalized(), to.normalized())
		pose.basis = Basis(Quaternion.IDENTITY.slerp(swing, turn / angle)) * pose.basis
		sk.set_bone_global_pose(pivot, pose)
		return turn
	return 0.0


static func _in_chain(sk: Skeleton3D, bone: int, ancestor: int) -> bool:
	while bone >= 0:
		if bone == ancestor: return true
		bone = sk.get_bone_parent(bone)
	return false


func preview_item_fit(id: String, grip: String, holster: String, held: bool, primary: Transform3D, stow: Transform3D) -> String:
	var was_present: bool = mounts.has(id) if item_fit.is_empty() else item_fit.was_present
	var error := _ensure_item(id,grip,holster)
	if not error.is_empty(): return error
	item_fit = {"id":id,"grip":grip,"holster":holster,"held":held,"primary":primary,"stow":stow,"was_present":was_present}
	_update_item()
	return ""

func end_item_fit() -> void:
	if item_fit.is_empty(): return
	var id: String = item_fit.id
	if not item_fit.was_present and mounts.has(id) and id != active_id and id != item_id:
		mounts[id].node.queue_free()
		mounts.erase(id)
	item_fit.clear()
	_update_item()

func _prop_pose(id: String) -> Array:
	if _preview_prop_pose.get("id","") == id: return _preview_prop_pose.row
	var selected := stance
	for layer in actions:
		if layer.data.get("weapon","")==id and layer.cancel<0.0 and (selected==stance or layer.data.priority>=selected.data.priority):
			selected = layer
	if not selected.is_empty() and selected.data.get("weapon","")==id:
		var keys: Array = selected.data.get("regrip_keys",[])
		if not keys.is_empty():
			var t: float = fposmod(selected.seconds,selected.clip.length) if selected.clip.loop_mode!=Animation.LOOP_NONE else selected.seconds
			return Regrip.sample(keys,t)
	return mounts[id].get("last_regrip",[])

func _palm_frame(bone: int, fitted: Transform3D, row: Array) -> Transform3D:
	if row.is_empty() or row[1] == "base": return fitted
	if row[1] in ["hand", "other"]:
		var sk := get_skeleton()
		var rest := actor_root.global_transform.affine_inverse() * sk.global_transform * sk.get_bone_global_rest(bone)
		fitted = Transform3D(rest.basis.inverse(), Vector3.ZERO)
	return fitted * Regrip.offset(row)


func _update_item()->void:
	var sk := get_skeleton()
	if not is_instance_valid(sk) or not sk.is_inside_tree() or not is_instance_valid(actor_root) or not actor_root.is_inside_tree():
		return
	for id in mounts:
		var mount:Dictionary=mounts[id];var node:Node3D=mount.node
		if not is_instance_valid(node) or not node.is_inside_tree():
			continue
		var game_id:String=profile.items[id].get("equipment_item","")
		var carry: Dictionary = profile.get("loadout", {})
		var accessory: bool = carry.has(id) and carry[id].get("visible", true)
		var available: bool = not equipment_bound or id == equipped_visual or (accessory and (game_id.is_empty() or game_id in available_equipment))
		# The game draws the deforming tackle from this socket. The editor shows the fitted prop.
		node.visible = id != _activity_item and (_preview_item.is_empty() or _preview_item == id) and available
		var held:bool=id==active_id
		if not held and mount.draw_keyed:
			mount.contacts.draw.position=mount.draw_rest
			mount.draw_keyed=false
		var binding:Dictionary=profile.grips[mount.grip] if held else profile.holsters[mount.holster]
		var bone:=sk.find_bone(binding.bone)
		var contact:Transform3D=profile.items[id].primary if held else profile.items[id].get("stow",profile.items[id].primary)
		if item_fit.get("id","") == id:
			node.visible = true
			held = item_fit.held
			binding = profile.grips[item_fit.grip] if held else profile.holsters[item_fit.holster]
			bone = sk.find_bone(binding.bone)
			contact = item_fit.primary if held else item_fit.stow
		var target:Transform3D=_socket_world(bone)*binding.frame
		if item_fit.get("id","") != id:
			var row := _prop_pose(id)
			if not row.is_empty() and row[1] != "base":
				binding = profile.grips[mount.grip]
				contact = profile.items[id].primary
				if row[1] == "free":
					target = actor_root.global_transform * Regrip.offset(row)
				else:
					bone = sk.find_bone(binding.bone)
					if row[1] == "other":
						var side := _support_side(binding.bone)
						var other := sk.find_bone(profile.rig.roles.get(side+"Hand",""))
						if other >= 0: bone = other
					target = _socket_world(bone) * _palm_frame(bone, binding.frame, row)
		node.global_transform=target*contact.affine_inverse()
		if held:contact_error_mm=actor_root.to_local(target.origin).distance_to(actor_root.to_local((node.global_transform*contact).origin))*1000.0
