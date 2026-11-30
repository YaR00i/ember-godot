@tool
extends RefCounted

const WORK_DIR := "user://animation-workshop/blender"
const HELPER := "res://addons/animation_workshop/blender_exchange.py"
const EDITOR_SETTING := "animation_workshop/blender_executable"
const BONE_TRACKS := [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]


static func clip_revision(clip: Animation, rig: Skeleton3D, library: AnimationLibrary) -> String:
	var state := {}
	for property in clip.get_property_list():
		if int(property.usage) & PROPERTY_USAGE_STORAGE:
			state[property.name] = clip.get(property.name)
	var rest := {}
	for index in rig.get_bone_count():
		rest[rig.get_bone_name(index)] = rig.get_bone_rest(index)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(var_to_bytes([state,rest,preload("profile.gd").read(library)]))
	return hash.finish().hex_encode().left(20)

static func bone_track(animation: Animation, track: int, skeleton: Skeleton3D, root: Node) -> bool:
	var path := animation.track_get_path(track)
	var node := root if path.get_name_count() == 0 else root.get_node_or_null(NodePath(path.get_concatenated_names()))
	return (
		animation.track_get_type(track) in BONE_TRACKS and path.get_subname_count() == 1
		and node == skeleton
		and skeleton.find_bone(path.get_subname(0)) >= 0
	)


static func export_clip(workshop: Node, source: Animation, clip_id: StringName, path: String) -> Error:
	var motion := workshop.get_node(workshop.get("player_path")) as AnimationPlayer
	var skeleton := workshop.get_node(workshop.get("skeleton_path")) as Skeleton3D
	return export_player_clip(motion, skeleton, source, clip_id, path, workshop.get("library") as AnimationLibrary)


