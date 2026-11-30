extends SceneTree
const Preview = preload("res://addons/animation_workshop/preview.gd")
const Profile = preload("res://addons/animation_workshop/profile.gd")
const Action = preload("res://addons/animation_workshop/action.gd")
const ItemImport = preload("res://addons/animation_workshop/item_import.gd")
const Exchange = preload("res://addons/animation_workshop/exchange.gd")

var errors: Array[String] = []
func check(ok: bool, title: String) -> void:
	if not ok:
		errors.append(title)
		push_error(title)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var directory := OS.get_cmdline_user_args()[0].get_base_dir()
	for who in ["hoshi","mana"]:
		var library := load("res://content/animation_workshop/"+who+".tres").duplicate(true) as AnimationLibrary
		var profile := Profile.read(library)
		if not profile.grips.has("left"):
			profile.grips.left = {"bone":profile.rig.roles.leftHand,"frame":Transform3D.IDENTITY,"title":"Левая ладонь"}
		for kind in ["sword","bow"]:
			var asset: Node3D = load("res://content/animation_workshop/"+kind+".tscn").instantiate()
			var document := GLTFDocument.new()
			var state := GLTFState.new()
			var file := directory.path_join(kind+".glb")
			check(document.append_from_scene(asset,state)==OK and document.write_to_filesystem(state,file)==OK,"export item")
			asset.free()
			var result := ItemImport.import_template(file)
			var key := "draw" if kind=="bow" else "secondary"
			check(result.get("item",{}).get("contacts",{}).has(key),"import "+key)
			if not result.has("item"): continue
			profile.items[kind] = result.item
			library.set_meta(Profile.META,profile)
			var stage := Preview.new()
			root.add_child(stage)
			check(stage.open(library).is_empty(),"open "+who)
			var rt := stage.assignments
			rt.active = false
			var sk := stage.skeleton
			var template := library.get_animation("staff_held")
			var data := Action.settings(template).duplicate(true)
			var side := "right" if kind=="bow" else "left"
			var lead := "left" if kind=="bow" else "right"
			data.merge({"weapon":kind,"support_contact":key,"grip":lead,"fade_in":0.0,"fade_out":0.0},true)
			var clip := Action.configure_general(template,data)
			library.add_animation("test_contact",clip)
			check(rt.select_item(kind,lead,"back").is_empty(),"select "+kind)
			rt.active_id=kind
			rt._sync_selection()
			check(rt.set_stance("test_contact").is_empty(),"activate "+key)
			if rt.stance.is_empty():
				stage.free()
				continue
			rt.stance.weight=1
			rt._update_item()
			var marker: Node3D = rt.mounts[kind].contacts[key]
			var upper := sk.find_bone(profile.rig.roles[side+"UpperArm"])
			var wrist := sk.find_bone(profile.rig.roles[side+"Hand"])
			var palm: Transform3D = profile.grips[side].frame
			var shoulder := sk.get_bone_global_pose(upper).origin
			var rest := sk.get_bone_global_pose(wrist)
			var driver: int = sk.find_bone(profile.rig.roles[lead+"Hand"])
			var driver_pose := sk.get_bone_global_pose(driver)
			for frame in 3:
				var goal := rest
				goal.origin=shoulder.lerp(rest.origin,.68)+Vector3(0,-.04,.02*frame)
				marker.global_transform=sk.global_transform*goal*palm
				rt._apply_support()
				var error := sk.get_bone_global_pose(wrist).origin.distance_to(goal.origin)*1000.0
				check(error < 1,who+" "+key+" contact mm="+str(error))
				check(sk.get_bone_global_pose(driver).is_equal_approx(driver_pose),"leading hand changed")
			sk.reset_bone_poses()
			rt.stance.clip.add_marker(&"support_off",.1)
			rt.stance.seconds=.25
			var before := sk.get_bone_global_pose(wrist)
			rt._apply_support()
			check(before.is_equal_approx(sk.get_bone_global_pose(wrist)),"release FK")
			rt.stance.clip.remove_marker(&"support_off")
			rt.clear_items()
			if who=="hoshi":
				if kind=="bow":
					data.draw_keys=[[0.0,0.0,0.0,0.0],[.15,0.0,0.0,-.12],[.30,0.0,0.0,0.0]]
					clip=Action.configure_general(clip,data)
					check(Action.contact_offset(data.draw_keys,.075).is_equal_approx(Vector3(0,0,-.06)),"interpolate string")
					clip.add_marker(&"support_off",.25)
				library.add_animation("test_contact",clip)
				var file_prefix := "held" if kind=="sword" else "draw"
				check(Exchange.export_player_clip(stage.motion,sk,clip,"test_contact",directory.path_join(file_prefix+".glb"),library)==OK,"export item from profile")
				check(ResourceSaver.save(clip,directory.path_join(file_prefix+".tres"),ResourceSaver.FLAG_BUNDLE_RESOURCES)==OK,"save reference movement")
				if kind=="sword":
					var draw := library.get_animation("staff_draw")
					var take := Action.settings(draw).duplicate(true)
					take.weapon=kind
					draw=Action.configure_general(draw,take)
					draw.add_marker(&"release",draw.length*.94)
					check(Exchange.export_player_clip(stage.motion,sk,draw,"equip",directory.path_join("equip.glb"),library)==OK,"export grip and release")
			stage.free()
	print("SUPPORT_CONTACT ",errors)
	quit(0 if errors.is_empty() else 1)
