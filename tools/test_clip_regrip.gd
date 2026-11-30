extends SceneTree
const Preview = preload("res://addons/animation_workshop/preview.gd")
const Profile = preload("res://addons/animation_workshop/profile.gd")
const Action = preload("res://addons/animation_workshop/action.gd")
const Regrip = preload("res://addons/animation_workshop/regrip.gd")
const Exchange = preload("res://addons/animation_workshop/exchange.gd")
var problems: Array[String] = []

func check(ok: bool, title: String) -> void:
	if not ok: problems.append(title)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var lib := load("res://content/animation_workshop/hoshi.tres").duplicate(true) as AnimationLibrary
	var profile := Profile.read(lib)
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	var packed := PackedScene.new()
	packed.pack(box)
	box.free()
	var path := "user://regrip-test-%s.tscn" % OS.get_process_id()
	ResourceSaver.save(packed,path)
	profile.items.parcel = {"scene":path,"primary":Transform3D.IDENTITY,"stow":Transform3D.IDENTITY}
	lib.set_meta(Profile.META,profile)
	var stage := Preview.new()
	root.add_child(stage)
	var error := stage.open(lib)
	if not error.is_empty():
		printerr(error)
		quit(1)
		return
	var runtime := stage.assignments
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if args.size()!=2 or doc.append_from_file(args[1],state)!=OK:
			printerr("Expected the returned Kai clip and its original exchange GLB")
			quit(1)
			return
		var source := doc.generate_scene(state,60.0)
		root.add_child(source)
		var motion: AnimationPlayer = source.find_children("*","AnimationPlayer",true,false)[0]
		var skeleton: Skeleton3D = source.find_children("*","Skeleton3D",true,false)[0]
		var clip := Exchange.import_player_clip(motion,skeleton,lib.get_animation("sword_draw"),"sword_draw",args[0])
		var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]+".json"))
		check(clip != null and Action.settings(clip).get("regrip_keys",[]) == metadata.regrip_keys,"returned sword")
		source.free()
	var keys := [[0.1,"main",0,0,0,0,0,0,1],[0.2,"main",0,0,0,0,0,TAU,1],
		[0.3,"free",1,2,3,0,0,0,1],[0.5,"other",0.01,0,0,0.1,0.2,0.3,1]]
	var reversed := Regrip.retime(keys,0.0,0.7,1.0,true)
	check(Regrip.valid(reversed),"reverse chronology")
	check(Regrip.sample(reversed,0.25)[1]=="free","reverse parent")
	var mid := Regrip.offset(Regrip.sample(keys,0.15))
	check(is_equal_approx(mid.basis.get_rotation_quaternion().get_angle(),PI),"full spin midpoint")
	var data := Action.settings(lib.get_animation("staff_draw")).duplicate(true)
	data.weapon="parcel"
	data.regrip_keys=keys
	var clip := Action.configure_general(lib.get_animation("staff_draw"),data)
	lib.add_animation("parcel_transfer",clip)
	runtime.preview_attachment(clip,0.35)
	var parcel: Node3D = runtime.mounts.parcel.node
	var wrist := stage.skeleton.find_bone(profile.rig.roles.leftHand)
	var shift := Vector3(0.15,0.09,0)
	var free := parcel.global_transform
	check(free.is_equal_approx(runtime.actor_root.global_transform*Regrip.offset(keys[2])),"detached pose before grip marker")
	var hand := stage.skeleton.get_bone_global_pose(wrist)
	hand.origin += shift
	stage.skeleton.set_bone_global_pose(wrist,hand)
	runtime._update_item()
	check(free.is_equal_approx(parcel.global_transform),"detached from moving wrist")
	runtime.preview_attachment(clip,0.55)
	var attached := parcel.global_transform
	hand.origin += shift
	stage.skeleton.set_bone_global_pose(wrist,hand)
	runtime._update_item()
	check((parcel.global_position-attached.origin).is_equal_approx(stage.skeleton.global_transform.basis*shift),"follows second wrist")
	runtime.preview_attachment(clip,0.35)
	check(free.is_equal_approx(parcel.global_transform),"seek backward")
	runtime.clear_items()
	check(runtime.play("parcel_transfer").is_empty(),"game action")
	runtime._process_modification_with_delta(0.35)
	check(runtime.mounts.parcel.node.global_transform.is_equal_approx(free),"game and studio detached pose")
	stage.free()
	DirAccess.remove_absolute(path)
	for issue in problems: push_error(issue)
	print("CLIP REGRIP ","PASS" if problems.is_empty() else "FAIL")
	quit(0 if problems.is_empty() else 1)