static func export_player_clip(motion: AnimationPlayer, skeleton: Skeleton3D, source: Animation,
		clip_id: StringName, path: String, library_profile: AnimationLibrary = null) -> Error:
	var avatar := motion.get_node(motion.root_node)
	var copy := avatar.duplicate(0)
	# Transport one animated skeleton. ACT opens the saved costume on its own rig.
	var appearance: Node3D = avatar.get_meta("act_preview_visual") if avatar.has_meta("act_preview_visual") else null
	if appearance != null and not appearance.is_ancestor_of(skeleton):
		var extra := copy.get_node_or_null(avatar.get_path_to(appearance))
		if extra != null: extra.free()
		var original_visibility: Dictionary = avatar.get_meta("act_appearance_binding", {}).get("visibility", {})
		for mesh: MeshInstance3D in original_visibility:
			var base_mesh := copy.get_node_or_null(avatar.get_path_to(mesh)) as MeshInstance3D
			if base_mesh != null: base_mesh.visible = original_visibility[mesh]
	# Export only the addressed prop; other visible loadout items are not the clip's contact.
	var assignment:=preload("action.gd").settings(source)
	var selected_item:String=assignment.get("weapon","")
	for child in copy.get_children():
		if String(child.name).begins_with("WorkshopItem_") and String(child.name)!="WorkshopItem_"+selected_item:
			copy.remove_child(child);child.free()
	var prop:=copy.get_node_or_null(NodePath("WorkshopItem_"+selected_item))
	if not selected_item.is_empty() and prop == null:
		var definition: Dictionary = preload("profile.gd").read(library_profile).get("items",{}).get(selected_item,{})
		var prefab := load(definition.scene) as PackedScene if definition.has("scene") else null
		if prefab == null:
			copy.free()
			return ERR_DOES_NOT_EXIST
		prop = prefab.instantiate()
		prop.name = "WorkshopItem_"+selected_item
		copy.add_child(prop)
	if prop!=null and library_profile!=null:
		var item:Dictionary=preload("profile.gd").read(library_profile).items.get(selected_item,{})
		for part in prop.find_children("*","Node3D",true,false):
			var extras: Dictionary = part.get_meta("extras",{}).duplicate()
			extras.workshop_source_path = String(prop.get_path_to(part))
			part.set_meta("extras",extras)
		for spec in [["WorkshopGripPrimary","primary"],["WorkshopStowPrimary","stow"]]:
			var anchor:=Marker3D.new();anchor.name=spec[0];anchor.transform=item.get(spec[1],item.get("primary",Transform3D.IDENTITY));prop.add_child(anchor);anchor.owner=copy
		var definition_profile := preload("profile.gd").read(library_profile)
		var leading: String = definition_profile.grips.get(assignment.get("grip","right"),{}).get("bone","")
		var side := "left" if leading == definition_profile.rig.roles.get("rightHand","") else "right"
		var other: String = assignment.get("support_grip","")
		var palm: Dictionary = definition_profile.grips.get(side if other.is_empty() else other,{})
		for marker: Node3D in prop.find_children("*","Node3D",true,false):
			var role := preload("item_import.gd").contact_role(marker)
			if role.is_empty(): continue
			var wrist := Marker3D.new()
			wrist.name = "WorkshopWrist"+role.capitalize()
			marker.add_child(wrist)
			if palm.get("bone","") == definition_profile.rig.roles.get(side+"Hand",""):
				wrist.transform = palm.frame.affine_inverse()
	for copied_skeleton:Skeleton3D in copy.find_children("*","Skeleton3D",true,false):copied_skeleton.reset_bone_poses()
	if copy is Skeleton3D:
		copy.reset_bone_poses()
	# Blender receives a standard-material reference. Godot's authored materials
	# remain on the character; clip return replaces only compatible bone tracks.
	for mesh:MeshInstance3D in copy.find_children("*","MeshInstance3D",true,false):
		for shape in mesh.get_blend_shape_count():
			if String(mesh.mesh.get_blend_shape_name(shape)).begins_with("P_"):mesh.set_blend_shape_value(shape,0.0)
		for surface in mesh.mesh.get_surface_count():
			var old:=mesh.get_active_material(surface)
			if old is ShaderMaterial:
				var material:=StandardMaterial3D.new()
				var texture:Variant=old.get_shader_parameter("base_tex")
				var color:Variant=old.get_shader_parameter("lit_color")
				if texture is Texture2D:material.albedo_texture=texture
				if color is Color:material.albedo_color=color
				material.cull_mode=BaseMaterial3D.CULL_DISABLED
				mesh.set_surface_override_material(surface,material)
	for copied_player in copy.find_children("*", "AnimationPlayer", true, false):
		if is_instance_valid(copied_player):
			copied_player.free()
	var clip := source.duplicate() as Animation
	for track in range(clip.get_track_count() - 1, -1, -1):
		if not bone_track(clip, track, skeleton, avatar):
			clip.remove_track(track)
	# Blender evaluates quaternion component curves differently from Godot's
	# sparse spherical interpolation. Sample the exported copy at the author FPS.
	var reference:=clip.duplicate() as Animation
	for track in clip.get_track_count():
		var type := clip.track_get_type(track)
		if type != Animation.TYPE_ROTATION_3D:
			var last := clip.track_get_key_count(track) - 1
			if last < 0 or clip.track_get_key_time(track, last) <= clip.length:
				continue
			# Retained keys past a shortened clip must not extend its Blender timeline.
			var endpoint := reference.position_track_interpolate(track, clip.length) if type == Animation.TYPE_POSITION_3D \
				else reference.scale_track_interpolate(track, clip.length)
			while last >= 0 and clip.track_get_key_time(track, last) > clip.length:
				clip.track_remove_key(track, last)
				last -= 1
			clip.track_insert_key(track, clip.length, endpoint)
			continue
		for key in range(clip.track_get_key_count(track)-1,-1,-1):clip.track_remove_key(track,key)
		for frame in int(ceil(clip.length*60.0))+1:
			var at:=minf(frame/60.0,clip.length)
			clip.rotation_track_insert_key(track,at,reference.rotation_track_interpolate(track,at))
	if clip.get_track_count() == 0:
		copy.free()
		return ERR_INVALID_DATA
	if prop!=null and library_profile!=null:
		_bake_prop(copy,prop,clip,source,preload("profile.gd").read(library_profile),assignment)
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	player.root_node = ^".."
	copy.add_child(player)
	var library := AnimationLibrary.new()
	library.add_animation(clip_id, clip)
	player.add_animation_library(&"", library)
	# The editor's GLTFDocument skips unowned nodes. Own only the detached copy.
	for node in copy.find_children("*", "", true, false):
		node.owner = copy
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	state.bake_fps = 60.0
	var error := document.append_from_scene(copy, state)
	if error == OK:
		error = document.write_to_filesystem(state, path)
	if error == OK:
		var markers:={}
		for marker in source.get_marker_names():markers[String(marker)]=source.get_marker_time(marker)
		var metadata:={"format":"animation-workshop-clip","version":1,"markers":markers,"item_id":selected_item}
		if not assignment.get("bones", []).is_empty(): metadata.action_bones = assignment.bones
		if source.has_meta(&"workshop_pose_curves"):
			metadata.pose_curves = source.get_meta(&"workshop_pose_curves")
		if source.has_meta(&"workshop_pose_waypoints"):
			metadata.pose_waypoints = source.get_meta(&"workshop_pose_waypoints")
		if library_profile!=null:
			var profile:=preload("profile.gd").read(library_profile)
			metadata.contact_frames = contact_frames(profile, assignment, skeleton, avatar)
			metadata.item_scene = profile.items.get(selected_item,{}).get("scene","")
			if FileAccess.file_exists(metadata.item_scene): metadata.item_scene_sha256 = FileAccess.get_sha256(metadata.item_scene)
			metadata.support_contact = assignment.get("support_contact","off")
			metadata.draw_keys = assignment.get("draw_keys",[])
			metadata.regrip_keys = assignment.get("regrip_keys",[])
			metadata.starts_held = assignment.get("slot","") in ["unequip","held","cast","strike","guard"]
			metadata.grip_bone=profile.get("grips",{}).get(assignment.get("grip","right"),{}).get("bone","")
			var side := "left" if metadata.grip_bone == profile.get("rig",{}).get("roles",{}).get("rightHand","") else "right"
			var support_hand := skeleton.find_bone(profile.get("rig",{}).get("roles",{}).get(side+"Hand",""))
			if support_hand >= 0:
				var rest := skeleton.get_bone_global_rest(support_hand).basis
				if skeleton!=avatar: rest=_relative_transform(skeleton,avatar).basis*rest
				var q := rest.orthonormalized().get_rotation_quaternion()
				metadata.support_rest=[q.w,q.x,q.y,q.z]
			metadata.holster_bone=profile.get("holsters",{}).get(assignment.get("holster","back"),{}).get("bone","")
		FileAccess.open(path+".json",FileAccess.WRITE).store_string(JSON.stringify(metadata))
	copy.free()
	return error

