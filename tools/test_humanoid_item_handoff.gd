extends SceneTree
const Visual = preload("res://scripts/ember_hoshi_visual.gd")
const Profile = preload("res://addons/animation_workshop/profile.gd")
const Review = preload("res://addons/animation_workshop/review_set.gd")
const Action = preload("res://addons/animation_workshop/action.gd")
## Measure against the published palm, after all skeleton modifiers and ACT transfer.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var base_library = load("res://content/animation_workshop/hoshi.tres")
	var original = load(Profile.read(base_library).scene).instantiate()
	var base = Review.skeleton_in(original)
	var passed := true
	for i in 2:
		var path = Visual.KAI_AVATAR_PATH if i == 0 else Visual.MIRA_AVATAR_PATH
		var actor_id = "protagonist" if i == 0 else "mira"
		var model = load(path).instantiate()
		var library = Review.profile_for(base_library,base,original.get_node("Motion").get_node(original.get_node("Motion").root_node).get_path_to(base),path,model)
		model.free()
		if library == null:
			original.free()
			push_error("Could not adapt " + actor_id)
			quit(1)
			return
		var profile = Profile.read(library)
		var sample = "sword"
		var equip = Action.settings(library.get_animation("staff_draw")).duplicate(true)
		equip.title = "Меч · достать с пояса"
		equip.weapon = sample
		var held = Action.settings(library.get_animation("dagger_held")).duplicate(true)
		held.title = "Меч · пальцы на рукояти"
		held.weapon = sample
		held.bones = PackedStringArray(Array(held.bones).filter(func(grip):return not str(grip).ends_with("Hand") and not str(grip).ends_with("Arm") and not str(grip).ends_with("Shoulder")))
		library.add_animation("belt_sword_held",Action.configure_general(library.get_animation("dagger_held"),held))
		equip.next_stance = "belt_sword_held"
		var stow_data = Action.settings(library.get_animation("dagger_stow")).duplicate(true)
		profile.holsters["belt_sheath"] = {"authored":true,"bone":profile.rig.roles.hips,"title":"Пояс","frame":Transform3D(Basis.from_euler(Vector3(0.15,-0.12,0.1)),Vector3(-0.16,0.06,0.05))}
		equip.holster = "belt_sheath"
		stow_data.title = "Меч · убрать на пояс"
		stow_data.weapon = sample
		stow_data.holster = equip.holster
		library.add_animation("belt_sword_stow",Action.configure_general(library.get_animation("dagger_stow"),stow_data))
		profile.id = ("kai" if i == 0 else "mira")+"_belt_sword"
		profile.title = ("Кай" if i == 0 else "Мира")+" · меч на поясе"
		profile.loadout = {sample:{"visible":true,"grip":equip.grip,"holster":equip.holster}}
		library.set_meta(Profile.META,profile)
		library.add_animation("belt_sword_draw",Action.configure_general(library.get_animation("staff_draw"),equip))
		var actor := CharacterBody3D.new()
		root.add_child(actor)
		var visual := Visual.new()
		actor.add_child(visual)
		if not visual.setup(actor, 1, library, false, null, actor_id):
			actor.free()
			original.free()
			push_error("Could not load " + actor_id)
			quit(1)
			return
		visual.set_process(false)
		var runtime = visual.animation_runtime
		var driver:Skeleton3D = visual.skeleton
		driver.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
		var rig = driver
		if visual.avatar.has_meta("act_preview_visual"):
			var appearance = visual.avatar.get_meta("act_preview_visual")
			if appearance.get_meta("ember_replace_parts",[]).is_empty():rig = Review.skeleton_in(appearance)
		var report = {"draw":0.0,"walk":0.0,"run":0.0,"angle":0.0,"samples":0}
		var phase = ["draw"]
		var read_pose = func():
			if runtime.active_id != sample:return
			var grip:Dictionary = profile.grips[runtime.mounts[sample].grip]
			var expected:Transform3D = rig.global_transform*rig.get_bone_global_pose(rig.find_bone(grip.bone))*grip.frame
			var actual:Transform3D = runtime.mounts[sample].node.global_transform*profile.items[sample].primary
			report[phase[0]] = maxf(report[phase[0]],1000*expected.origin.distance_to(actual.origin))
			report.angle = maxf(report.angle,rad_to_deg(expected.basis.orthonormalized().get_rotation_quaternion().angle_to(actual.basis.orthonormalized().get_rotation_quaternion())))
			report.samples+=1
		driver.skeleton_updated.connect(read_pose)
		runtime.select_item(sample,equip.grip,equip.holster)
		var events := []
		runtime.marker_reached.connect(func(marker,id):events.append([str(marker),str(id)]))
		var err = runtime.play("belt_sword_draw")
		if not err.is_empty():
			actor.free()
			original.free()
			push_error(err)
			quit(1)
			return
		for cycle in ["draw","walk","run"]:
			phase[0] = cycle
			visual.speed_mps = {"draw":0.0,"walk":1.1,"run":4.0}[cycle]
			var slot:String = visual._select_motion()
			runtime.set_context(visual.animation_context())
			print("CLIP ",actor_id," ",cycle," ",slot)
			if cycle in ["walk","run"] and slot != cycle:passed = false
			visual.motion.play(slot)
			for k in 120:
				visual.motion.advance(1.0 / 60.0)
				driver.advance(1.0 / 60.0)
				await process_frame
		print("SLIP ",actor_id," ",report," HANDOFF ",runtime.handoff_error_mm," / ",runtime.handoff_angle_deg)
		passed = passed and report.samples > 239 and maxf(report.walk,report.run)<2 and report.angle<1 and runtime.handoff_error_mm<5 and runtime.handoff_angle_deg<5
		phase[0] = "draw"
		visual.speed_mps = 0
		visual.motion.play(visual._select_motion())
		runtime.set_context(&"stand")
		var release_error = runtime.play("belt_sword_stow")
		if not release_error.is_empty():passed = false
		for k in 125:
			visual.motion.advance(1.0 / 60.0)
			driver.advance(1.0 / 60.0)
			await process_frame
		print("RELEASE ",actor_id," ",runtime.handoff_error_mm," ",runtime.handoff_angle_deg)
		passed = passed and ["release","belt_sword_stow"] in events and ["grip","belt_sword_draw"] in events and runtime.active_id == "" and runtime.handoff_error_mm<5 and runtime.handoff_angle_deg<5
		actor.free()
	original.free()
	print("PASS handheld" if passed else "FAIL handheld")
	quit(0 if passed else 1)
