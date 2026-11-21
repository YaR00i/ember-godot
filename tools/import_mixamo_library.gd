extends SceneTree
## Offline authoring import. Run headless with fixed 30 FPS against the project's imported rig.
## Sources remain in the archive folder. Each output library uses the existing Workshop profile.
const Profile = preload("res://addons/animation_workshop/profile.gd")
const AVATAR := "res://assets/local_characters/hoshi/mira_avatar.scn"
const SAMPLE_FPS := 30
const SOURCE_PREFIX := "mixamorig_"
const SOURCE_META := &"mixamo_source"
const BODY_BONE_COUNT := 52

var source_folder := ""
var output_folder := ""
var selected_pack := ""
var source_aliases := {}
var target_aliases := {}
var authored: Skeleton3D
var track_paths: Array[NodePath] = []
var target_bones: Array[int] = []
var hips_index := -1
var rig_description := {}
var errors: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("source="): source_folder = argument.trim_prefix("source=")
		if argument.begins_with("output="): output_folder = argument.trim_prefix("output=")
		if argument.begins_with("pack="): selected_pack = argument.trim_prefix("pack=")
	if not source_folder.is_absolute_path() or not output_folder.is_absolute_path() or not DirAccess.dir_exists_absolute(source_folder) or DirAccess.make_dir_recursive_absolute(output_folder) != OK:
		printerr("Provide absolute source= and output= directories.")
		quit(2)
		return
	var mcp := root.get_node_or_null("MCPRuntime")
	if mcp != null: mcp.set_process(false)
	var avatar := (load(AVATAR) as PackedScene).instantiate()
	authored = avatar.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var motion := avatar.get_node("Motion") as AnimationPlayer
	var skeleton_path := motion.get_node(motion.root_node).get_path_to(authored)
	rig_description = Profile.describe_rig(authored)
	hips_index = authored.find_bone(rig_description.roles.hips)
	configure_bones(skeleton_path)
	if target_bones.size() != BODY_BONE_COUNT or hips_index < 0:
		printerr("VRoid destination rig mismatch: ", target_bones.size(), " mapped bones")
		avatar.free()
		quit(2)
		return
	var packs: Array[Dictionary] = []
	var started := Time.get_ticks_usec()
	for file in DirAccess.get_files_at(source_folder):
		if file == ".zip" or not file.ends_with(".zip") or (not selected_pack.is_empty() and file != selected_pack):
			continue
		var entry := await import_pack(file)
		if not entry.is_empty(): packs.append(entry)
	if packs.is_empty() or not errors.is_empty():
		printerr("MIXAMO_IMPORT_FAIL ", JSON.stringify(errors))
		avatar.free()
		quit(1)
		return
	var manifest := FileAccess.open(output_folder.path_join("index.json"), FileAccess.WRITE)
	if manifest == null:
		printerr("Cannot save import index: ", FileAccess.get_open_error())
		avatar.free()
		quit(1)
		return
	manifest.store_string(JSON.stringify({"version":1, "rig_scene":AVATAR, "packs":packs}, "\t"))
	manifest.close()
	var listed: Array[Dictionary] = []
	for pack in packs:
		listed.append({"id":pack.id, "file":pack.file, "title":pack.title, "scene":pack.scene})
	var lookup := FileAccess.open(output_folder.path_join("library_index.json"), FileAccess.WRITE)
	if lookup == null:
		printerr("Cannot save library index: ", FileAccess.get_open_error())
		avatar.free()
		quit(1)
		return
	lookup.store_string(JSON.stringify({"version":1, "libraries":listed}, "\t"))
	lookup.close()
	var total := 0
	for pack in packs: total += int(pack.source_count)
	print("MIXAMO_IMPORT_PASS packs=", packs.size(), " clips=", total, " ms=", (Time.get_ticks_usec()-started)/1000.0)
	avatar.free()
	quit()