## Published contact in model rest axes. Blender resolves it on the editable
## rig directly, independently of the animation sampled at a grip marker.
static func contact_frames(profile: Dictionary, assignment: Dictionary, rig: Skeleton3D, root: Node) -> Dictionary:
	var frames := {}
	for kind: String in ["grip", "holster"]:
		var binding: Dictionary = profile.get(kind + "s", {}).get(assignment.get(kind, "right" if kind == "grip" else "back"), {})
		var bone := rig.find_bone(binding.get("bone", ""))
		if bone < 0 or not binding.has("frame"): continue
		var rest := rig.get_bone_global_rest(bone).basis
		if rig != root: rest = _relative_transform(rig, root).basis * rest
		var frame: Transform3D = Transform3D(rest, Vector3.ZERO) * binding.frame
		var rows := []
		for i in 3:
			rows.append([frame.basis.x[i], frame.basis.y[i], frame.basis.z[i], frame.origin[i]])
		rows.append([0, 0, 0, 1])
		frames[kind + "_bone"] = {"bone":binding.bone, "frame":rows}
	return frames

static func _relative_transform(node:Node3D,root:Node3D)->Transform3D:
	var frame:=node.transform;var parent:=node.get_parent()
	while parent!=root and parent is Node3D:frame=parent.transform*frame;parent=parent.get_parent()
	return frame

static func _export_bone_pose(skeleton:Skeleton3D,bone:int)->Transform3D:
	# The export copy is detached: do not depend on SceneTree's skeleton update.
	var pose:=skeleton.get_bone_pose(bone);var parent:=skeleton.get_bone_parent(bone)
	while parent>=0:pose=skeleton.get_bone_pose(parent)*pose;parent=skeleton.get_bone_parent(parent)
	return pose

