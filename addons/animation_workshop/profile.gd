@tool
extends RefCounted
## Profiles and assignments remain metadata of the existing AnimationLibrary.
const META:=&"animation_profile"
const Action=preload("action.gd")
const USER_DIR:="user://animation-workshop"
const BUILTIN_DIR:="res://content/animation_workshop"
const ROLES:={
	"hips":"J_Bip_C_Hips","spine":"J_Bip_C_Spine","chest":"J_Bip_C_Chest","neck":"J_Bip_C_Neck","head":"J_Bip_C_Head",
	"leftShoulder":"J_Bip_L_Shoulder","leftUpperArm":"J_Bip_L_UpperArm","leftLowerArm":"J_Bip_L_LowerArm","leftHand":"J_Bip_L_Hand",
	"rightShoulder":"J_Bip_R_Shoulder","rightUpperArm":"J_Bip_R_UpperArm","rightLowerArm":"J_Bip_R_LowerArm","rightHand":"J_Bip_R_Hand",
	"leftUpperLeg":"J_Bip_L_UpperLeg","leftLowerLeg":"J_Bip_L_LowerLeg","leftFoot":"J_Bip_L_Foot","leftToes":"J_Bip_L_ToeBase",
	"rightUpperLeg":"J_Bip_R_UpperLeg","rightLowerLeg":"J_Bip_R_LowerLeg","rightFoot":"J_Bip_R_Foot","rightToes":"J_Bip_R_ToeBase"}
const GROUP_TITLES:={"all":"Всё тело","left_arm":"Левая рука","right_arm":"Правая рука","upper":"Верх тела","head":"Голова","legs":"Ноги"}

static func read(library:AnimationLibrary)->Dictionary:
	var value:Variant=library.get_meta(META,library.get_meta(&"ember_animation_profile",{})) if library!=null else {}
	return value if value is Dictionary else {}

static func descendants(sk:Skeleton3D,root:int)->PackedStringArray:
	var result:=PackedStringArray()
	if root<0:return result
	for index in sk.get_bone_count():
		var parent:=index
		while parent>=0 and parent!=root:parent=sk.get_bone_parent(parent)
		if parent==root:result.append(sk.get_bone_name(index))
	return result

static func describe_rig(sk:Skeleton3D)->Dictionary:
	var roles:={};var all:=PackedStringArray()
	for key in ROLES:
		if sk.find_bone(ROLES[key])>=0:roles[key]=ROLES[key]
	for index in sk.get_bone_count():
		if String(sk.get_bone_name(index)).begins_with("J_Bip_"):all.append(sk.get_bone_name(index))
	var groups:={"all":all}
	for pair in [["left_arm","leftShoulder"],["right_arm","rightShoulder"],["upper","spine"],["head","neck"]]:
		var names:=PackedStringArray()
		for bone in descendants(sk,sk.find_bone(roles.get(pair[1],""))):
			if bone in all:names.append(bone)
		groups[pair[0]]=names
	groups.legs=descendants(sk,sk.find_bone(roles.get("leftUpperLeg","")))+descendants(sk,sk.find_bone(roles.get("rightUpperLeg","")))
	var rest:={}
	for index in sk.get_bone_count():rest[String(sk.get_bone_name(index))]=sk.get_bone_rest(index)
	return {"roles":roles,"groups":groups,"rest":rest}

static func supported(library:AnimationLibrary)->PackedStringArray:
	var result:=PackedStringArray();var profile:=read(library)
	for context in profile.get("contexts",{}):
		if library.has_animation(profile.contexts[context]):result.append(context)
	return result

static func contains_support(mask:PackedStringArray,rig:Dictionary)->bool:
	for bone in mask:
		if bone in rig.groups.get("legs",PackedStringArray()) or bone==rig.roles.get("hips",""):return true
	return false

static func validate(library:AnimationLibrary,sk:Skeleton3D)->String:
	var profile:=read(library)
	if profile.get("version")!=1 or str(profile.get("id","")).is_empty():return "В библиотеке нет профиля персонажа."
	if not ResourceLoader.exists(profile.get("scene","")):return "Не найдена модель персонажа."
	if supported(library).is_empty():return "Не назначена ни одна основа движения."
	for bone in profile.rig.rest:
		if sk.find_bone(bone)<0:return "Библиотека принадлежит другому скелету: "+bone
		var expected:Transform3D=profile.rig.rest[bone]
		var actual:=sk.get_bone_rest(sk.find_bone(bone))
		if expected.origin.distance_to(actual.origin)>0.0005 or expected.basis.get_rotation_quaternion().angle_to(actual.basis.get_rotation_quaternion())>0.001:
			if sk.get_bone_children(sk.find_bone(bone)).is_empty() and not _uses_joint(library, profile, bone): continue
			return "Изменилась исходная поза кости %s. Импортируй экспорт редактора как отдельный профиль." % bone
	for section in ["grips","holsters"]:
		for id in profile.get(section,{}):
			var binding:Variant=profile[section][id]
			if not binding is Dictionary or sk.find_bone(binding.get("bone",""))<0:return "Не найдена кость крепления: "+str(id)
			if not valid_frame(binding.get("frame")):return "Некорректное положение или поворот крепления: "+str(id)
	for id in profile.get("items",{}):
		var item:Dictionary=profile.items[id]
		if not ResourceLoader.exists(item.get("scene","")):return "Не найдена сцена предмета: "+str(id)
		if not valid_frame(item.get("primary")) or not valid_frame(item.get("stow",item.get("primary"))):return "Некорректная точка предмета: "+str(id)
	for id in profile.get("loadout",{}):
		var binding:Variant=profile.loadout[id]
		if not binding is Dictionary or not profile.items.has(id):return "Неизвестный предмет в наборе креплений: "+str(id)
		if not profile.grips.has(binding.get("grip","right")) or not profile.holsters.has(binding.get("holster","back")):return "Не найдены точки набора: "+str(id)
	for id in library.get_animation_list():
		var clip:=library.get_animation(id)
		if Action.settings(clip).is_empty():continue
		var error:=Action.validate(clip,sk)
		if not error.is_empty():return String(id)+": "+error
		var data:=Action.settings(clip)
		for context in data.contexts:
			if context not in supported(library):return "Для контекста «%s» пока не назначена основа."%context
		if data.get("weapon","")!="" and not profile.get("items",{}).has(data.weapon):return "Предмет не найден: "+data.weapon
		if data.get("weapon","")!="" and (not profile.get("grips",{}).has(data.get("grip","right")) or not profile.get("holsters",{}).has(data.get("holster","back"))):return "Не найден сохранённый хват или крепление."
		var next:String=data.get("next_stance","")
		if not next.is_empty() and next!="@base" and (not library.has_animation(next) or Action.settings(library.get_animation(next)).get("role")!="stance"):return "Не найдена следующая стойка: "+next
	return ""

