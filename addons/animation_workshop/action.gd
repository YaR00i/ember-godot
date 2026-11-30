@tool
extends RefCounted
## Action authoring lives with its Animation, inside the existing library.
## Bone names are explicit data, not a second cross-application region taxonomy.
const META := &"animation_action"
const LEFT := &"left_arm"

static func left_mask(skeleton: Skeleton3D) -> PackedStringArray:
	var root := skeleton.find_bone("J_Bip_L_Shoulder")
	var names := PackedStringArray()
	if root < 0:
		return names
	for index in skeleton.get_bone_count():
		var ancestor := index
		while ancestor >= 0 and ancestor != root:
			ancestor = skeleton.get_bone_parent(ancestor)
		if ancestor == root:
			names.append(skeleton.get_bone_name(index))
	return names

static func configure(clip: Animation, skeleton: Skeleton3D, title: String, fade_in := 0.15, fade_out := 0.20) -> Animation:
	var result := clip.duplicate() as Animation
	result.loop_mode = Animation.LOOP_NONE
	result.set_meta(&"ember_action", {"version":1, "slot":LEFT, "title":title.strip_edges(),
		"bones":left_mask(skeleton), "fade_in":fade_in, "fade_out":fade_out,
		"contexts":PackedStringArray(["stand", "walk"])})
	return result

static func settings(clip: Animation) -> Dictionary:
	var value: Variant = clip.get_meta(META, clip.get_meta(&"ember_action", {})) if clip != null else {}
	return value if value is Dictionary else {}

## The field primary input can invoke an action only after equipment transitions.
## A single slot was stored as a string before ordered bindings were introduced.
static func primary_sequence(binding: Variant) -> PackedStringArray:
	if binding is Array or binding is PackedStringArray: return PackedStringArray(binding)
	if binding is String or binding is StringName:
		if not str(binding).is_empty(): return PackedStringArray([binding])
	return PackedStringArray()


static func primary_eligible(data: Dictionary, weapon: String) -> bool:
	return (
		data.get("role") == "action" and data.get("weapon", "") == weapon
		and data.get("section", "combat") == "combat" and data.get("slot", "") not in ["equip", "unequip", "held"]
	)


static func validate(clip: Animation, skeleton: Skeleton3D) -> String:
	var data := settings(clip)
	if data.get("version") == 2:
		return validate_general(clip,skeleton)
	if data.get("version") != 1 or data.get("slot") != LEFT or str(data.get("title", "")).is_empty():
		return "Нужны название действия и слот «Левая рука»."
	if clip.length <= 0.0 or clip.loop_mode != Animation.LOOP_NONE:
		return "Действие должно быть конечным клипом."
	var allowed := left_mask(skeleton)
	var mask: Variant = data.get("bones")
	if not mask is PackedStringArray or mask.is_empty():
		return "Маска костей пуста."
	for name: String in mask:
		if name not in allowed:
			return "Кость вне левой руки: " + name
	for key in ["fade_in", "fade_out"]:
		var value: Variant = data.get(key)
		if not (value is float or value is int) or not is_finite(value) or value < 0.0 or value > clip.length:
			return "Переход должен укладываться в длину клипа."
	if data.fade_in + data.fade_out > clip.length:
		return "Переходы длиннее действия."
	if data.get("contexts") != PackedStringArray(["stand", "walk"]):
		return "В этом срезе доступны только стойка и ходьба."
	for track in clip.get_track_count():
		var path := clip.track_get_path(track)
		if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D and path.get_subname_count() == 1 and String(path.get_subname(0)) in mask:
			return ""
	return "В клипе нет вращений выбранной руки."

static func weight(clip: Animation, seconds: float) -> float:
	var data := settings(clip)
	if seconds < 0.0 or seconds >= clip.length:
		return 0.0
	var enter := 1.0 if data.fade_in <= 0.0 else smoothstep(0.0, data.fade_in, seconds)
	var leave := 1.0 if data.fade_out <= 0.0 else 1.0 - smoothstep(clip.length - data.fade_out, clip.length, seconds)
	return enter * leave

static func configure_general(clip:Animation, data:Dictionary)->Animation:
	var result:=clip.duplicate() as Animation
	var config:={"version":2,"title":"Действие","role":"action","slot":"action",
		"bones":PackedStringArray(),"contexts":PackedStringArray(["stand","walk"]),
		"fade_in":0.15,"fade_out":0.20,"priority":10,"weapon":"","grip":"right",
		"support_contact":"off","holster":"back","next_stance":"","protect_support":true}
	config.merge(data,true);config.version=2
	if config.role=="action":result.loop_mode=Animation.LOOP_NONE
	result.set_meta(META,config)
	return result