func configure_bones(skeleton_path: NodePath) -> void:
	var names := {
		"Hips": ["Hips", "J_Bip_C_Hips"], "Spine": ["Spine", "J_Bip_C_Spine"],
		"Spine1": ["Chest", "J_Bip_C_Chest"], "Spine2": ["UpperChest", "J_Bip_C_UpperChest"],
		"Neck": ["Neck", "J_Bip_C_Neck"], "Head": ["Head", "J_Bip_C_Head"],
	}
	for side: String in ["Left", "Right"]:
		var code := "L" if side == "Left" else "R"
		for pair: Array in [
			["Shoulder","Shoulder"], ["Arm","UpperArm"], ["ForeArm","LowerArm"], ["Hand","Hand"],
			["UpLeg","UpperLeg"], ["Leg","LowerLeg"], ["Foot","Foot"], ["ToeBase","Toes"],
		]:
			var vroid: String = "ToeBase" if pair[0] == "ToeBase" else pair[1]
			names[side+pair[0]] = [side+pair[1], "J_Bip_%s_%s" % [code,vroid]]
		for finger: String in ["Index","Middle","Ring","Pinky","Thumb"]:
			var semantic := "Little" if finger == "Pinky" else finger
			var segments := ["Metacarpal", "Proximal", "Distal"] if finger == "Thumb" else ["Proximal", "Intermediate", "Distal"]
			for index in 3:
				names["%sHand%s%d" % [side,finger,index+1]] = [
					side+semantic+segments[index], "J_Bip_%s_%s%d" % [code,semantic,index+1]]
	for name: String in names:
		var pair: Array = names[name]
		source_aliases[SOURCE_PREFIX+name] = pair[0]
		target_aliases[pair[1]] = pair[0]
	for index in authored.get_bone_count():
		var bone := authored.get_bone_name(index)
		if not target_aliases.has(bone): continue
		target_bones.append(index)
		track_paths.append(NodePath("%s:%s" % [skeleton_path, bone]))


func title_id(label: String) -> String:
	var valid := RegEx.new()
	valid.compile("[^a-z0-9]+")
	return valid.sub(label.to_lower(), "_", true).strip_edges().trim_prefix("_").trim_suffix("_")


