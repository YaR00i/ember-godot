extends SceneTree

const Catalog = preload("res://addons/ember_animation/ember_animation_catalog.gd")
const Bridge = preload("res://addons/ember_animation/native_blender_exchange.gd")

var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1

func selective_return() -> void:
	var selection := preload("res://addons/animation_workshop/return_selection.gd")
	var rig := Skeleton3D.new()
	for name in ["Pelvis","Elbow","Hand"]: rig.add_bone(name)
	rig.set_bone_parent(1,0)
	rig.set_bone_parent(2,1)
	var source := Animation.new()
	for bone in ["Pelvis","Elbow","Hand"]:
		var tr := source.add_track(Animation.TYPE_ROTATION_3D)
		source.track_set_path(tr,NodePath("Rig:"+bone))
		source.track_insert_key(tr,0,Quaternion.IDENTITY)
	source.add_marker(&"grip",.4)
	var edited := source.duplicate(true) as Animation
	edited.track_insert_key(0,.5,Quaternion(Vector3.UP,.4))
	edited.track_insert_key(1,.5,Quaternion(Vector3.RIGHT,.2))
	edited.set_meta(selection.POINTS,{"Pelvis":{"rotation":[.5]},"Elbow":{"rotation":[.5]}})
	edited.set_meta(selection.CURVES,{"channels":{"p":["Pelvis","rotation"],"e":["Elbow","rotation"]},"curves":[["p",0],["e",0]]})
	edited.remove_marker(&"grip")
	edited.add_marker(&"grip",.6)
	var differences := selection.changes(source,edited,rig,{})
	check(differences.size()==2 and differences.has("Pelvis/rotation") and differences.has("Elbow/rotation"),"Inherited hand movement is not a separate edit")
	var result := selection.merge(source,edited,{"Pelvis/rotation":true})
	check(result.track_get_key_count(result.find_track(^"Rig:Pelvis",Animation.TYPE_ROTATION_3D))==2,"Copy pelvis rotation")
	check(result.track_get_key_count(result.find_track(^"Rig:Elbow",Animation.TYPE_ROTATION_3D))==1,"Preserve elbow")
	check(result.get_meta(selection.POINTS).keys()==["Pelvis"] and result.get_meta(selection.CURVES).curves==[["p",0]],"Only selected waypoints and curves")
	check(is_equal_approx(result.get_marker_time(&"grip"),.4),"Preserve grip marker on a body-only return")
	var prop := selection.merge(source,edited,{selection.ITEM:true})
	check(is_equal_approx(prop.get_marker_time(&"grip"),.6) and prop.track_get_key_count(0)==1,"Item-only return preserves body")
	rig.free()