static func _bake_prop(root:Node3D,prop:Node3D,output:Animation,source:Animation,profile:Dictionary,assignment:Dictionary)->void:
	var skeleton:Skeleton3D=root if root is Skeleton3D else root.find_children("*","Skeleton3D",true,false)[0]
	var skeleton_frame:=Transform3D.IDENTITY if skeleton==root else _relative_transform(skeleton,root)
	var id:String=assignment.get("weapon","")
	if not profile.items.has(id):return
	var grip:Dictionary=profile.grips.get(assignment.get("grip","right"),{})
	var holster:Dictionary=profile.holsters.get(assignment.get("holster","back"),{})
	if grip.is_empty() or holster.is_empty():return
	var position_track:=output.add_track(Animation.TYPE_POSITION_3D);output.track_set_path(position_track,NodePath(String(prop.name)))
	var rotation_track:=output.add_track(Animation.TYPE_ROTATION_3D);output.track_set_path(rotation_track,NodePath(String(prop.name)))
	var scale_track:=output.add_track(Animation.TYPE_SCALE_3D);output.track_set_path(scale_track,NodePath(String(prop.name)))
	for frame in int(ceil(source.length*60.0))+1:
		var at:=minf(frame/60.0,source.length)
		skeleton.reset_bone_poses()
		for track in source.get_track_count():
			var path:=source.track_get_path(track)
			if not source.track_is_enabled(track) or path.get_subname_count()!=1:continue
			var bone:=skeleton.find_bone(path.get_subname(0))
			if bone<0:continue
			match source.track_get_type(track):
				Animation.TYPE_POSITION_3D:skeleton.set_bone_pose_position(bone,source.position_track_interpolate(track,at))
				Animation.TYPE_ROTATION_3D:skeleton.set_bone_pose_rotation(bone,source.rotation_track_interpolate(track,at))
				Animation.TYPE_SCALE_3D:skeleton.set_bone_pose_scale(bone,source.scale_track_interpolate(track,at))
		var held:bool=assignment.get("slot","") in ["unequip","held","cast","strike","guard"]
		for marker in source.get_marker_names():
			if source.get_marker_time(marker)<=at and marker in [&"grip",&"release"]:held=marker==&"grip"
		var binding:Dictionary=grip if held else holster
		var anchor:Transform3D=profile.items[id].primary if held else profile.items[id].get("stow",profile.items[id].primary)
		var pose:Transform3D=skeleton_frame*_export_bone_pose(skeleton,skeleton.find_bone(binding.bone))*binding.frame*anchor.affine_inverse()
		output.position_track_insert_key(position_track,at,pose.origin)
		output.rotation_track_insert_key(rotation_track,at,pose.basis.orthonormalized().get_rotation_quaternion())
		output.scale_track_insert_key(scale_track,at,pose.basis.get_scale())
	skeleton.reset_bone_poses()


static func import_clip(workshop: Node, original: Animation, clip_id: StringName, path: String) -> Animation:
	var motion := workshop.get_node(workshop.get("player_path")) as AnimationPlayer
	var skeleton := workshop.get_node(workshop.get("skeleton_path")) as Skeleton3D
	return import_player_clip(motion, skeleton, original, clip_id, path)


