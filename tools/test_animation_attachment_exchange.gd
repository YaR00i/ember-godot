extends SceneTree
const Preview=preload("res://addons/animation_workshop/preview.gd")
const Profile=preload("res://addons/animation_workshop/profile.gd")
const Exchange=preload("res://addons/animation_workshop/exchange.gd")
const ItemImport=preload("res://addons/animation_workshop/item_import.gd")
var errors:Array[String]=[]
func _initialize():run.call_deferred()
func check(ok:bool,message:String):
	if not ok:errors.append(message);push_error(message)
func run():
	var args:=OS.get_cmdline_user_args();var directory:String=args[0];var verify:bool="--verify" in args
	var item_id:String=args[args.find("--item")+1] if "--item" in args else "staff"
	var library:AnimationLibrary=load("res://content/animation_workshop/hoshi.tres").duplicate(true)
	if "--simple" in args:library=load(directory.get_base_dir().path_join("contact-examples.tres")).duplicate(true)
	var profile:=Profile.read(library)
	var holster_id:String={"staff":"back","sword":"side","dagger":"rear_belt"}[item_id] if "--simple" in args else "back"
	if "--simple" not in args:
		var stow:=Transform3D(Basis.IDENTITY,Vector3(.03,0,0))
		profile.items.staff.stow=stow;profile.holsters.back.frame=profile.holsters.back.frame*stow
	library.set_meta(Profile.META,profile)
	var stage:=Preview.new();root.add_child(stage);check(stage.open(library).is_empty(),"open exchange fixture")
	stage.assignments.active=false;stage.assignments.select_item(item_id,"right",holster_id)
	if not verify:
		check(Exchange.export_clip(stage,library.get_animation(item_id+"_draw"),StringName(item_id+"_draw"),directory.path_join("contact-source.glb"))==OK,"export standard GLB")
		if library.has_animation("wave"):check(Exchange.export_clip(stage,library.get_animation("wave"),&"wave",directory.path_join("wave-source.glb"))==OK,"export no-item clip")
	else:
		var path:=directory.path_join("contact-return.glb")
		var clip:=Exchange.import_clip(stage,library.get_animation(item_id+"_draw"),StringName(item_id+"_draw"),path)
		check(clip!=null and clip.has_marker(&"grip"),"returned animation and marker")
		var p:=Profile.read(library)
		for spec in [["grip",p.grips.right],["holster",p.holsters[holster_id]]]:
			var binding:=Exchange.sidecar_binding(path,stage.skeleton,spec[0])
			check(not binding.is_empty(),"returned "+spec[0])
			if not binding.is_empty():
				var mm:float=binding.frame.origin.distance_to(spec[1].frame.origin)*1000.
				var degrees:float=rad_to_deg(binding.frame.basis.get_rotation_quaternion().angle_to(spec[1].frame.basis.get_rotation_quaternion()))
				print("BINDING_ROUNDTRIP ",spec[0]," mm=",mm," degrees=",degrees)
				check(mm<.1 and degrees<.1,"binding coordinates "+spec[0])
		var imported:=ItemImport.import_template(directory.path_join("item-anchors.glb"))
		check(imported.error.is_empty(),"template import")
		if imported.error.is_empty():check(imported.item.has("stow") and imported.item.stow.origin.distance_to(imported.item.primary.origin)>.01,"separate item anchors imported")
		var legacy:=ItemImport.import_template(directory.path_join("item-legacy-anchor.glb"))
		check(legacy.error.is_empty() and legacy.item.has("stow"),"legacy Stow.Back imported")
		await compare_reference(directory)
	stage.queue_free();await process_frame
	print("ATTACHMENT_EXCHANGE ","PASS" if errors.is_empty() else "FAIL",errors);quit(0 if errors.is_empty() else 1)

func load_reference(path:String)->Dictionary:
	var doc:=GLTFDocument.new();var state:=GLTFState.new()
	if doc.append_from_file(path,state)!=OK:return {}
	var node:=doc.generate_scene(state,60.);root.add_child(node)
	var motion:AnimationPlayer=node.find_children("*","AnimationPlayer",true,false)[0]
	motion.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var clip:StringName=motion.get_animation_list()[0]
	motion.play(clip)
	var prop:Node3D
	for child in node.find_children("*","Node3D",true,false):
		if String(child.name).begins_with("WorkshopItem_"):prop=child;break
	return {"root":node,"motion":motion,"prop":prop,"clip":clip}

func compare_reference(directory:String):
	var a:=load_reference(directory.path_join("contact-source.glb"));var b:=load_reference(directory.path_join("contact-return.glb"))
	var mm:=0.;var degrees:=0.
	for time in [0.,.1,.25,.5,.6,.75,1.,1.4]:
		a.motion.seek(time,true);b.motion.seek(time,true);await process_frame
		var x:Transform3D=a.root.global_transform.affine_inverse()*a.prop.global_transform
		var y:Transform3D=b.root.global_transform.affine_inverse()*b.prop.global_transform
		mm=maxf(mm,x.origin.distance_to(y.origin)*1000.)
		degrees=maxf(degrees,rad_to_deg(x.basis.orthonormalized().get_rotation_quaternion().angle_to(y.basis.orthonormalized().get_rotation_quaternion())))
	check(mm<.1 and degrees<.1,"reference item trajectory survives Blender")
	print("PROP_TRAJECTORY_ROUNDTRIP max_mm=",mm," max_degrees=",degrees)
	a.root.queue_free();b.root.queue_free()
	if FileAccess.file_exists(directory.path_join("wave-source.glb")):
		var wave:=load_reference(directory.path_join("wave-source.glb"));check(wave.prop==null,"no unrelated props in gesture export");wave.root.queue_free()
	await process_frame
