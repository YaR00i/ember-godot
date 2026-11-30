@tool
extends RefCounted
const Profile=preload("profile.gd")

static func import_template(path:String)->Dictionary:
	var document:=GLTFDocument.new();var state:=GLTFState.new()
	if document.append_from_file(path,state)!=OK:return {"error":"Не удалось открыть GLB предмета."}
	var model:=document.generate_scene(state)
	if not model.find_children("*","Skeleton3D",true,false).is_empty():model.free();return {"error":"Экспортируй выделенный шаблон предмета отдельно от персонажа."}
	var point:Node3D;var kind:="OBJECT";var secondary:Variant=null;var stow:Variant=null
	var legacy_stow:Array[Transform3D]=[];var stow_count:=0
	var contacts := {}
	var nodes:=[model];nodes.append_array(model.find_children("*","Node3D",true,false))
	for node:Node3D in nodes:
		# GLTFDocument retains Blender custom properties under the extras dictionary.
		var extras:Dictionary=node.get_meta("extras",{})
		kind=node.get_meta("workshop_weapon_kind",extras.get("workshop_weapon_kind",kind))
		var role:String=node.get_meta("workshop_weapon_role",extras.get("workshop_weapon_role",""))
		var clean:=String(node.name).replace(".","").replace("_","")
		if role=="Grip.Primary" or clean.begins_with("GripPrimary"):
			if point != null:
				model.free()
				return {"error":"Оставь одну основную точку Grip.Primary."}
			point=node
		var contact := contact_role(node)
		if not contact.is_empty():
			if contacts.has(contact):
				model.free()
				return {"error":"Повторяется точка предмета: "+contact}
			contacts[contact] = String(model.get_path_to(node))
		if contact == "secondary": secondary = _relative(node,model)
		if role=="Stow.Primary" or clean.begins_with("StowPrimary"):stow=_relative(node,model);stow_count+=1
		elif role=="Stow.Back" or clean.begins_with("StowBack"):legacy_stow.append(_relative(node,model))
	if stow_count>1 or (stow==null and legacy_stow.size()>1):model.free();return {"error":"Несколько точек уборки: оставь одну Stow.Primary (или прежнюю Stow.Back)."}
	if stow==null and legacy_stow.size()==1:stow=legacy_stow[0]
	# Unmarked props start at their local origin and can be fitted in the studio.
	var primary:=_relative(point,model) if point != null and point != model else Transform3D.IDENTITY
	for node in model.find_children("*","",true,false):node.owner=model
	var packed:=PackedScene.new()
	if packed.pack(model)!=OK:model.free();return {"error":"Не удалось подготовить предмет."}
	var directory:=Profile.USER_DIR.path_join("items");DirAccess.make_dir_recursive_absolute(directory)
	var number:=1;var id:="item_1"
	while FileAccess.file_exists(directory.path_join(id+".tscn")):number+=1;id="item_"+str(number)
	var file:=directory.path_join(id+".tscn");var error:=ResourceSaver.save(packed,file);model.free()
	if error!=OK:return {"error":"Не удалось сохранить личную копию предмета."}
	var item:={"title":path.get_file().get_basename(),"scene":file,"primary":primary,"template":kind}
	if not contacts.is_empty(): item.contacts = contacts
	if secondary!=null:item.secondary=secondary
	if stow!=null:item.stow=stow
	return {"error":"","id":id,"item":item}

static func contact_role(node: Node3D) -> String:
	var extras: Dictionary = node.get_meta("extras", {})
	var role := str(node.get_meta("workshop_weapon_role", extras.get("workshop_weapon_role", "")))
	var name_key := String(node.name).get_slice(" · ", 0).replace(".", "").replace("_", "").replace(" ", "").to_lower()
	if role == "Aim.Tip" or name_key == "aimtip": return "aim"
	if role == "Grip.Secondary" or name_key.begins_with("gripsecondary"): return "secondary"
	if role == "String.Draw" or name_key.begins_with("stringdraw"): return "draw"
	return ""

static func _relative(node:Node3D,root:Node3D)->Transform3D:
	var result:=node.transform;var parent:=node.get_parent()
	while parent!=root and parent is Node3D:result=parent.transform*result;parent=parent.get_parent()
	return result