static func import_player_clip(motion: AnimationPlayer, skeleton: Skeleton3D, original: Animation,
		clip_id: StringName, path: String, existing_channels_only := false, keep_rest_tracks := false) -> Animation:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		return null
	var imported := document.generate_scene(state, 60.0, false, not (existing_channels_only or keep_rest_tracks))
	if imported == null:
		return null
	var result := _merge_bones(motion, skeleton, imported, original, clip_id, existing_channels_only, authored_channels(path))
	imported.free()
	if result!=null:
		sidecar_markers(result,path)
		var assignment := preload("action.gd").settings(result)
		if FileAccess.file_exists(path+".json"):
			var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(path+".json"))
			if metadata is Dictionary and metadata.get("pose_curves") is Dictionary:
				result.set_meta(&"workshop_pose_curves", metadata.pose_curves)
			if metadata is Dictionary and metadata.get("pose_waypoints") is Dictionary:
				result.set_meta(&"workshop_pose_waypoints", metadata.pose_waypoints)
			if not assignment.get("weapon","").is_empty() and metadata is Dictionary and metadata.get("item_id","")==assignment.weapon:
				var updated := assignment.duplicate(true)
				if metadata.has("regrip_keys"):
					if not preload("regrip.gd").valid(metadata.regrip_keys): return null
					updated.regrip_keys = metadata.regrip_keys
				updated.bones = held_arm_mask(result, updated, skeleton, authored_channels(path))
				if preload("action.gd").valid_contact_keys(metadata.get("draw_keys")): updated.draw_keys=metadata.draw_keys
				if metadata.get("support_contact") in ["off","secondary","draw"]: updated.support_contact=metadata.support_contact
				result.set_meta(preload("action.gd").META,updated)
	return result


static func import_new_clip(workshop: Node, path: String) -> Animation:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		return null
	var imported := document.generate_scene(state, 60.0)
	if imported == null:
		return null
	var players := imported.find_children("*", "AnimationPlayer", true, false)
	var result: Animation
	if players.size() == 1:
		var player := players[0] as AnimationPlayer
		var names := player.get_animation_list()
		if names.size() == 1:
			var original := Animation.new()
			original.length = player.get_animation(names[0]).length
			var motion := workshop.get_node(workshop.get("player_path")) as AnimationPlayer
			var skeleton := workshop.get_node(workshop.get("skeleton_path")) as Skeleton3D
			result = _merge_bones(motion, skeleton, imported, original, names[0])
	imported.free()
	if result!=null:sidecar_markers(result,path)
	return result


static func _merge_bones(motion: AnimationPlayer, target: Skeleton3D, imported: Node, original: Animation,
		clip_id: StringName, existing_channels_only := false, authored: Dictionary = {}) -> Animation:
	var players := imported.find_children("*", "AnimationPlayer", true, false)
	var skeletons := imported.find_children("*", "Skeleton3D", true, false)
	if players.size() != 1 or skeletons.size() != 1:
		return null
	var player := players[0] as AnimationPlayer
	var source_skeleton := skeletons[0] as Skeleton3D
	var source_root := player.get_node(player.root_node)
	var names := player.get_animation_list()
	if not player.has_animation(clip_id) and names.size() != 1:
		return null
	var clip := player.get_animation(clip_id if player.has_animation(clip_id) else StringName(names[0]))
	if clip.length <= 0.001:
		return null
	var target_path := motion.get_node(motion.root_node).get_path_to(target)
	var result := original.duplicate() as Animation
	result.length = clip.length
	var transferred := 0
	var original_tracks := {}
	var mask: Variant = preload("action.gd").settings(original).get("bones", [])
	if existing_channels_only:
		var target_root := motion.get_node(motion.root_node)
		for track in original.get_track_count():
			if bone_track(original, track, target, target_root):
				var bone := original.track_get_path(track).get_subname(0)
				original_tracks[[bone, original.track_get_type(track)]] = track
	for track in clip.get_track_count():
		if not bone_track(clip, track, source_skeleton, source_root):
			continue
		var bone := clip.track_get_path(track).get_subname(0)
		var from := source_skeleton.find_bone(bone)
		var to := target.find_bone(bone)
		var path := NodePath("%s:%s" % [target_path, bone])
		var type := clip.track_get_type(track)
		var old: int = original_tracks.get([bone, type], -1) if existing_channels_only else result.find_track(path, type)
		if existing_channels_only and (old < 0 or (not mask.is_empty() and String(bone) not in mask)) and not channel_was_edited(authored,bone,type):
			continue
		if to < 0 or not _compatible_bone(source_skeleton, from, target, to):
			return null
		if existing_channels_only and old >= 0:
			for key in range(result.track_get_key_count(old) - 1, -1, -1):
				result.track_remove_key(old, key)
			for key in clip.track_get_key_count(track):
				result.track_insert_key(old, clip.track_get_key_time(track, key), clip.track_get_key_value(track, key))
			transferred += 1
			continue
		if old >= 0:
			result.remove_track(old)
		var dst := result.add_track(type)
		result.track_set_path(dst, path)
		result.track_set_interpolation_type(dst, clip.track_get_interpolation_type(track))
		for key in clip.track_get_key_count(track):
			var time := clip.track_get_key_time(track, key) * result.length / clip.length
			result.track_insert_key(dst, time, clip.track_get_key_value(track, key))
		transferred += 1
	return result if transferred > 0 else null