## A split accessory chain may move its unanimated terminal marker in parent space.
static func _uses_joint(library: AnimationLibrary, profile: Dictionary, bone: String) -> bool:
	if bone in profile.rig.roles.values(): return true
	for section in ["grips", "holsters"]:
		for binding in profile.get(section, {}).values():
			if binding.get("bone", "") == bone: return true
	for id in library.get_animation_list():
		var clip := library.get_animation(id)
		if bone in Action.settings(clip).get("bones", []): return true
		for i in clip.get_track_count():
			var path := clip.track_get_path(i)
			if path.get_subname_count() == 1 and path.get_subname(0) == bone: return true
	return false


static func valid_frame(value:Variant)->bool:
	return value is Transform3D and value.is_finite() and absf(value.basis.determinant())>0.000001

static func source_error(library:AnimationLibrary)->String:
	var profile:=read(library)
	if profile.is_empty():return "У библиотеки нет профиля мастерской. Обычные клипы можно редактировать в штатной панели анимации Godot."
	for key in ["id","title","scene"]:
		if not profile.get(key) is String or String(profile[key]).is_empty():return "В профиле не заполнено поле «%s»."%key
	for key in ["rig","contexts","items","grips","holsters"]:
		if not profile.get(key) is Dictionary:return "В профиле не найден раздел «%s»."%key
	for key in ["rest","roles","groups"]:
		if not profile.rig.get(key) is Dictionary:return "В профиле не найден раздел скелета «%s»."%key
	for key in GROUP_TITLES:
		if not profile.rig.groups.get(key) is PackedStringArray and not profile.rig.groups.get(key) is Array:return "В профиле не найдена группа костей «%s»."%key
	if library.get_animation_list().is_empty():return "В выбранной библиотеке нет движений."
	if not ResourceLoader.exists(profile.scene):return "Не найдена модель выбранного профиля."
	return ""

static func migrate(library:AnimationLibrary)->Dictionary:
	var result:=library.duplicate(true) as AnimationLibrary
	var changed:=PackedStringArray()
	for id in result.get_animation_list():
		var clip:=result.get_animation(id)
		if Action.settings(clip).get("version")==1:
			result.add_animation(id,Action.upgrade(clip));changed.append(id)
	return {"library":result,"upgraded":changed,"legacy_staff":result.has_meta(&"ember_staff_profile")}

static func library_entries() -> Array[Dictionary]:
	var by_id := {}
	for child in DirAccess.get_directories_at(BUILTIN_DIR):
		var directory := BUILTIN_DIR.path_join(child)
		var index_path := directory.path_join("library_index.json")
		if not FileAccess.file_exists(index_path): continue
		var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(index_path))
		if not index is Dictionary or index.get("version") != 1 or not index.get("libraries") is Array: continue
		for entry in index.libraries:
			if not entry is Dictionary: continue
			var file: String = str(entry.get("file", ""))
			if file.get_file() != file or file.get_extension() not in ["tres", "res"]: continue
			var path := directory.path_join(file)
			if not ResourceLoader.exists(path, "AnimationLibrary"): continue
			by_id[file.get_basename()] = {"path":path, "title":str(entry.get("title", file)), "scene":str(entry.get("scene", ""))}
	for directory in [BUILTIN_DIR, USER_DIR]:
		if not DirAccess.dir_exists_absolute(directory): continue
		for file in DirAccess.get_files_at(directory):
			if not file.ends_with(".tres"): continue
			var path: String = directory.path_join(file)
			var library := load(path) as AnimationLibrary
			if library == null: continue
			var profile := read(library)
			by_id[file.get_basename()] = {"path":path, "title":profile.get("title", file), "scene":profile.get("scene", "")}
	var keys := by_id.keys()
	keys.sort()
	var result: Array[Dictionary] = []
	for key: String in keys: result.append(by_id[key])
	return result

static func library_paths() -> PackedStringArray:
	var result := PackedStringArray()
	for entry in library_entries():
		if String(entry.path).get_base_dir() in [BUILTIN_DIR, USER_DIR]:
			result.append(entry.path)
	return result


static func save(library:AnimationLibrary)->Error:
	var profile:=read(library)
	if not String(profile.get("id","")).is_valid_identifier():return ERR_INVALID_DATA
	DirAccess.make_dir_recursive_absolute(USER_DIR)
	return ResourceSaver.save(library,USER_DIR.path_join(String(profile.id)+".tres"))