static func upgrade(clip:Animation)->Animation:
	var old:=settings(clip)
	if old.get("version")!=1:return clip.duplicate() as Animation
	var config:=old.duplicate(true)
	config.role="action";config.priority=10;config.weapon="";config.grip="right"
	return configure_general(clip,config)

static func validate_general(clip:Animation,skeleton:Skeleton3D)->String:
	var data:=settings(clip)
	if str(data.get("title","")).strip_edges().is_empty() or str(data.get("slot","")).is_empty():return "Укажи название и назначение движения."
	if data.get("role") not in ["action","stance"]:return "Выбери действие или стойку."
	if clip.length<=0.001:return "В клипе нет длительности."
	if data.role=="action" and clip.loop_mode!=Animation.LOOP_NONE:return "Действие должно завершаться; для цикла выбери стойку."
	var mask:Variant=data.get("bones")
	if not mask is PackedStringArray or mask.is_empty():return "Выбери части тела или всё тело."
	for bone:String in mask:
		if skeleton.find_bone(bone)<0:return "В выбранном скелете нет кости: "+bone
	for key in ["fade_in","fade_out"]:
		var value:Variant=data.get(key)
		if not (value is float or value is int) or not is_finite(value) or value<0.0 or value>clip.length:return "Переход должен укладываться в длину клипа."
	if data.fade_in+data.fade_out>clip.length:return "Сумма переходов длиннее движения."
	if not data.get("priority") is int or data.priority<0 or data.priority>100:return "Приоритет должен быть от 0 до 100."
	if not data.get("contexts") is PackedStringArray or data.contexts.is_empty():return "Выбери хотя бы один допустимый контекст."
	if not valid_contact_keys(data.get("draw_keys",[])): return "Повреждены ключи движения тетивы."
	if not preload("regrip.gd").valid(data.get("regrip_keys",[])): return "Повреждены ключи перехвата предмета."
	var support: String = data.get("support_contact","off")
	if support not in ["off","secondary","draw"]: return "Неизвестная точка второй руки."
	if support != "off" and str(data.get("weapon","")).is_empty(): return "Для второй руки выбери предмет."
	if clip.has_marker(&"support_on") and clip.has_marker(&"support_off") and clip.get_marker_time(&"support_on") >= clip.get_marker_time(&"support_off"):
		return "Отпускание второй руки должно идти после касания."
	for hand in data.get("hands",PackedStringArray()):
		if hand not in ["left_arm","right_arm"]:return "Неизвестная занятая рука: "+str(hand)
	if data.get("weapon","").is_empty() and (clip.has_marker(&"grip") or clip.has_marker(&"release")):return "Для захвата или отпускания выбери предмет."
	if not data.get("weapon","").is_empty():
		if data.slot=="equip" and not clip.has_marker(&"grip"):return "Для доставания нужен маркер «Взять»."
		if data.slot=="unequip" and not clip.has_marker(&"release"):return "Для уборки нужен маркер «Отпустить»."
	for time_name in clip.get_marker_names():
		var at:=clip.get_marker_time(time_name)
		if at<0.0 or at>clip.length:return "Маркер вне клипа: "+time_name
	for track in clip.get_track_count():
		var path:=clip.track_get_path(track)
		if clip.track_is_enabled(track) and clip.track_get_type(track) in [Animation.TYPE_ROTATION_3D,Animation.TYPE_POSITION_3D] and path.get_subname_count()==1 and String(path.get_subname(0)) in mask:return ""
	return "В выбранных частях тела нет анимационных ключей."

static func support_weight(clip: Animation, at: float) -> float:
	var weight: float = 1.0
	if clip.has_marker(&"support_on"):
		var on := clip.get_marker_time(&"support_on")
		weight *= smoothstep(on-.08,on,at)
	if clip.has_marker(&"support_off"):
		var off := clip.get_marker_time(&"support_off")
		weight *= 1.0-smoothstep(off,off+.08,at)
	return weight

# Positions are offsets in the marker parent's local axes. Keys are seconds, x, y, z.
static func contact_offset(keys: Array, seconds: float) -> Vector3:
	if keys.is_empty(): return Vector3.ZERO
	var hi := keys.bsearch_custom(seconds,func(key,time): return key[0]<time)
	var a: Array = keys[maxi(0,hi-1)]
	var b: Array = keys[mini(hi,keys.size()-1)]
	var start := Vector3(a[1],a[2],a[3])
	if b[0]<=a[0]: return start
	return start.lerp(Vector3(b[1],b[2],b[3]),clampf((seconds-a[0])/(b[0]-a[0]),0.0,1.0))

static func valid_contact_keys(keys: Variant) -> bool:
	if not keys is Array: return false
	var previous := -1.0
	for key in keys:
		if not key is Array or key.size()!=4: return false
		for number in key:
			if not (number is float or number is int) or not is_finite(number): return false
		if key[0]<0 or key[0]<=previous: return false
		previous=key[0]
	return true