func _initialize() -> void:
	selective_return()
	var directory := OS.get_temp_dir().path_join("ember-review-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(directory)
	var job_file := Bridge.review_job_file(directory, "shared.tres", &"staff_draw")
	var blend := directory.path_join("pose-draft.blend")
	var output := directory.path_join("return.glb")
	var catalog := Catalog.new()
	var clip := Animation.new()
	clip.set_meta(&"workshop_pose_waypoints", {"Wrist": [0.6], "Elbow": [0.5]})
	var job := {"path": output, "original": catalog._bridge_clip_state(clip)}
	check(Bridge.store_review_job(job_file, job) == OK, "Save session")
	check(catalog._review_clip_matches(Bridge.load_review_job(job_file), clip), "Restore session")
	check(Bridge.load_review_job(Bridge.review_job_file(directory, "other.tres", &"staff_draw")).is_empty(), "Isolate libraries")
	clip.set_meta(&"workshop_pose_waypoints", {"Elbow": [0.5], "Wrist": [0.6]})
	check(catalog._review_clip_matches(job, clip), "Initial return accepts reordered nested waypoint data")
	clip.set_meta(&"workshop_pose_waypoints", {"Elbow": [0.4], "Wrist": [0.6]})
	check(not catalog._review_clip_matches(job, clip), "Reject moved waypoint")
	clip.set_meta(&"workshop_pose_waypoints", {"Elbow": [0.5], "Wrist": [0.6]})
	job.original_on_disk = catalog._bridge_clip_state(clip)
	check(Bridge.store_review_job(job_file, job) == OK, "Save return receipt")
	check(catalog._review_clip_matches(Bridge.load_review_job(job_file), clip), "Accept reloaded metadata order")
	clip.length = 2.0
	check(not catalog._review_clip_matches(job, clip), "Reject conflicting edits")
	FileAccess.open(blend, FileAccess.WRITE).store_string("saved scene")
	FileAccess.open(output, FileAccess.WRITE).store_string("clip")
	var revision := FileAccess.get_sha256(blend)
	check(Bridge.saved_act_scene(directory) == blend, "Find saved scene")
	check(not Bridge.ready_return(output, blend, revision), "Reject partial export")
	FileAccess.open(output + ".json", FileAccess.WRITE).store_string(JSON.stringify({"working_revision": revision}))
	check(Bridge.ready_return(output, blend, revision), "Accept matching export")
	check(not Bridge.ready_return(output, blend, "new revision"), "Reject stale export")
	var prop_info := directory.path_join("source.glb.json")
	FileAccess.open(prop_info, FileAccess.WRITE).store_string('{"item_id":"sword"}')
	check(not Bridge.ready_return(output, blend, revision), "Regenerate old item return from the saved scene")
	FileAccess.open(output + ".json", FileAccess.WRITE).store_string(JSON.stringify({"working_revision": revision, "item_fit_source_hash":"fixture"}))
	check(Bridge.ready_return(output, blend, revision), "Current item return is ready")
	DirAccess.remove_absolute(prop_info)
	var lib_path := directory.path_join("shared.tres")
	var cached := AnimationLibrary.new()
	cached.add_animation(&"cast", clip)
	var on_disk := cached.duplicate(true) as AnimationLibrary
	var other := Animation.new()
	other.length = 2.5
	on_disk.add_animation(&"stow", other)
	check(ResourceSaver.save(on_disk, lib_path) == OK, "Prepare concurrent library")
	var local_session := {"original": catalog._bridge_clip_state(clip)}
	var edited := clip.duplicate() as Animation
	edited.length = 3.0
	check(catalog._save_bridge_clip(cached, lib_path, &"cast", edited, clip, {}, {}, local_session), "Return to current library")
	var merged := ResourceLoader.load(lib_path, "AnimationLibrary", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
	check(merged.has_animation(&"stow") and merged.get_animation(&"stow").length == 2.5, "Preserve separately edited stow clip")
	check(merged.get_animation(&"cast").length == 3.0, "Persist returned cast")
	# A fit belongs to one item. Preserve a concurrent edit to another and
	# decline to overwrite a replacement of the same scene on disk.
	var previous := {"items":{"sword":{"scene":"old"},"staff":{"scene":"staff"}}}
	var desired := previous.duplicate(true)
	desired.items.sword.scene = "fitted"
	var elsewhere := previous.duplicate(true)
	elsewhere.items.staff.scene = "staff-edited"
	cached.set_meta(Bridge.Profile.META,previous)
	merged.set_meta(Bridge.Profile.META,elsewhere)
	check(ResourceSaver.save(merged,lib_path) == OK,"Prepare parallel prop fit")
	check(catalog._save_bridge_clip(cached,lib_path,&"cast",edited,edited,desired),"Independent prop fits merge")
	merged = ResourceLoader.load(lib_path,"AnimationLibrary",ResourceLoader.CACHE_MODE_IGNORE)
	check(Bridge.Profile.read(merged).items.staff.scene == "staff-edited","Keep concurrent staff scene")
	var conflict := Bridge.Profile.read(merged).duplicate(true)
	conflict.items.sword.scene = "another-sword"
	merged.set_meta(Bridge.Profile.META,conflict)
	check(ResourceSaver.save(merged,lib_path) == OK,"Prepare replaced sword")
	var final_fit := Bridge.Profile.read(cached).duplicate(true)
	final_fit.items.sword.scene = "another-fit"
	catalog.feedback = Label.new()
	catalog.add_child(catalog.feedback)
	check(not catalog._save_bridge_clip(cached,lib_path,&"cast",edited,edited,final_fit),"Keep externally replaced item")
	catalog.free()
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)
	print("REVIEW_CLIP_SESSION ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