func import_pack(file: String) -> Dictionary:
	var archive := ZIPReader.new()
	if archive.open(source_folder.path_join(file)) != OK:
		errors.append("Cannot open archive " + file)
		return {}
	var title := file.get_basename()
	var id := "mixamo_" + title_id(title)
	var library := AnimationLibrary.new()
	var motions: Array[Dictionary] = []
	var stand: StringName
	var used := {}
	var pack_errors := errors.size()
	for entry: String in archive.get_files():
		if not entry.to_lower().ends_with(".fbx"): continue
		var animation_title := entry.get_file().get_basename()
		var entry_id := title_id(animation_title)
		if used.has(entry_id):
			entry_id += "_" + entry.sha256_text().substr(0, 8)
		used[entry_id] = true
		var source := archive.read_file(entry)
		var clip := await bake_clip(source, file, entry)
		if clip == null: continue
		var original := {
			"archive": file, "entry": entry, "source_id": title+"/"+entry,
			"sha256": "",
		}
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(source)
		original.sha256 = digest.finish().hex_encode()
		clip.resource_name = animation_title
		clip.set_meta(SOURCE_META, original)
		if library.add_animation(entry_id, clip) != OK:
			errors.append(original.source_id + ": duplicate or invalid clip ID")
			continue
		if stand.is_empty() and (entry_id == "idle" or entry_id.ends_with("_idle")):
			stand = entry_id
		var position_track := clip.get_track_count()-1
		var first := clip.position_track_interpolate(position_track, 0.0)
		var last := clip.position_track_interpolate(position_track, clip.length)
		var distance := 0.0
		for key in clip.track_get_key_count(position_track):
			var position: Vector3 = clip.track_get_key_value(position_track, key)
			distance = maxf(distance, Vector2(position.x-first.x, position.z-first.z).length())
		if distance > 0.35: clip.set_meta(&"preview_follow_hips", true)
		motions.append({"id":entry_id, "source":original, "seconds":clip.length,
			"keys":clip.track_get_key_count(position_track),
			"travel_m":[last.x-first.x, last.y-first.y, last.z-first.z]})
	archive.close()
	if motions.is_empty():
		errors.append(file + ": no supported motions")
	if errors.size() != pack_errors:
		return {}
	var reference_pose := stand.is_empty()
	if reference_pose:
		stand = &"reference_pose"
		var reference := Animation.new()
		reference.resource_name = "Исходная поза VRoid"
		reference.length = 1.0
		reference.loop_mode = Animation.LOOP_LINEAR
		library.add_animation(stand, reference)
	library.set_meta(Profile.META, {
		"version":1, "id":id, "title":"Mixamo · "+title, "scene":AVATAR,
		"rig":rig_description, "contexts":{"stand":stand},
		"items":{}, "grips":{}, "holsters":{},
	})
	var validation := Profile.validate(library, authored)
	if not validation.is_empty():
		errors.append(file + ": " + validation)
		return {}
	var filename := id + ".res"
	var error := ResourceSaver.save(library, output_folder.path_join(filename), ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		errors.append(file + ": " + error_string(error))
		return {}
	print("MIXAMO_IMPORT_PACK ", title, " clips=", motions.size(), " saved=", filename)
	return {"id":id, "file":filename, "title":"Mixamo · "+title, "scene":AVATAR,
		"source_count":motions.size(), "reference_pose":reference_pose, "clips":motions}


func bake_clip(bytes: PackedByteArray, file: String, entry: String) -> Animation:
	var doc := FBXDocument.new()
	var state := FBXState.new()
	var label := file + ":" + entry
	if bytes.is_empty() or doc.append_from_buffer(bytes, source_folder, state) != OK:
		errors.append(label + ": invalid FBX")
		return null
	var source_scene := doc.generate_scene(state, SAMPLE_FPS, true, true)
	if source_scene == null:
		errors.append(label + ": FBX scene not generated")
		return null
	var skeletons := source_scene.find_children("*", "Skeleton3D", true, false)
	var players := source_scene.find_children("*", "AnimationPlayer", true, false)
	if skeletons.size() != 1 or players.size() != 1 or players[0].get_animation_list().size() != 1:
		errors.append(label + ": expected one skeleton and one animation")
		source_scene.free()
		return null
	var source := skeletons[0] as Skeleton3D
	var player := players[0] as AnimationPlayer
	var clip_id := player.get_animation_list()[0]
	var source_clip := player.get_animation(clip_id)
	var mapped := 0
	for index in source.get_bone_count():
		var name := source.get_bone_name(index)
		if not source_aliases.has(name): continue
		source.set_bone_name(index, source_aliases[name])
		mapped += 1
	if mapped != BODY_BONE_COUNT or source_clip.length <= 0.0:
		errors.append(label + ": incomplete Mixamo rig or empty animation")
		source_scene.free()
		return null
	for index in source_clip.get_track_count():
		var path := source_clip.track_get_path(index)
		if path.get_subname_count() == 1 and source_aliases.has(path.get_subname(0)):
			source_clip.track_set_path(index, NodePath("%s:%s" % [path.get_concatenated_names(), source_aliases[path.get_subname(0)]]))
	var target := Skeleton3D.new()
	for index in authored.get_bone_count():
		var name := authored.get_bone_name(index)
		target.add_bone(target_aliases.get(name, name))
		target.set_bone_parent(index, authored.get_bone_parent(index))
		target.set_bone_rest(index, authored.get_bone_rest(index))
		target.set_bone_pose(index, authored.get_bone_rest(index))
	var retarget := RetargetModifier3D.new()
	retarget.profile = SkeletonProfileHumanoid.new()
	retarget.set_scale_enabled(false)
	source.add_child(retarget)
	retarget.add_child(target)
	root.add_child(source_scene)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var clip := Animation.new()
	clip.length = source_clip.length
	clip.loop_mode = source_clip.loop_mode
	for path in track_paths:
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, path)
	# Retain the original horizontal and vertical hip trajectory in the compatible bone track.
	var position_track := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(position_track, track_paths[target_bones.find(hips_index)])
	var sample := {"time":0.0, "pending":false, "valid":true}
	var capture := func() -> void:
		if not sample.pending: return
		sample.pending = false
		for index in target_bones.size():
			var rotation := target.get_bone_pose_rotation(target_bones[index])
			if not rotation.is_finite() or rotation.length_squared() < 0.00001:
				sample.valid = false
				return
			clip.rotation_track_insert_key(index, sample.time, rotation.normalized())
		var position := target.get_bone_pose_position(hips_index)
		if not position.is_finite():
			sample.valid = false
			return
		clip.position_track_insert_key(position_track, sample.time, position)
	retarget.modification_processed.connect(capture)
	player.play(clip_id, 0.0)
	var last_frame := ceili(clip.length * SAMPLE_FPS - 0.00001)
	for frame in last_frame+1:
		sample.time = minf(float(frame) / SAMPLE_FPS, clip.length)
		sample.pending = true
		player.seek(sample.time, true)
		await process_frame
		if sample.pending: await process_frame
		if sample.pending or not sample.valid:
			errors.append(label + ": missing or invalid pose at frame " + str(frame))
			source_scene.queue_free()
			return null
	retarget.modification_processed.disconnect(capture)
	source_scene.queue_free()
	return clip