## A grip may originally animate just the fingers. Explicitly posed arm channels
## become part of the held layer, while the rest of the body follows locomotion.
static func held_arm_mask(clip: Animation, slot: Dictionary, rig: Skeleton3D, authored: Dictionary) -> PackedStringArray:
	var bones := PackedStringArray(slot.get("bones", []))
	if authored.is_empty() or slot.get("role") != "stance" or slot.get("slot") != "held": return bones
	var groups: Dictionary = preload("profile.gd").describe_rig(rig).groups
	for track in clip.get_track_count():
		var path := clip.track_get_path(track)
		if path.get_subname_count() != 1 or not clip.track_is_enabled(track) or not clip.track_get_key_count(track): continue
		var bone := String(path.get_subname(0))
		if bone in bones or (bone not in groups.left_arm and bone not in groups.right_arm): continue
		if channel_was_edited(authored, bone, clip.track_get_type(track)): bones.append(bone)
	return bones


static func authored_channels(path: String) -> Dictionary:
	if not FileAccess.file_exists(path+".json"): return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path+".json"))
	if not data is Dictionary: return {}
	var channels: Dictionary = data.get("pose_channels", {}).duplicate(true)
	for bone in data.get("pose_waypoints", {}):
		for kind in data.pose_waypoints[bone]:
			if data.pose_waypoints[bone][kind].is_empty(): continue
			if not channels.has(bone): channels[bone] = []
			if kind not in channels[bone]: channels[bone].append(kind)
	return channels

static func channel_was_edited(channels: Dictionary, bone: StringName, type: int) -> bool:
	var key: String = {Animation.TYPE_POSITION_3D:"position",Animation.TYPE_ROTATION_3D:"rotation",Animation.TYPE_SCALE_3D:"scale"}.get(type,"")
	return not key.is_empty() and key in channels.get(String(bone),[])

static func sidecar_markers(clip:Animation,path:String)->void:
	if not FileAccess.file_exists(path+".json"):return
	var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(path+".json"))
	if not data is Dictionary or data.get("format")!="animation-workshop-clip":return
	for marker in clip.get_marker_names():clip.remove_marker(marker)
	for marker in data.get("markers",{}):clip.add_marker(marker,float(data.markers[marker]))

static func sidecar_grip(path:String,target:Skeleton3D)->Dictionary:
	return sidecar_binding(path,target,"grip")

static func sidecar_binding(path:String,target:Skeleton3D,key:String)->Dictionary:
	if not FileAccess.file_exists(path+".json"):return {}
	var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(path+".json"))
	if not data is Dictionary or not data.has(key):return {}
	var grip: Variant = data[key]
	if not grip is Dictionary or not grip.get("bone") is String: return {}
	if preload("returned_item_template.gd").read_matrix(grip.get("rest")) == null or preload("returned_item_template.gd").read_matrix(grip.get("frame")) == null: return {}
	var bone:=target.find_bone(grip.bone)
	if bone<0:return {}
	var axis:=Transform3D(Basis(Vector3.RIGHT,-PI/2),Vector3.ZERO)
	var source_rest:=axis*_row_matrix(grip.rest);var source_frame:=_row_matrix(grip.frame)
	var rest:=target.get_bone_global_rest(bone)
	# A contact frame includes the item's local axes as well as its position.
	# New sidecars label Blender Z-up explicitly; legacy unlabelled frames retain
	# their old interpretation instead of silently rotating authored bindings.
	var item_axes:=axis.basis.inverse() if grip.get("frame_axes","")=="blender_z_up" else Basis.IDENTITY
	return {"authored":true,"bone":String(grip.bone),"frame":Transform3D(rest.basis.inverse()*source_rest.basis*source_frame.basis*item_axes,rest.basis.inverse()*source_rest.basis*source_frame.origin),"title":"Хват из Blender" if key=="grip" else "Крепление из Blender","source":"Blender saved contact"}

# Explicitly captured bindings are item-specific so a correction to a sword
# does not move every object that uses the default right-hand socket.
static func returned_profile(library: AnimationLibrary, clip: Animation, rig: Skeleton3D, path: String) -> Dictionary:
	var result := returned_item_profile(library, clip, rig, path, library.resource_path)
	return result.get("profile", {})


static func returned_item_profile(library: AnimationLibrary, clip: Animation, rig: Skeleton3D, path: String, library_file: String, author_rig: Skeleton3D = null) -> Dictionary:
	var profile := preload("profile.gd").read(library)
	var assignment := preload("action.gd").settings(clip).duplicate(true)
	var item: String = assignment.get("weapon","")
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(path+".json")) if FileAccess.file_exists(path+".json") else {}
	if not metadata is Dictionary: return {"error":"Не удалось прочитать данные предмета из Blender."}
	if not profile.get("items",{}).has(item):
		if metadata.has("item_fit"):
			return {"error":"Форма предмета принадлежит библиотеке с его заготовкой. Открой клип этой библиотеки для возврата формы. Рабочая сцена сохранена."}
		return {}
	var updated := profile.duplicate(true)
	var fit: Dictionary = preload("returned_item_template.gd").apply(profile.items[item],item,metadata,path,library_file)
	if fit.has("error"): return fit
	var changed := fit.has("item")
	if changed: updated.items[item] = fit.item
	var size_adjustments = metadata.item_fit.get("socket_scale", {}) if metadata.get("item_fit") is Dictionary else {}
	if not size_adjustments is Dictionary: return {"error":"Некорректный масштаб точек крепления."}
	for kind in ["grip","holster"]:
		var binding := sidecar_binding(path, author_rig if author_rig != null else rig, kind)
		if not binding.is_empty() and author_rig != null and author_rig != rig:
			# Store contacts in library proportions. Playback adapts them to each actor.
			binding = preload("character_import.gd").adapt_binding(binding, author_rig, rig)
		if binding.is_empty():
			if metadata.has(kind): return {"error":"Не удалось сопоставить сохранённую точку крепления с костью: "+kind}
			continue
		var factor = size_adjustments.get(kind,1.0)
		if not (factor is float or factor is int) or not is_finite(float(factor)) or factor <= 0: return {"error":"Некорректный масштаб точки: "+kind}
		if factor != 1.0:
			var frame: Transform3D = binding.frame
			frame.basis = frame.basis.scaled(Vector3.ONE / float(factor))
			binding.frame = frame
		var key := item+"_mount"
		var section := "holsters"
		if kind=="grip":
			key = item+("_left" if binding.bone==profile.rig.roles.get("leftHand","") else "_right")
			section="grips"
		updated[section][key]=binding
		assignment[kind]=key
		if updated.get("loadout",{}).has(item): updated.loadout[item][kind]=key
		changed=true
	if changed: clip.set_meta(preload("action.gd").META,assignment)
	return {"profile":updated} if changed else {}

static func _row_matrix(rows:Array)->Transform3D:
	return Transform3D(Basis(Vector3(rows[0][0],rows[1][0],rows[2][0]),Vector3(rows[0][1],rows[1][1],rows[2][1]),Vector3(rows[0][2],rows[1][2],rows[2][2])),Vector3(rows[0][3],rows[1][3],rows[2][3]))


static func _compatible_bone(source: Skeleton3D, from: int, target: Skeleton3D, to: int) -> bool:
	var source_parent := source.get_bone_parent(from)
	var target_parent := target.get_bone_parent(to)
	if (source_parent < 0) != (target_parent < 0):
		return false
	if source_parent >= 0 and source.get_bone_name(source_parent) != target.get_bone_name(target_parent):
		return false
	var a := source.get_bone_rest(from)
	var b := target.get_bone_rest(to)
	return a.origin.distance_to(b.origin) < 0.005 and a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion()) < 0.015
