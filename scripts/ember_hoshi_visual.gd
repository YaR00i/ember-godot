extends Node3D
## Presentation only: native Hoshi model and baked clips. EmberPlayer owns motion.
const AVATAR_PATH="res://assets/local_characters/hoshi/avatar.scn"
const MiraEyeGaze = preload("res://scripts/ember_mira_eye_gaze.gd")
const MIRA_AVATAR_PATH := "res://assets/local_characters/hoshi/mira_avatar.scn"
const KAI_AVATAR_PATH := "res://assets/local_characters/kai/avatar.scn"
const MOTION_PATH="res://assets/local_characters/hoshi/motion.res"
const PREWARM_PATH="res://shaders/ember_hoshi_prewarm.tres"
const CROWD_SHADOW_PATH := "res://assets/local_characters/hoshi/crowd_shadow.res"
const Outline=preload("res://shaders/ember_hoshi_outline.gdshader")
const CharacterOutline=preload("res://scripts/ember_character_outline.gd")
const WorldToon=preload("res://shaders/ember_act_character.gdshader")
const ActHair=preload("res://scripts/ember_act_hair.gd")
const ActAppearance = preload("res://addons/ember_animation/act_preview_bridge.gd")
const CharacterLibrary = preload("res://scripts/ember_character_library.gd")
const AnimationDistanceLod=preload("res://scripts/ember_animation_distance_lod.gd")
const MIRA_STAFF_PATH := "res://scenes/props/ember_mira_trial_staff.tscn"
const MIRA_BACK_WEAPON_SOCKET_PATH := "res://scenes/props/mira_back_weapon_socket.tscn"
const ActorAnimations = preload("res://scripts/ember_actor_animations.gd")
const MotionControls = preload("res://scripts/ember_mira_motion_controls.gd")
const StaffPoses = preload("res://scripts/ember_mira_staff_poses.gd")
const AnimationAction = preload("res://scripts/ember_animation_action.gd")
const ActionModifier = preload("res://scripts/ember_animation_action_modifier.gd")
const StaffProfile = preload("res://scripts/ember_staff_profile.gd")
const StairFlight = preload("res://scripts/ember_stair_flight.gd")
const MiraSlots = preload("res://scripts/ember_mira_locomotion_slots.gd")
const StockLocomotion = preload("res://addons/animation_workshop/stock_locomotion.gd")
const ActorFacing = preload("res://scripts/ember_actor_facing.gd")
var _grounded_stock := {}
const Clavicles = preload("res://addons/animation_workshop/humanoid_clavicles.gd")
const WristVolume = preload("res://scripts/ember_mira_wrist_volume.gd")
const MixamoStopPose := preload("res://scripts/ember_mira_stop_pose.gd")
const MIXAMO_START := "mixamo_first_step_stowed"
const MIXAMO_EXIT_BLEND := 0.22
const MIXAMO_REVIEW := "res://assets/local_characters/hoshi/mira_mixamo_first_step_review.tres"
const AnimationProfile = preload("res://scripts/ember_animation_profile.gd")
const AnimationRuntime = preload("res://scripts/ember_animation_runtime.gd")
# ResourceLoader's cache does not keep an otherwise unreferenced PackedScene
# alive. Instances retain its meshes, not the scene used to construct them.
static var _avatar_scene:PackedScene
static var _kai_avatar_scene: PackedScene
static var _motion_library:AnimationLibrary
static var _prewarm_material:ShaderMaterial
static var _crowd_shadow_mesh: ArrayMesh
static var _resource_requests:Dictionary={}
## Hub/story heroes keep full animation and authored hair motion outside the party.
## Set on each visual; there is no roster size or active-party limit here.
@export var important_character:=false:
	set(value):
		important_character=value
		if loaded:_update_animation_importance()
var _outline_passes: Dictionary[ShaderMaterial, ShaderMaterial] = {}
var _outline_model_path := ""
var _outline_settings: Dictionary = {}
var _hair_controller: ActHair
var _act_path := ""
var _act_parts: Array = []
var _act_revision := ""
var _act_poll_left := 0.0
var _act_base_meshes: Array = []
var _act_base_style := {}
var _shadow_meshes: Array[MeshInstance3D] = []
var _render_tier := 0
var _crowd_shadow: MeshInstance3D
var _crowd_shadow_enabled := false
var crowd_pose_lod := false
var crowd_draw_distance := 0.0
var _crowd_pose_suspended := false
var _crowd_hair_was_processing := false
var avatar:Node3D
var motion:AnimationPlayer
var skeleton:Skeleton3D
var actor: Node3D
var follower_velocity := Vector3.ZERO
var height_m:=1.48
var unit:=16.0
var speed_mps:=0.0
var _walk_clip_speed := 1.2
var _jog_clip_speed := 3.0
var _run_clip_speed := 3.0
var _use_alt_idle := false
var _use_original_walk := false
var _staff_ready := false
var _weapon_animation_item_id := ""
var _staff_hand_bone := -1
var _staff_palm_weight := 0.0
var _staff_native_release_time := -1.0
var _battle_staff := false
var _battle_previous_process_mode := Node.PROCESS_MODE_INHERIT
var _combat_pose_active := false
var _exploration_visual_yaw := 0.0
var _exploration_step_debug := false
var _combat_pose_mode := Node.PROCESS_MODE_INHERIT
var _combat_idle: Animation
var _ground_sole_rig: Skeleton3D
var _ground_soles: Array[Dictionary] = []
var _combat_attack := &""
var _combat_rate := 1.0
var _back_weapon_socket: Marker3D
var _back_weapon_bone := -1
var _back_weapon: Node3D
var _staff_poses: StaffPoses
class WallHand:
	var wrist: Marker3D
	var elbow: Marker3D
	var ik: TwoBoneIK3D
	var rotation: CopyTransformModifier3D
	var shoulder: int
	var upper_arm_length: float
	var arm_length: float
	var side: float
	var contact_id := 0
	var contact_point := Vector3.ZERO
	var pose := Transform3D.IDENTITY
	var clavicle: int
	var clavicle_raise := 0.0
	var clavicle_base := Quaternion.IDENTITY
	var clavicle_overlaid := false
	var support_fingers: PackedInt32Array
	var grip_rotations: Array[Quaternion]
	var finger_base: Dictionary[int, Quaternion]

var _wall_hands: Array[WallHand] = []
var _cable_weight := 0.0
var _cable_phase := 0.0
var _pushed_crate: WeakRef
var _crate_push_normal := Vector3.ZERO
var _crate_push_left := 0.0
var _crate_push_contacts: Dictionary[float, Vector3] = {}
var _crate_magic_weight := 0.0
var _crate_aim_at := Vector3.INF
var _crate_magic_points: Array[MeshInstance3D] = []
var _crate_crouch := 0.0
var _crate_lean := 0.0
var _crate_look := 0.0
var _crate_body_clearance := Vector3.ZERO
var _contact_trace_kind := ""
var _contact_trace_frames: Array[Dictionary] = []
var _contact_trace_started := 0
var _fall_time := 0.0
var _falling := false
var _landing_requested := false
var _roll_requested := false
var _fall_peak_y := -INF
var _moving_land_left := 0.0
var _swimming_pose := false
var _swim_depth := 0.0
var _low_step_offset := 0.0
var _swim_visual_offset := 0.0
var _swim_entry_time := 0.0
var _terrain_step_has_support := Vector2.ZERO
var _terrain_step_weight := Vector2.ZERO
var _staff_idle_left := 0.0
var _staff_overlay_time := -1.0
var _workshop_ready_wrist: Marker3D
var _staff_drawing := false
var _strike_after_staff_draw := false
var _gait_braking := false
var _gait_stop_elapsed := -1.0
var _gait_stop_duration := 0.30
var _gait_support := 0
var _gait_ankles: Array[Marker3D] = []
var _gait_leg_ik: Array[TwoBoneIK3D] = []
var _gait_foot_bones: Array[int] = []
var _readback_foot_bones: Array[int] = []
var _gait_rendered_feet: Array[Transform3D] = []
var _gait_rendered_frame := -1
var _gait_rendered_origin := Vector3.ZERO
var _mixamo_start_enabled := false
var _mira_slots: AnimationLibrary
var _custom_start := false
var _start_remaining := 0.0
var _stop_blend := -1.0
var _mixamo_stop: MixamoStopPose
var _mixamo_stop_enabled := true
var _mixamo_stop_gait := "walk"
var _mixamo_next_stop_gait := "walk"
var _mixamo_stop_flat := false
var _mixamo_stop_phase := 0.0
var _mixamo_stop_weight := 0.0
var _mixamo_stop_support := 0
var _mixamo_wish := Vector3.ZERO
var _mixamo_direction := Vector3.ZERO
var _mixamo_toes: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _mixamo_rendered_toes: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _mixamo_landing := Vector3.ZERO
var _mixamo_exit_feet: Array[Transform3D] = []
var _mixamo_exit_time := 0.0
var _mixamo_exit_velocity: Array[Vector3] = []
var _gait_stop_stance: Array[Transform3D] = []
var _gait_swing_stop_speed := 0.0
var _gait_rendered_velocity := [Vector3.ZERO, Vector3.ZERO]
var _gait_pose_frame := -1
var _idle_stop_poses: Dictionary[String, Array] = {}
var _gait_stop_bases: Array[Basis] = []
var _gait_stop_support_height := 0.0
var _jog_turn_side := -1
var _jog_turn_foot := Transform3D.IDENTITY
var _jog_turn_lean := 0.0
var _jog_turn_chest := -1
var _jog_turn_chest_base := Quaternion.IDENTITY
var _jog_last_origin := Vector3.ZERO
var _jog_has_last_origin := false
var _mantle_palms: Array[Vector3] = []
var _mantle_facing := Vector3.ZERO
var _mantle_foot_start := Vector3.ZERO
var _mantle_back_ankle := Transform3D.IDENTITY
var _mantle_ankle_target := Vector3.ZERO
var _mantle_knee_target := Vector3.ZERO
var _mantle_left_knee_target := Vector3.ZERO
var _mantle_knee_weight := 0.0
var _mantle_active := false
var _mantle_step_upper_pose: Dictionary[int, Quaternion] = {}
var _right_gait_knee: Marker3D
var _mantle_knee_home := Vector3.ZERO
var _mantle_hands_first := false
var _mantle_jumps := false
var _ledge_jump_phase := 0.0
var _ledge_jump_start: Array[Vector3] = []
var _ledge_jump_landing: Array[Vector3] = []
var _jog_turn_input := Vector3.ZERO
var _responsive_jog_turn := false
var _jog_reverse_direction := 0.0
var _jog_reverse_rate := 0.0
var _stance_support: Array[Vector3] = []
var _stance_foot_basis: Array[Basis] = []
var _stance_toe_basis: Array[Basis] = []
var _stance_toes: Array[Marker3D] = []
var _stance_toe_bones: Array[int] = []
var _stance_rotations: Array[CopyTransformModifier3D] = []
var _stance_toe_only: Array[bool] = []
var _stance_surface_weight := 0.0
var _terrain_step_goal := Vector2.ZERO
var _terrain_step_offset := Vector2.ZERO
var _terrain_step_normals := [Vector3.UP, Vector3.UP]
var _terrain_step_contact := Vector2.ZERO
var _terrain_plant := [Vector3.INF, Vector3.INF]
var _terrain_plant_normal := [Vector3.UP, Vector3.UP]
var _terrain_plant_weight := Vector2.ZERO
var _terrain_plant_shift: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var foot_landing: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _touchdown_poses: Dictionary[String, Array] = {}
var _terrain_pelvis_offset := 0.0
var _terrain_exit_time := 0.0
var _terrain_stride := 1.0
var _terrain_travel := Vector3.FORWARD
var _terrain_travel_speed := 0.0
var _terrain_head_pitch := 0.0
var _terrain_head_goal := 0.0
var _terrain_head := -1
var _terrain_shift_goal: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _terrain_shift: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _step_debug_mesh: ImmediateMesh
var _step_debug_view: MeshInstance3D
var _step_debug_label: Label
var _step_debug_samples: Array[Dictionary] = []
var _stance_weight := 0.0
var _stance_pelvis_offset := 0.0
var _avatar_base_y := 0.0
var _gait_foot_start: Array[Vector3] = []
var _gait_landing := Vector3.ZERO
var _gait_stop_committed := false
var _gait_stop_follow_through := false
var _gait_waiting_contact := false
var _tempo_wait := 0.0
var _tempo_pending := ""
var _tempo_override := ""
var _tempo_contact := -1.0
var _tempo_plant_left := 0.0
var _tempo_plant_side := 0
var _tempo_plant_position := Vector3.ZERO
const STAFF_READY_SECONDS := 3.0
var current_motion:=""
var toon:Array[ShaderMaterial]=[]
var blink_targets:Array=[]
var _idle_gaze: MiraEyeGaze
var age:=0.0
var loaded:=false
var _action_layer: ActionModifier
var animation_runtime: AnimationRuntime
var animation_profile: Dictionary = {}
signal animation_marker(marker:StringName,clip:StringName)
var _staff_profile: Dictionary = {}
var _profile_attached := false
var _profile_action: Animation
var _profile_slot: StringName
var _profile_action_time := 0.0
var _profile_action_emitted := false
var _profile_cancel := -1.0
var _profile_cancel_weight := 0.0
signal staff_profile_event(event: StringName, slot: StringName, seconds: float)
var _animation_lod=AnimationDistanceLod.new(get_instance_id())

func presentation_diagnostic_state()->Dictionary:
	return {"pose_evaluations":_animation_lod.diagnostic_evaluations,"pose_interval_seconds":_animation_lod._interval,"bone_count":(skeleton.get_bone_count() as Variant) if is_instance_valid(skeleton) else null,"physics_callback_enabled":((actor.is_physics_processing() and actor.can_process()) as Variant) if is_instance_valid(actor) else null,"actual_physics_calls":null,"important":important_character}
var _animation_full_rate:=false

## Call ahead of a population reveal. Only completed background loads are read;
## scene instantiation and attachment still belong to the main thread.
static func prepare_resources(host:Node)->bool:
	if not is_instance_valid(host) or not host.is_inside_tree():return false
	if not ResourceLoader.exists(AVATAR_PATH) or not ResourceLoader.exists(MOTION_PATH):return false
	for path:String in [AVATAR_PATH,MOTION_PATH,PREWARM_PATH]:
		var completed_job:bool=_avatar_scene!=null if path==AVATAR_PATH else _motion_library!=null if path==MOTION_PATH else _prewarm_material!=null
		if completed_job or _resource_requests.has(path):continue
		var error:=ResourceLoader.load_threaded_request(path,"PackedScene" if path==AVATAR_PATH else "AnimationLibrary" if path==MOTION_PATH else "ShaderMaterial")
		if error!=OK:return false
		_resource_requests[path]=true
	while is_instance_valid(host) and host.is_inside_tree():
		for path:String in _resource_requests.keys():
			var status:=ResourceLoader.load_threaded_get_status(path)
			if status==ResourceLoader.THREAD_LOAD_FAILED or status==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				_resource_requests.erase(path);return false
			if status!=ResourceLoader.THREAD_LOAD_LOADED:continue
			var resource:=ResourceLoader.load_threaded_get(path)
			if path==AVATAR_PATH:_avatar_scene=resource as PackedScene
			elif path==MOTION_PATH:_motion_library=resource as AnimationLibrary
			else:_prewarm_material=resource as ShaderMaterial
			_resource_requests.erase(path)
		if _avatar_scene!=null and _motion_library!=null and _prewarm_material!=null:return true
		await host.get_tree().process_frame
	return false

func waterline_rig_segments() -> Array[Vector4]:
	var segments: Array[Vector4] = []
	if not is_instance_valid(skeleton) or not is_instance_valid(avatar):
		return segments
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	# Radii in metres. Both legs and arms keep independent sections as the pose changes.
	var links := [
		["hips", "chest", 0.115], ["chest", "neck", 0.085], ["neck", "head", 0.065],
		["head", "head", 0.092],
	]
	for side in ["left", "right"]:
		for link in [
			["UpperLeg", "LowerLeg", 0.065], ["LowerLeg", "Foot", 0.047], ["Foot", "Toes", 0.042],
			["UpperArm", "LowerArm", 0.048], ["LowerArm", "Hand", 0.036],
		]:
			links.append([side + link[0], side + link[1], link[2]])
	for link in links:
		if not bones.has(link[0]) or not bones.has(link[1]):
			continue
		for key in [link[0], link[1]]:
			var point := skeleton.to_global(skeleton.get_bone_global_pose(int(bones[key])).origin)
			segments.append(Vector4(point.x, point.y, point.z, float(link[2]) * unit))
	return segments


static func _act_surface_role(name: String) -> int:
	if "_face_00_skin" in name: return 2
	if "_skin" in name: return 1
	if "_eye" in name or "faceeye" in name or "facebrow" in name or "facemouth" in name: return 3
	if "_hair" in name: return 4
	return 0


static func party_avatar(hero_id: String) -> PackedScene:
	if hero_id == EmberPartyState.LEADER_ID: return kai_avatar()
	var record := CharacterLibrary.read(hero_id)
	if record.get("kind") != "hero" or record.get("rig") != "vroid": return null
	var path: String = record.get("model", "")
	return load(path) as PackedScene if not path.is_empty() and ResourceLoader.exists(path) else null


static func kai_avatar() -> PackedScene:
	if _kai_avatar_scene == null and ResourceLoader.exists(KAI_AVATAR_PATH):
		_kai_avatar_scene = load(KAI_AVATAR_PATH) as PackedScene
	return _kai_avatar_scene


func setup(owner_actor: Node3D, units_per_metre: float, trial_clips: AnimationLibrary = null, use_mira_outfit: bool = false, review_model: PackedScene = null, animation_actor := "", appearance := "") -> bool:
	if not ResourceLoader.exists(AVATAR_PATH) or not ResourceLoader.exists(MOTION_PATH):return false
	actor=owner_actor;unit=units_per_metre
	_animation_full_rate=important_character or AnimationDistanceLod.is_party_visual(actor)
	# Synchronous compatibility for the existing one-player setup; streaming
	# callers prepare ahead, and all subsequent actors reuse the same resources.
	if _avatar_scene==null:_avatar_scene=load(AVATAR_PATH)
	if _motion_library==null:_motion_library=load(MOTION_PATH)
	var avatar_scene := _avatar_scene
	animation_profile=AnimationProfile.read(trial_clips)
	if not animation_profile.is_empty():
		avatar_scene=load(animation_profile.scene) as PackedScene
		if avatar_scene==null:return false
	elif review_model != null:
		avatar_scene = review_model
	elif use_mira_outfit and ResourceLoader.exists(MIRA_AVATAR_PATH):
		var mira_avatar := load(MIRA_AVATAR_PATH) as PackedScene
		if mira_avatar != null:
			avatar_scene = mira_avatar
	avatar = avatar_scene.instantiate()
	skeleton = avatar.find_children("*", "Skeleton3D", true, false)[0]
	Clavicles.install(skeleton)
	WristVolume.use_on(skeleton)
	add_child(avatar)
	_act_path = appearance
	if _act_path.is_empty():
		var published := CharacterLibrary.publication(animation_actor, avatar_scene.resource_path)
		_act_path = published.get("path", "")
		_act_parts = published.get("parts", [])
	if not _act_path.is_empty():
		_act_base_meshes = avatar.find_children("*", "MeshInstance3D", true, false)
	# Ember adapts the portable rig metadata to its existing visual/IK owner.
	if not animation_profile.is_empty():
		for pair in [["hoshi_bones","rig_roles"],["hoshi_height","character_height"],["hoshi_floor","character_floor"],["hoshi_center","character_center"]]:
			if avatar.has_meta(pair[1]):avatar.set_meta(pair[0],avatar.get_meta(pair[1]))
	height_m=avatar.get_meta("hoshi_height",1.48)
	avatar.position=-avatar.get_meta("hoshi_center",Vector3.ZERO)-Vector3.UP*float(avatar.get_meta("hoshi_floor",0.0))
	_avatar_base_y = avatar.position.y
	scale=Vector3.ONE*unit
	motion = avatar.get_node("Motion")
	motion.remove_animation_library("")
	var rig_path := motion.get_node(motion.root_node).get_path_to(skeleton)
	var stock := _motion_library
	if animation_profile.is_empty() or CharacterLibrary.by_model(avatar_scene.resource_path).get("rig","") == "vroid":
		stock = StockLocomotion.adapt(_motion_library, _avatar_scene, avatar_scene, skeleton, rig_path)
	var gameplay_staff := animation_actor == "mira" and animation_profile.is_empty()
	var selected_library := stock
	if not animation_profile.is_empty():
		selected_library=ActorAnimations.with_running_context(trial_clips,avatar_scene,skeleton,rig_path).duplicate() as AnimationLibrary
		animation_profile=AnimationProfile.read(selected_library)
		for context in animation_profile.contexts:
			var alias:String={"stand":"idle","walk":"walk","swim":"swim","fall":"fall"}.get(context,"")
			var source:String=animation_profile.contexts[context]
			if not alias.is_empty() and selected_library.has_animation(source):selected_library.add_animation(alias,selected_library.get_animation(source))
		_walk_clip_speed=float(animation_profile.get("walk_speed_mps",1.2))
	elif trial_clips != null:
		selected_library = AnimationLibrary.new()
		for local_name in stock.get_animation_list():
			var clip := stock.get_animation(local_name)
			if trial_clips.has_animation(local_name):
				var candidate := trial_clips.get_animation(local_name)
				if candidate.loop_mode == Animation.LOOP_LINEAR:
					clip = candidate
					if local_name == &"walk":
						_walk_clip_speed = maxf(0.1, float(trial_clips.get_meta("walk_speed_mps", 1.2)))
					elif local_name == &"run":
						_run_clip_speed = maxf(0.1, float(trial_clips.get_meta("run_speed_mps", 3.0)))
			selected_library.add_animation(local_name, clip)
		for local_name in [&"idle_alt", &"walk_adventure", &"jog"]:
			if trial_clips.has_animation(local_name):
				var candidate := trial_clips.get_animation(local_name)
				if candidate.loop_mode == Animation.LOOP_LINEAR:
					selected_library.add_animation(local_name, candidate)
		_jog_clip_speed = maxf(0.1, float(trial_clips.get_meta("jog_speed_mps", 3.0)))
		if not gameplay_staff and trial_clips.has_animation(&"staff_strike") and ResourceLoader.exists(MIRA_STAFF_PATH):
			var strike := trial_clips.get_animation(&"staff_strike")
			if strike.loop_mode == Animation.LOOP_NONE:
				var staff_scene := load(MIRA_STAFF_PATH) as PackedScene
				selected_library.add_animation(&"staff_strike", strike)
				var staff := staff_scene.instantiate() as Node3D
				if strike.find_track(^"MiraStaff", Animation.TYPE_POSITION_3D) >= 0:
					avatar.add_child(staff)
					if ResourceLoader.exists(MIRA_BACK_WEAPON_SOCKET_PATH) or trial_clips.has_meta("back_weapon_socket"):
						_back_weapon = staff
						var bones: Dictionary = avatar.get_meta("hoshi_bones")
						_back_weapon_bone = int(bones.chest)
						var attachment := BoneAttachment3D.new()
						attachment.bone_idx = _back_weapon_bone
						skeleton.add_child(attachment)
						var socket_scene := load(MIRA_BACK_WEAPON_SOCKET_PATH) as PackedScene if ResourceLoader.exists(MIRA_BACK_WEAPON_SOCKET_PATH) else null
						_back_weapon_socket = socket_scene.instantiate() as Marker3D if socket_scene != null else null
						if _back_weapon_socket == null:
							_back_weapon_socket = Marker3D.new()
							_back_weapon_socket.name = "BackWeaponSocket"
							_back_weapon_socket.transform = trial_clips.get_meta("back_weapon_socket", Transform3D.IDENTITY)
						attachment.add_child(_back_weapon_socket)
					MotionControls.install_grip_rig(avatar, skeleton, staff)
				else:
					var hand := BoneAttachment3D.new()
					var bones: Dictionary = avatar.get_meta("hoshi_bones")
					hand.bone_idx = int(bones.rightHand)
					skeleton.add_child(hand)
					hand.add_child(staff)
				for local_name in [&"staff_draw", &"idle_stowed", &"idle_alt_stowed", &"walk_stowed", &"walk_adventure_stowed", &"jog_stowed", &"run_stowed",
						&"fall_stowed", &"land_stowed", &"roll_stowed", &"swim_stowed", &"swim_idle_stowed"]:
					if trial_clips.has_animation(local_name):
						selected_library.add_animation(local_name, trial_clips.get_animation(local_name))
	if gameplay_staff and trial_clips != null:
		for id in trial_clips.get_animation_list():
			if String(id).ends_with("_stowed"): selected_library.add_animation(id,trial_clips.get_animation(id))
	if is_instance_valid(_back_weapon) or (gameplay_staff and trial_clips != null):
		_staff_poses = load(StaffPoses.PATH) as StaffPoses if ResourceLoader.exists(StaffPoses.PATH) else StaffPoses.new()
		var controls := MotionControls.new()
		controls.name = String(MotionControls.CHANNELS)
		motion.get_node(motion.root_node).add_child(controls)
		for clip_name: StringName in [MotionControls.DRAW, MotionControls.DOOR, MotionControls.CABLE, MotionControls.MANTLE, &"crate_lift", &"crate_place", &"crate_throw", &"crate_push"]:
			if trial_clips.has_animation(clip_name):
				selected_library.add_animation(clip_name, trial_clips.get_animation(clip_name))
		MotionControls.add_missing(selected_library)
	if trial_clips != null:
		for local_name in trial_clips.get_animation_list():
			var action_clip := trial_clips.get_animation(local_name)
			if not AnimationAction.settings(action_clip).is_empty() and AnimationAction.validate(action_clip, skeleton).is_empty() and not selected_library.has_animation(local_name):
				selected_library.add_animation(local_name, action_clip)
	if use_mira_outfit and avatar_scene.resource_path == MIRA_AVATAR_PATH and animation_profile.is_empty() and actor.has_method("install_mira_review_model"):
		_mira_slots = MiraSlots.read()
		if selected_library == stock:
			selected_library = stock.duplicate() as AnimationLibrary
		MiraSlots.apply_loops(_mira_slots, selected_library)
		var start := MiraSlots.clip(_mira_slots, "start")
		if start != null:
			selected_library.add_animation(MIXAMO_START, start)
			_custom_start = true
			_mixamo_start_enabled = true
	_combat_idle = stock.get_animation(&"idle") if stock.has_animation(&"idle") else null
	var assigned_clips := ActorAnimations.read() if not animation_actor.is_empty() else null
	selected_library = ActorAnimations.apply_human(selected_library, motion, skeleton, animation_actor, assigned_clips)
	if assigned_clips != null:
		preload("res://scripts/ember_actor_arm_spacing.gd").configure(skeleton, motion, assigned_clips.arm_spacing_for(animation_actor))
	if gameplay_staff:
		selected_library = selected_library.duplicate() as AnimationLibrary
		for id in selected_library.get_animation_list():
			var clip := selected_library.get_animation(id)
			var filtered := clip
			for track in range(clip.get_track_count()-1,-1,-1):
				var path := String(clip.track_get_path(track).get_concatenated_names())
				if path.get_slice("/",0) in ["MiraStaff","RightElbowHint","LeftElbowHint"] or path in [
						"Skeleton3D/RightGripIK","Skeleton3D/RightGripRotation","Skeleton3D/LeftGripIK","Skeleton3D/LeftGripRotation"]:
					if filtered == clip: filtered = clip.duplicate()
					filtered.remove_track(track)
			if filtered != clip: selected_library.add_animation(id,filtered)
	_grounded_stock.clear()
	if _combat_idle != null:
		_grounded_stock[&"battle/idle"] = _combat_idle
	for id in StockLocomotion.GROUNDED:
		if selected_library.has_animation(id) and stock.has_animation(id) and selected_library.get_animation(id) == stock.get_animation(id):
			_grounded_stock[id] = stock.get_animation(id)
	if not _grounded_stock.is_empty(): selected_library = selected_library.duplicate() as AnimationLibrary
	motion.add_animation_library("",selected_library)
	if motion.has_animation(&"idle_stowed") or actor.has_method("carried_crate"):
		_install_stop_ik()
	_install_rendered_foot_readback()
	if is_instance_valid(_back_weapon) or actor.has_method("cable_hand_targets"):
		_install_wall_hand()
	set_process_unhandled_key_input(trial_clips != null)
	_outline_model_path = avatar_scene.resource_path
	if _outline_model_path == MIRA_AVATAR_PATH:
		_idle_gaze = MiraEyeGaze.new()
		_idle_gaze.name = &"IdleEyeGaze"
		skeleton.add_child(_idle_gaze)
	var act_faces := _register_render_meshes(avatar.find_children("*","MeshInstance3D",true,false), skeleton)
	_hair_controller = ActHair.attach(avatar, skeleton, avatar_scene.resource_path, _outline_passes, toon, act_faces) as ActHair
	if not _act_path.is_empty():
		_act_base_style = {"toon":toon.duplicate(), "outlines":_outline_passes.duplicate(),
			"shadows":_shadow_meshes.duplicate(), "blink":blink_targets.duplicate(), "hair":_hair_controller}
		_refresh_act_appearance()
	_fit_grounded_stock()
	preview_character_outline(CharacterOutline.read(_outline_model_path))
	if is_instance_valid(_back_weapon):
		_install_legacy_staff_contact()
	var item_library := selected_library
	var use_shared_items: bool = animation_profile.is_empty() and assigned_clips != null and (
		CharacterLibrary.read(animation_actor).get("kind") == "hero" or assigned_clips.has_equipment_choices(animation_actor))
	if use_shared_items:
		var source := load(ActorAnimations.EQUIPMENT_LIBRARY) as AnimationLibrary
		var review := preload("res://addons/animation_workshop/review_set.gd")
		var base := (load(AnimationProfile.read(source).scene) as PackedScene).instantiate()
		var source_rig := review.skeleton_in(base)
		var player := base.get_node("Motion") as AnimationPlayer
		item_library = review.profile_for(source,source_rig,player.get_node(player.root_node).get_path_to(source_rig),avatar_scene.resource_path,avatar,skeleton)
		base.free()
		if item_library == null: return false
	if use_shared_items or not animation_profile.is_empty():
		if assigned_clips != null:
			item_library = ActorAnimations.apply_equipment(item_library, motion, skeleton, animation_actor, assigned_clips)
		animation_runtime=AnimationRuntime.new();animation_runtime.name="AnimationAssignments";skeleton.add_child(animation_runtime)
		animation_runtime.base_stance_source = _item_base_stance
		if assigned_clips != null:
			animation_runtime.held_motion_fits = assigned_clips.held_fits_for(animation_actor)
			animation_runtime.primary_slots = assigned_clips.primary_slots_for(animation_actor)
			animation_runtime.primary_windows = assigned_clips.primary_windows_for(animation_actor)
			animation_runtime.primary_transitions = assigned_clips.primary_transitions_for(animation_actor)
		var starting_action: StringName = assigned_clips.starting_action_for(animation_actor) if use_shared_items and assigned_clips != null else &""
		var error:=animation_runtime.configure(item_library,avatar,starting_action)
		if not error.is_empty():push_error(error);return false
		animation_runtime.marker_reached.connect(_animation_marker_reached)
	if _mira_slots != null:
		var settings := MiraSlots.settings(_mira_slots, "stop")
		if settings.get("mode") != "off":
			var stop := MixamoStopPose.new()
			var assigned := MiraSlots.clip(_mira_slots, "stop")
			if stop.prepare(skeleton, motion.get_node(motion.root_node), assigned, settings.get("phase", 0.0)):
				_mixamo_stop = stop
				if assigned != null:
					_stop_blend = settings.get("blend", 0.10)
	if not Engine.is_editor_hint():
		motion.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_animation_lod.bind_skeleton(skeleton,_animation_full_rate)
	loaded = true
	if OS.has_feature("editor") and not Engine.is_editor_hint() and actor.has_method("door_is_swinging"):
		skeleton.skeleton_updated.connect(_record_contact_frame)
	current_motion = _select_motion()
	motion.play(current_motion)
	return true


func _register_render_meshes(meshes: Array, rig: Skeleton3D, imported := false) -> Array[MeshInstance3D]:
	for mesh: MeshInstance3D in meshes:
		# Serialized '..' is the companion project's legacy default and may be
		# omitted from the packed file. Resolve explicitly in the target engine.
		if mesh.skin!=null:mesh.skeleton=mesh.get_path_to(rig)
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_shadow_meshes.append(mesh)
		var both:=mesh.find_blend_shape_by_name("Fcl_EYE_Close")
		for local_name in (["Fcl_EYE_Close"] if both>=0 else ["Fcl_EYE_Close_L","Fcl_EYE_Close_R"]):
			var index:=mesh.find_blend_shape_by_name(local_name)
			if index>=0:blink_targets.append([mesh,index])
	return shade_surfaces(meshes,avatar.get_meta("hoshi_styling",{}),avatar.global_basis.y.length(),
		_outline_model_path == MIRA_AVATAR_PATH,imported,_outline_passes,toon)


# Use the glTF material factors even on native avatars with a toon override.
static func _bind_clothing_finish(mat: ShaderMaterial, source: BaseMaterial3D) -> void:
	mat.set_shader_parameter("clothing_finish",true)
	mat.set_shader_parameter("opaque_base", source.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
	mat.set_shader_parameter("cloth_uv",Vector4(source.uv1_scale.x,source.uv1_scale.y,source.uv1_offset.x,source.uv1_offset.y))
	if source is StandardMaterial3D:
		mat.set_shader_parameter("finish_roughness",source.roughness)
		mat.set_shader_parameter("finish_metallic",source.metallic)
		var packed := source.roughness_texture != null and source.roughness_texture == source.metallic_texture and source.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_GREEN and source.metallic_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		if packed:
			mat.set_shader_parameter("orm_map",source.roughness_texture)
			mat.set_shader_parameter("use_orm",true)
		for entry in [["rough",source.roughness_texture,source.roughness_texture_channel],
				["metal",source.metallic_texture,source.metallic_texture_channel],
				["occlusion",source.ao_texture if source.ao_enabled else null,source.ao_texture_channel]]:
			if entry[1] == null or (packed and entry[0] != "occlusion"): continue
			if packed and entry[1] == source.roughness_texture and entry[2] == BaseMaterial3D.TEXTURE_CHANNEL_RED and not source.ao_on_uv2:
				mat.set_shader_parameter("packed_occlusion",true)
			else:
				mat.set_shader_parameter(entry[0]+"_map",entry[1])
				mat.set_shader_parameter(entry[0]+"_channel",entry[2])
	elif source is ORMMaterial3D and source.orm_texture != null:
		mat.set_shader_parameter("orm_map",source.orm_texture)
		mat.set_shader_parameter("finish_metallic",1.0)
		mat.set_shader_parameter("use_orm",true)
		mat.set_shader_parameter("packed_occlusion",true)
	var extras: Dictionary = source.get_meta("extras",{})
	if extras.get("ember_fabric_sheen") is float or extras.get("ember_fabric_sheen") is int:
		mat.set_shader_parameter("fabric_sheen",clampf(float(extras.ember_fabric_sheen),0.0,1.0))
	mat.set_shader_parameter("occlusion_uv2",source.ao_on_uv2)
	mat.set_shader_parameter("cloth_uv2",Vector4(source.uv2_scale.x,source.uv2_scale.y,source.uv2_offset.x,source.uv2_offset.y))
	if source.normal_enabled and source.normal_texture != null:
		mat.set_shader_parameter("detail_normal",source.normal_texture)
		mat.set_shader_parameter("normal_depth",source.normal_scale)

static func shade_surfaces(meshes: Array, styling: Dictionary, outline_unit: float, mira_eyes: bool,
		imported: bool, outlines: Dictionary, materials: Array[ShaderMaterial]) -> Array[MeshInstance3D]:
	var act_faces: Array[MeshInstance3D] = []
	var iris_material: ShaderMaterial
	var eye_highlights: ShaderMaterial
	for mesh: MeshInstance3D in meshes:
		for surface in mesh.mesh.get_surface_count():
			var original=mesh.get_active_material(surface)
			var source_toon:bool=original is ShaderMaterial and original.get_meta("hoshi_toon",false)
			var facial:bool=original is BaseMaterial3D and (imported or original.shading_mode==BaseMaterial3D.SHADING_MODE_UNSHADED)
			if not source_toon and not facial:continue
			var mat:=ShaderMaterial.new()
			mat.shader=WorldToon
			var source_material: Material = mesh.mesh.surface_get_material(surface)
			var name := source_material.resource_name.to_lower() if source_material != null else ""
			var role := _act_surface_role(name)
			# Older native avatars can carry an unnamed sole skin surface on Body.
			if name.is_empty() and mesh.name == &"Body" and mesh.mesh.get_surface_count() == 1:
				role = 1
			var tex: Texture2D = original.get_shader_parameter("base_texture") if source_toon else original.albedo_texture
			var factor: Variant = original.get_shader_parameter("base_factor") if source_toon else original.albedo_color
			var cutoff: Variant = original.get_shader_parameter("alpha_cutoff") if source_toon else original.alpha_scissor_threshold
			mat.set_shader_parameter("base_texture",tex)
			mat.set_shader_parameter("base_factor",factor if factor != null else Vector4.ONE)
			mat.set_shader_parameter("alpha_cutoff",cutoff if cutoff != null else .5)
			mat.set_shader_parameter("surface_role",role)
			mat.set_shader_parameter("shade_width",[.46,.40,.17,.38,.28][role])
			mat.set_shader_parameter("shade_center",.45 if role == 2 else .43)
			if role == 0:
				var finish := original as BaseMaterial3D
				if finish == null: finish = source_material as BaseMaterial3D
				if finish != null:
					_bind_clothing_finish(mat,finish)
				else:
					mat.set_shader_parameter("clothing_finish",true)
				var id := source_material.resource_name if source_material != null else ""
				if id.is_empty(): id = "%s · %d" % [mesh.name,surface+1]
				mat.set_meta("clothing_slot",id)
				var defaults := {"finish_roughness":1.0,"finish_metallic":0.0,"fabric_sheen":-1.0}
				for key in CharacterOutline.FINISH_KEYS:
					var value: Variant = mat.get_shader_parameter(key)
					if value != null: defaults[key] = value
				mat.set_meta("clothing_source",defaults)
			if mira_eyes and "_eyeiris" in name:
				iris_material = mat
			if mira_eyes and "_eyehighlight" in name:
				eye_highlights = mat
			if role in [2, 3] and not act_faces.has(mesh):
				act_faces.append(mesh)
			var outline:=ShaderMaterial.new();outline.shader=Outline
			outline.set_shader_parameter("base_texture",mat.get_shader_parameter("base_texture"))
			var cloth_transform: Variant = mat.get_shader_parameter("cloth_uv")
			if role == 0 and cloth_transform is Vector4:
				outline.set_shader_parameter("base_uv_scale",Vector2(cloth_transform.x,cloth_transform.y))
				outline.set_shader_parameter("base_uv_offset",Vector2(cloth_transform.z,cloth_transform.w))
			outline.set_shader_parameter("alpha_cutoff",mat.get_shader_parameter("alpha_cutoff"))
			outline.set_shader_parameter("opaque_base",mat.get_shader_parameter("opaque_base"))
			var color:Color=styling.get("outline_color",Color(0.2,0.16,0.27));outline.set_shader_parameter("outline_color",Vector3(color.r,color.g,color.b))
			outline.set_shader_parameter("outline_strength",styling.get("outline_strength",0.45));outline.set_shader_parameter("outline_width",styling.get("outline_width",0.35))
			outline.set_shader_parameter("surface_role",role)
			outline.set_shader_parameter("base_factor",mat.get_shader_parameter("base_factor"))
			# Shell widths from the ACT Eevee scene, in metres.
			outline.set_shader_parameter("outline_world_width",CharacterOutline.WIDTHS[role]*outline_unit)
			if imported or (source_toon and original.get_meta("hoshi_toon_outline", true)):
				mat.next_pass=outline
				outlines[mat]=outline
			mesh.set_surface_override_material(surface,mat);materials.append(mat)
	if iris_material != null and eye_highlights != null:
		var highlights: Texture2D = eye_highlights.get_shader_parameter("base_texture")
		if highlights != null:
			iris_material.set_shader_parameter("iris_highlight_pattern", highlights)
			iris_material.set_shader_parameter("iris_catchlight", 0.96)
			eye_highlights.set_shader_parameter("iris_highlight_overlay", true)
	return act_faces


func _refresh_act_appearance() -> void:
	var revision := ActAppearance.revision(_act_path)
	if revision == _act_revision: return
	_act_revision = revision
	var published: Node3D
	if revision.is_empty():
		ActAppearance.detach(avatar)
	else:
		published = ActAppearance.load_visual(_act_path)
		if published == null: return
		if published.has_meta("ember_source_model") and published.get_meta("ember_source_model") != _outline_model_path:
			published.free()
			return
		var replacement: Array = published.get_meta("ember_replace_parts", _act_parts)
		if not ActAppearance.attach(avatar, published, skeleton, _act_base_meshes, replacement):
			published.free()
			return
	toon.assign(_act_base_style.toon)
	_outline_passes.assign(_act_base_style.outlines)
	_shadow_meshes.assign(_act_base_style.shadows)
	blink_targets.assign(_act_base_style.blink)
	_hair_controller = _act_base_style.hair
	if published != null:
		if is_instance_valid(_hair_controller):
			var replaced: Dictionary = avatar.get_meta(ActAppearance.BINDING).visibility
			_hair_controller.set_process(_act_base_meshes.any(func(mesh):return mesh.visible and not replaced.has(mesh)))
		_hair_controller = published.get_node_or_null("ActHairHighlights") as ActHair
		var originals: Dictionary = avatar.get_meta(ActAppearance.BINDING).visibility
		_shadow_meshes = _shadow_meshes.filter(func(mesh): return mesh not in originals)
		var published_rig: Skeleton3D = published.find_children("*", "Skeleton3D", true, false)[0]
		var faces := _register_render_meshes(published.find_children("*", "MeshInstance3D", true, false), published_rig, true)
		if not faces.is_empty():
			if _hair_controller == null:
				_hair_controller = ActHair.attach(published, published_rig, "", _outline_passes, toon, faces)
			else:
				_hair_controller.bind_faces(faces)
	elif is_instance_valid(_hair_controller):
		_hair_controller.set_process(true)
	if not _outline_settings.is_empty(): preview_character_outline(_outline_settings)
	_apply_shadow_tier(_render_tier, false)
	if loaded: _fit_grounded_stock()

func _fit_grounded_stock() -> void:
	if _grounded_stock.is_empty(): return
	var rig := skeleton
	var visual := avatar.get_meta("act_preview_visual", null) as Node3D if avatar.has_meta("act_preview_visual") else null
	if visual != null and visual.get_meta("ember_replace_parts", _act_parts).is_empty():
		var rigs := visual.find_children("*", "Skeleton3D", true, false)
		if rigs.size() == 1: rig = rigs[0]
	var rig_path := motion.get_node(motion.root_node).get_path_to(skeleton)
	var fit := StockLocomotion.fit(avatar, skeleton, rig, _grounded_stock, rig_path, -_avatar_base_y, _outline_model_path + "|" + _act_path, _act_revision)
	var fitted: Dictionary = fit.clips
	_bind_ground_soles(rig, fit.soles)
	var library := motion.get_animation_library("")
	var current := motion.assigned_animation
	var playing := motion.is_playing()
	var time := motion.current_animation_position if playing else 0.0
	for id in _grounded_stock:
		var clip: Animation = fitted.get(id, _grounded_stock[id])
		if id == &"battle/idle":
			_combat_idle = clip
			if motion.has_animation_library(&"battle"):
				motion.get_animation_library(&"battle").add_animation(&"idle", clip)
		else:
			library.add_animation(id, clip)
	if playing and motion.has_animation(current):
		motion.play(current)
		motion.seek(time, true)


func _bind_ground_soles(rig: Skeleton3D, points: Dictionary) -> void:
	_ground_sole_rig = rig
	_ground_soles = [{}, {}]
	for side in 2:
		var prefix := "J_Bip_L_" if side == 0 else "J_Bip_R_"
		for suffix in ["Foot", "ToeBase"]:
			var name := prefix + String(suffix)
			var bone := rig.find_bone(name)
			var driver_bone := skeleton.find_bone(name)
			if driver_bone >= 0 and points.has(bone):
				var extrema := PackedVector3Array()
				for sample: Array in points[bone].values():
					var point: Vector3 = sample[1]
					if not extrema.has(point):
						extrema.append(point)
				_ground_soles[side][driver_bone] = extrema

func can_edit_character_outline() -> bool:
	return not _outline_model_path.is_empty() and not _outline_passes.is_empty()


func can_edit_hair_lighting() -> bool:
	return is_instance_valid(_hair_controller) and _hair_controller.can_edit_game_lighting()


func clothing_slots() -> Dictionary:
	var slots := {}
	for node: MeshInstance3D in avatar.find_children("*","MeshInstance3D",true,false):
		if not node.is_visible_in_tree() or node.mesh == null: continue
		for i in node.mesh.get_surface_count():
			var material := node.get_active_material(i)
			if material != null and material.has_meta("clothing_slot"):
				slots[material.get_meta("clothing_slot")] = material.get_meta("clothing_source")
	return slots


static func apply_clothing_values(materials: Array[ShaderMaterial], finishes: Dictionary) -> void:
	for material in materials:
		if not material.has_meta("clothing_slot"): continue
		var authored: Dictionary = material.get_meta("clothing_source")
		var values: Dictionary = finishes.get(material.get_meta("clothing_slot"),{})
		for key in CharacterOutline.FINISH_KEYS:
			material.set_shader_parameter(key,values.get(key,authored[key]))


func character_outline_values() -> Dictionary:
	return _outline_settings.duplicate()


func preview_character_outline(values: Dictionary) -> void:
	_outline_settings = CharacterOutline.validated(values)
	apply_clothing_values(toon,_outline_settings.finishes)
	var light_color := CharacterOutline.linear_rgb(_outline_settings.light_color)
	for outline: ShaderMaterial in _outline_passes.values():
		var role := int(outline.get_shader_parameter("surface_role"))
		var material_key: StringName = CharacterOutline.MATERIAL_KEYS[role]
		outline.set_shader_parameter("outline_size_scale", _outline_settings.width)
		outline.set_shader_parameter("outline_tint", CharacterOutline.linear_rgb(_outline_settings[material_key]))
		outline.set_shader_parameter("outline_light_tint", light_color)
		outline.set_shader_parameter("outline_light_response", _outline_settings.light_response)
	for material: ShaderMaterial in toon:
		if material.shader == WorldToon:
			material.set_shader_parameter("skin_cast_shadow_mix", _outline_settings.skin_cast_shadow_mix)
	if is_instance_valid(_hair_controller):
		_hair_controller.set_game_lighting(_outline_settings.strand_glint_strength, _outline_settings.local_band_strength)


func save_character_outline() -> Error:
	return CharacterOutline.save(_outline_model_path, _outline_settings)


static func crowd_shadow_source(meshes: Array) -> Dictionary:
	var source := {}
	for node: MeshInstance3D in meshes:
		var mesh := node.mesh as ArrayMesh
		if mesh == null:
			return {}
		var surfaces := []
		for i in mesh.get_surface_count():
			surfaces.append([mesh.surface_get_name(i), mesh.surface_get_array_len(i), mesh.surface_get_array_index_len(i)])
		source[String(node.name)] = [node.transform, mesh.get_aabb(), surfaces]
	return source


func set_crowd_shadow_enabled(enabled: bool) -> void:
	if enabled and _crowd_shadow == null and _outline_model_path == AVATAR_PATH:
		if _crowd_shadow_mesh == null and ResourceLoader.exists(CROWD_SHADOW_PATH):
			_crowd_shadow_mesh = load(CROWD_SHADOW_PATH) as ArrayMesh
		var body := skeleton.get_node_or_null(^"Body") as MeshInstance3D
		if _crowd_shadow_mesh == null or body == null or body.skin == null:
			return
		if _crowd_shadow_mesh.get_meta(&"source_meshes", {}) != crowd_shadow_source(_shadow_meshes):
			return
		for source in _shadow_meshes:
			if source.get_parent() != skeleton or source.skin != body.skin:
				return
		_crowd_shadow = MeshInstance3D.new()
		_crowd_shadow.name = "CrowdShadow"
		_crowd_shadow.mesh = _crowd_shadow_mesh
		_crowd_shadow.skin = body.skin
		_crowd_shadow.skeleton = ^".."
		_crowd_shadow.layers = body.layers
		_crowd_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_crowd_shadow.hide()
		skeleton.add_child(_crowd_shadow)
	_crowd_shadow_enabled = enabled and _crowd_shadow != null
	if not _crowd_shadow_enabled and _crowd_shadow != null and _crowd_shadow.visible:
		_crowd_shadow.hide()
		_apply_shadow_tier(_render_tier, false)


func _apply_shadow_tier(tier: int, proxy_on: bool) -> void:
	for mesh in _shadow_meshes:
		if is_instance_valid(mesh):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if tier == 2 or proxy_on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _projected_height(camera: Camera3D, center: Vector3) -> float:
	if not is_instance_valid(camera):
		return INF
	var height := height_m * unit
	var depth := 1.0
	if camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
		depth = -(center - camera.global_position).dot(camera.global_basis.z) - height * 0.5
	if depth <= 0.0:
		return INF
	return camera.get_camera_projection().y.y * height * camera.get_viewport().get_visible_rect().size.y / (2.0 * depth)


func _update_render_tier(tier: int, camera: Camera3D, center: Vector3, pixels := NAN) -> void:
	if tier > 0 or _crowd_shadow_enabled:
		if is_nan(pixels):
			pixels = _projected_height(camera, center)
		# A telephoto or orthographic view can make a distant model prominent.
		if is_finite(pixels) and pixels > (128.0 if _render_tier == 0 else 152.0):
			tier = 0
	var proxy_on := _crowd_shadow_enabled and not _animation_full_rate and tier < 2 and pixels < (210.0 if _crowd_shadow.visible else 183.0)
	var proxy_changed := _crowd_shadow_enabled and proxy_on != _crowd_shadow.visible
	if proxy_changed:
		_crowd_shadow.visible = proxy_on
	if (tier == 0) != (_render_tier == 0):
		for material in _outline_passes:
			material.next_pass = _outline_passes[material] if tier == 0 else null
	if proxy_changed or (tier == 2) != (_render_tier == 2):
		_apply_shadow_tier(tier, proxy_on)
	_render_tier = tier


func _install_arm_ik(label: String, prefix: String, wrist: Node3D, hint: Node3D) -> TwoBoneIK3D:
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	var ik := TwoBoneIK3D.new()
	ik.name = label
	ik.influence = 0.0
	ik.setting_count = 1
	skeleton.add_child(ik)
	ik.set_root_bone_name(0, skeleton.get_bone_name(bones[prefix + "UpperArm"]))
	ik.set_middle_bone_name(0, skeleton.get_bone_name(bones[prefix + "LowerArm"]))
	ik.set_end_bone_name(0, skeleton.get_bone_name(bones[prefix + "Hand"]))
	ik.set_extend_end_bone(0, false)
	ik.set_target_node(0, ik.get_path_to(wrist))
	ik.set_pole_node(0, ik.get_path_to(hint))

	return ik

func _install_wall_hand() -> void:
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	for side: String in ["Right", "Left"]:
		var prefix := side.to_lower()
		var hand := WallHand.new()
		hand.side = -1.0 if side == "Right" else 1.0
		hand.shoulder = int(bones[prefix + "UpperArm"])
		hand.clavicle = skeleton.get_bone_parent(hand.shoulder)
		var wrist_bone: int = bones[prefix + "Hand"]
		var finger_prefix := "J_Bip_R_" if side == "Right" else "J_Bip_L_"
		var hand_rest := skeleton.get_bone_global_rest(wrist_bone)
		for digit in ["Index", "Middle", "Ring", "Little"]:
			for joint in [1, 2, 3]:
				var finger := skeleton.find_bone(finger_prefix + digit + str(joint))
				if finger >= 0:
					hand.support_fingers.append(finger)
					var rest := skeleton.get_bone_global_rest(finger)
					var neighbor := skeleton.find_bone(finger_prefix + digit + str(joint + (1 if joint < 3 else -1)))
					var direction := hand_rest.basis.x * hand.side
					if neighbor >= 0:
						direction = rest.origin.direction_to(skeleton.get_bone_global_rest(neighbor).origin)
						if joint == 3: direction = -direction
					var axis := rest.basis.inverse() * direction.cross(-hand_rest.basis.y).normalized()
					var bend := deg_to_rad(55.0 if joint < 3 else 40.0)
					var local_rest := skeleton.get_bone_rest(finger).basis.get_rotation_quaternion()
					hand.grip_rotations.append(local_rest * Quaternion(axis.normalized(), bend))
		hand.upper_arm_length = skeleton.get_bone_rest(bones[prefix + "LowerArm"]).origin.length()
		hand.arm_length = hand.upper_arm_length + skeleton.get_bone_rest(wrist_bone).origin.length()
		hand.wrist = Marker3D.new()
		hand.wrist.name = side + "WallWrist"
		avatar.add_child(hand.wrist)
		hand.elbow = Marker3D.new()
		avatar.add_child(hand.elbow)
		hand.ik = _install_arm_ik(side + "WallIK", prefix, hand.wrist, hand.elbow)
		hand.rotation = _install_bone_rotation(side + "WallRotation", wrist_bone, hand.wrist)
		_wall_hands.append(hand)

func supports_crate_pose() -> bool:
	return _wall_hands.size() == 2

func note_crate_push(body: Node3D, normal: Vector3) -> void:
	normal = body.heavy_crate_face(actor.global_position) if body.has_method("heavy_crate_face") else normal
	if _crate_push_left <= 0.0 or _pushed_crate == null or _pushed_crate.get_ref() != body or not normal.is_equal_approx(_crate_push_normal):
		_crate_push_contacts.clear()
	_pushed_crate = weakref(body)
	_crate_push_normal = normal
	_crate_push_left = 0.12

func prepare_crate_magic(direction: Vector3) -> bool:
	if not has_shared_staff(): return false
	_staff_idle_left = STAFF_READY_SECONDS
	if not animation_runtime.active_id.is_empty() and animation_runtime.actions.is_empty(): return true
	if animation_runtime.actions.is_empty():
		if animation_runtime.active_id.is_empty():
			begin_staff_action(direction,false)
		else:
			for id in animation_runtime.library.get_animation_list():
				var action := AnimationAction.settings(animation_runtime.library.get_animation(id))
				if action.get("slot") == "unequip" and action.get("weapon") == animation_runtime.active_id:
					animation_runtime.play(id)
					break
	return false

func face_crate(direction: Vector3) -> void:
	rotation.y = ActorFacing.local_yaw(self, direction)

func _apply_crate_magic(box: CollisionShape3D, pushing: bool, dt: float) -> void:
	for point: MeshInstance3D in _crate_magic_points: point.hide()
	if animation_runtime == null: return
	var aiming := box != null and has_shared_staff() and not animation_runtime.active_id.is_empty()
	if aiming:
		_crate_aim_at = box.global_position
		if pushing:
			var normal := box.global_basis.inverse() * _crate_push_normal
			var face := Vector3(signf(normal.x),0,0) if absf(normal.x) > absf(normal.z) else Vector3(0,0,signf(normal.z))
			_crate_aim_at = box.to_global(face * box.shape.size * 0.5)
			var tip := animation_runtime.mounts[animation_runtime.active_id].contacts.get("aim") as Node3D
			if tip != null: _show_crate_force(tip.global_position,_crate_aim_at)
	_crate_magic_weight = move_toward(_crate_magic_weight,1.0 if aiming else 0.0,dt*10.0)
	animation_runtime.aim_weight = _crate_magic_weight
	animation_runtime.aim_target = _crate_aim_at if _crate_magic_weight > 0.0 else Vector3.INF

func _show_crate_force(start: Vector3, target: Vector3) -> void:
	if _crate_magic_points.is_empty():
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(0.52, 0.76, 1.0)
		var sphere := SphereMesh.new()
		sphere.radius = 0.026
		sphere.height = 0.052
		sphere.radial_segments = 6
		sphere.rings = 3
		for index in 3:
			var point := MeshInstance3D.new()
			point.mesh = sphere
			point.material_override = material
			point.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(point)
			_crate_magic_points.append(point)
	if (target - start).dot(-_crate_push_normal) <= 0.0:
		return
	for index in _crate_magic_points.size():
		var point := _crate_magic_points[index]
		var phase := fposmod(age * 4.0 + index / 3.0, 1.0)
		point.global_position = start.lerp(target, phase)
		point.scale = Vector3.ONE * lerpf(0.6, 1.4, sin(PI * phase))
		point.show()

func _apply_crate_pose(dt: float) -> bool:
	if _wall_hands.is_empty() or not actor.has_method("carried_crate"):
		return false
	_crate_push_left = maxf(0.0, _crate_push_left - dt)
	var body: Node3D = actor.carried_crate() if supports_crate_pose() else null
	var pushing := body == null and _crate_push_left > 0.0 and _pushed_crate != null
	if pushing:
		body = _pushed_crate.get_ref() as Node3D
	var box: CollisionShape3D = body.crate_box() if is_instance_valid(body) and not _swimming_pose else null
	var magic: bool = actor.uses_crate_magic()
	if magic:
		if box != null and not pushing:
			prepare_crate_magic(actor.interaction_forward())
		_apply_crate_magic(box, pushing, dt)
		if box != null:
			for hand: WallHand in _wall_hands:
				hand.ik.influence = move_toward(hand.ik.influence, 0.0, dt * 12.0)
				hand.rotation.influence = hand.ik.influence
		return box != null
	var crouch := 0.0
	var lean := 0.0
	var brace := 0.0
	if box != null:
		var phase: float = body.crate_action_phase
		brace = 0.0 if pushing else 1.0
		match body.crate_action:
			"lift":
				crouch = smoothstep(0.0, 0.35, phase) * (1.0 - smoothstep(0.35, 1.0, phase))
				brace = smoothstep(0.65, 1.0, phase)
			"place":
				crouch = smoothstep(0.0, 0.85, phase)
				brace = 1.0 - smoothstep(0.0, 0.40, phase)
			"throw":
				lean = 0.30 * smoothstep(0.48, 1.0, phase) - 0.19 * sin(PI * smoothstep(0.0, 0.55, phase))
				brace = 1.0 - smoothstep(0.0, 0.40, phase)
		if pushing:
			lean = 0.26
	_crate_crouch = lerpf(_crate_crouch, crouch, 1.0 - exp(-16.0 * dt))
	_crate_lean = lerpf(_crate_lean, lean + crouch * 0.36 - brace * 0.13, 1.0 - exp(-22.0 * dt))
	_crate_look = lerpf(_crate_look, brace * deg_to_rad(32.0), 1.0 - exp(-12.0 * dt))
	if absf(_crate_lean) > 0.001:
		if pushing:
			var chest: int = avatar.get_meta("hoshi_bones").chest
			var pose := skeleton.get_bone_pose_rotation(chest)
			skeleton.set_bone_pose_rotation(chest, Quaternion(Vector3.RIGHT, _crate_lean) * pose)
		else:
			_bend_mantle_chest(_crate_lean)
	if absf(_crate_look) > 0.001:
		_rotate_mantle_pose(_terrain_head, _crate_look, Vector3.UP)
	if _crate_crouch > 0.005 and actor.is_on_floor():
		var feet: Array[Vector3] = []
		for bone in _gait_foot_bones:
			feet.append(skeleton.to_global(skeleton.get_bone_global_pose(bone).origin))
		avatar.position.y -= _crate_crouch * 0.30
		for side in feet.size():
			_gait_ankles[side].global_position = feet[side]
			_gait_leg_ik[side].influence = maxf(_gait_leg_ik[side].influence, smoothstep(0.0, 0.2, _crate_crouch))
	if box == null:
		for hand: WallHand in _wall_hands:
			_raise_crate_clavicle(hand, 0.0, dt)
		return false
	var half: Vector3 = box.shape.size * 0.5
	var forward := global_basis.z.normalized()
	if pushing:
		forward = -_crate_push_normal
		face_crate(forward)
	else:
		var direction: Vector3 = actor.interaction_forward()
		rotation.y = atan2(direction.x, direction.z)
		forward = direction
	for hand: WallHand in _wall_hands:
		var clearance := 0.022
		var overhead := 0.0
		var normal: Vector3 = body.heavy_crate_face(actor.global_position) if not pushing else _crate_push_normal
		var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(hand.shoulder).origin)
		var rear_height := clampf(box.to_local(shoulder - Vector3.UP * unit * 0.14).y, -half.y * 0.84, half.y * 0.84)
		var face := (box.global_basis.inverse() * normal).normalized()
		var across_face := Vector3.UP.cross(face)
		if (box.global_basis * across_face).dot(global_basis.x) < 0.0:
			across_face = -across_face
		var side_offset := across_face * half * hand.side * 0.36
		var point := box.to_global(face * half + side_offset + Vector3.UP * rear_height)
		var fingers := Vector3.UP.slide(normal).normalized()
		if not pushing:
			overhead = 1.0
			match body.crate_action:
				"lift": overhead = smoothstep(0.69, 0.91, body.crate_action_phase)
				"place": overhead = 1.0 - smoothstep(0.13, 0.33, body.crate_action_phase)
			# Keep the forearm outside the box and support its bottom near the lip.
			var support_depth := 0.015 if hand.side < 0.0 else 0.035
			var support_width := 0.36 if hand.side < 0.0 else 0.42
			var support := box.to_global(face * (half - Vector3.ONE * unit * support_depth)
				+ across_face * half * hand.side * support_width - Vector3.UP * half.y)
			point = point.lerp(support, overhead)
			normal = normal.lerp(-box.global_basis.y.normalized(), overhead).normalized()
			fingers = Vector3.UP.lerp(forward, overhead).slide(normal).normalized()
			clearance = lerpf(clearance, 0.026, overhead)
		if pushing:
			normal = _crate_push_normal.normalized()
			if not _crate_push_contacts.has(hand.side):
				_crate_push_contacts[hand.side] = _crate_face_contact(box, hand, normal, half)
			point = box.to_global(_crate_push_contacts[hand.side])
			fingers = Vector3.UP.slide(normal).normalized()
		var hand_x := fingers * hand.side
		var grip_basis := Basis(hand_x, normal, hand_x.cross(normal))
		var target := Transform3D(grip_basis, point + normal * (unit * clearance) - fingers * (unit * 0.04))
		_raise_crate_clavicle(hand, overhead * 0.15, dt)
		shoulder = skeleton.to_global(skeleton.get_bone_global_pose(hand.shoulder).origin)
		var ratio := shoulder.distance_to(target.origin) / (hand.arm_length * unit)
		var grasp := 1.0 - smoothstep(lerpf(0.92, 0.98, overhead), 1.08, ratio)
		if overhead > 0.0:
			for finger in hand.support_fingers:
				var rest := skeleton.get_bone_rest(finger).basis.get_rotation_quaternion()
				var finger_pose := skeleton.get_bone_pose_rotation(finger)
				skeleton.set_bone_pose_rotation(finger, finger_pose.slerp(rest, overhead * grasp * 0.85))
		hand.pose = target
		hand.contact_id = 0
		_set_hand_pose(hand, shoulder, forward, global_basis.x.normalized(), move_toward(hand.ik.influence, grasp, dt * 12.0))
	return true


func _record_contact_frame() -> void:
	if not visible or _wall_hands.size() != 2:
		return
	var kind := ""
	if actor.door_is_swinging():
		kind = "door"
	elif _crate_push_left > 0.0 and not actor.uses_crate_magic():
		kind = "crate"
	if _contact_trace_kind != "" and kind != _contact_trace_kind:
		if kind.is_empty() and _contact_trace_kind == "crate" and _wall_hands[0].ik.influence > 0.01:
			_append_contact_frame("Отпускание")
			return
		_append_contact_frame("Отпускание")
		var traces := ConfigFile.new()
		traces.load(MotionControls.CONTACT_TRACE_PATH)
		traces.set_value(_contact_trace_kind, "frames", _contact_trace_frames)
		traces.save(MotionControls.CONTACT_TRACE_PATH)
		_contact_trace_frames.clear()
		_contact_trace_kind = ""
	if kind.is_empty():
		return
	if _contact_trace_kind.is_empty():
		_contact_trace_kind = kind
		_contact_trace_started = Time.get_ticks_msec()
	var grip := _wall_hands[0].ik.influence
	var phase := "Контакт" if grip >= 0.9 else "Подход"
	if kind == "door" and actor.door_reach_phase() >= 0.57:
		phase = "Отпускание"
	_append_contact_frame(phase)


func _append_contact_frame(phase: String) -> void:
	var hands: Array[Dictionary] = []
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	for index in 2:
		var hand := _wall_hands[index]
		var wrist_bone: int = bones["rightHand" if index == 0 else "leftHand"]
		var wrist := skeleton.to_global(skeleton.get_bone_global_pose(wrist_bone).origin)
		var elbow := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.get_bone_parent(wrist_bone)).origin)
		var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(hand.shoulder).origin)
		hands.append({"wrist": to_local(wrist), "elbow": to_local(elbow), "shoulder": to_local(shoulder),
			"target": to_local(hand.pose.origin), "ik": hand.ik.influence})
	var frame := {"ms": Time.get_ticks_msec() - _contact_trace_started, "phase": phase, "hands": hands}
	if _contact_trace_frames.size() < 300:
		_contact_trace_frames.append(frame)
	else:
		_contact_trace_frames[-1] = frame


func _crate_face_contact(box: CollisionShape3D, hand: WallHand, normal: Vector3, half: Vector3) -> Vector3:
	var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(hand.shoulder).origin)
	var local := box.to_local(shoulder - Vector3.UP * unit * 0.10).clamp(-half * 0.85, half * 0.85)
	var axis := 0 if absf(normal.dot(box.global_basis.x.normalized())) > absf(normal.dot(box.global_basis.z.normalized())) else 2
	local[axis] = half[axis] * signf(normal.dot(box.global_basis[axis]))
	return local

func _raise_crate_clavicle(hand: WallHand, amount: float, dt: float) -> void:
	hand.clavicle_raise = move_toward(hand.clavicle_raise, amount, dt * 7.0)
	if hand.clavicle_raise <= 0.0:
		return
	hand.clavicle_base = skeleton.get_bone_pose_rotation(hand.clavicle)
	hand.clavicle_overlaid = true
	var pose := skeleton.get_bone_global_pose(hand.clavicle)
	pose.basis = Basis(Vector3.BACK, hand.side * hand.clavicle_raise * 0.64) * pose.basis
	skeleton.set_bone_global_pose(hand.clavicle, pose)

func _update_wall_hand(dt: float) -> void:
	if _wall_hands.is_empty():
		return
	var forward := global_basis.z.normalized()
	var across := global_basis.x.normalized()
	var selected: WallHand
	var hit := {}
	var side_contact := false
	if visible and current_motion.ends_with("_stowed") and actor.is_on_floor() and not _swimming_pose \
			and not _staff_ready and not staff_action_active() and not actor.has_meta("ember_carried_item"):
		var right := _wall_hands[0]
		hit = _wall_hand_hit(right, forward, Vector3.ZERO, 0.47)
		if not hit.is_empty():
			selected = right
		else:
			var closest := INF
			for hand: WallHand in _wall_hands:
				var outward := across * hand.side
				var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(hand.shoulder).origin)
				# Start inside the capsule even if the shoulder overlaps the wall.
				var inset := maxf(0.0, (shoulder - global_position).dot(outward))
				var lead := forward * (0.19 * unit) - outward * inset
				var candidate := _wall_hand_hit(hand, outward, lead, 0.38 + inset / unit)
				if not candidate.is_empty() and float(candidate.distance) < closest:
					selected = hand
					hit = candidate
					closest = candidate.distance
			side_contact = selected != null
	for hand: WallHand in _wall_hands:
		_apply_wall_hand(hand, hit if hand == selected else {}, side_contact, forward, across, dt)

func _wall_hand_hit(hand: WallHand, direction: Vector3, lead: Vector3, reach: float) -> Dictionary:
	var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(hand.shoulder).origin)
	# The contact is at the palm. Its wrist offset already lowers the target.
	var start := shoulder + lead + Vector3.UP * (0.02 * unit)
	var ray := PhysicsRayQueryParameters3D.create(start, start + direction * (reach * unit), actor.collision_mask, [actor.get_rid()])
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		var normal: Vector3 = hit.normal
		if hit.collider is StaticBody3D and absf(normal.y) <= 0.25 and direction.dot(normal) <= -0.60:
			hit.distance = start.distance_to(hit.position)
			return hit
	return {}

func _apply_wall_hand(hand: WallHand, hit: Dictionary, sliding: bool, forward: Vector3, across: Vector3, dt: float) -> void:
	var weight := hand.ik.influence
	var goal := 0.0
	var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(hand.shoulder).origin)
	if not hit.is_empty():
		var point: Vector3 = hit.position
		var normal: Vector3 = hit.normal
		var collider_id: int = hit.collider_id
		var left_plane := absf(normal.dot(hand.contact_point - point)) > 0.02 * unit
		if sliding or collider_id != hand.contact_id or left_plane or hand.contact_point.distance_to(point) > 0.12 * unit:
			hand.contact_point = point
		hand.contact_id = collider_id
		var finger_direction := Vector3.UP + forward * (0.65 if sliding else 0.0)
		var fingers := finger_direction.slide(normal).normalized()
		# The fingers run along mirrored X axes and the back of each hand faces +Y.
		var hand_x := fingers * hand.side
		var local_basis := Basis(hand_x, normal, hand_x.cross(normal))
		var target := Transform3D(local_basis, hand.contact_point + normal * (0.025 * unit) - fingers * (0.04 * unit))
		var reach_ratio := shoulder.distance_to(target.origin) / (hand.arm_length * unit)
		goal = smoothstep(0.18, 0.36, reach_ratio) * (1.0 - smoothstep(0.90, 1.0, reach_ratio))
		hand.pose = target if is_zero_approx(weight) else hand.pose.interpolate_with(target, 1.0 - exp(-30.0 * dt))
	else:
		hand.contact_id = 0
	weight = move_toward(weight, goal, dt * (6.0 if goal > weight else 9.0))
	_set_hand_pose(hand, shoulder, forward, across, weight)

func _set_hand_pose(hand: WallHand, shoulder: Vector3, forward: Vector3, across: Vector3, weight: float) -> void:
	if weight > 0.0:
		hand.wrist.global_transform = hand.pose
		# Keep the elbow down and back, with a pole perpendicular to the reach.
		var reach_axis := shoulder.direction_to(hand.pose.origin)
		var bend := (Vector3.DOWN - forward * 0.42 + across * hand.side * 0.24).slide(reach_axis)
		if bend.length_squared() < 0.04:
			bend = (-forward).slide(reach_axis)
		hand.elbow.global_position = shoulder + bend.normalized() * (0.35 * unit)
	hand.ik.influence = weight
	hand.rotation.influence = weight

func _pose_climb_hand(hand: WallHand, point: Vector3, tangent: Vector3, outward: Vector3, opening: float,
		grasp_weight := -1.0) -> void:
	var normal := outward.slide(tangent).normalized()
	var across := normal.cross(tangent).normalized()
	var local_basis := Basis(across, normal, across.cross(normal))
	# The wrist sits outside the rope. The palm and curled digits meet at the rope's centerline.
	var palm_contact := Vector3(0.061 * hand.side, -0.013, 0.003)
	var palm := point + outward * (unit * lerpf(0.014, 0.12, opening))
	hand.pose = Transform3D(local_basis, palm - local_basis * palm_contact * unit)
	var grasp := (_cable_weight if grasp_weight < 0.0 else grasp_weight) * (1.0 - 0.90 * opening)
	_curl_support_fingers(hand, grasp)


func _curl_support_fingers(hand: WallHand, grasp: float) -> void:
	for index in hand.support_fingers.size():
		var finger := hand.support_fingers[index]
		var base := skeleton.get_bone_pose_rotation(finger)
		hand.finger_base[finger] = base
		skeleton.set_bone_pose_rotation(finger, base.slerp(hand.grip_rotations[index], grasp))


func _apply_cable_grip(dt: float) -> bool:
	if _wall_hands.is_empty() or not actor.has_method("cable_hand_targets"):
		return false
	var contact: Dictionary = actor.cable_hand_targets()
	var goal: float = contact.get("weight", 0.0)
	if _cable_weight <= 0.0 and contact.is_empty():
		return false
	_cable_weight = move_toward(_cable_weight, goal, dt * (8.0 if goal > _cable_weight else 12.0))
	if _gait_leg_ik.is_empty():
		avatar.position.y = _avatar_base_y
	if _cable_weight <= 0.0:
		_cable_phase = 0.0
		return false
	var forward := global_basis.z.normalized()
	var across := global_basis.x.normalized()
	if not contact.is_empty():
		var tangent: Vector3 = contact.tangent
		var facing := tangent.cross(Vector3.UP).normalized()
		var climb_outward: Vector3 = contact.get("climb_outward", Vector3.ZERO)
		if not climb_outward.is_zero_approx(): facing = -climb_outward
		if not facing.is_zero_approx():
			rotation.y = lerp_angle(rotation.y, atan2(facing.x, facing.z), 1.0 - exp(-20.0 * dt))
			forward = global_basis.z.normalized()
			across = global_basis.x.normalized()
		var points: PackedVector3Array = contact.points
		var opening: PackedFloat32Array = contact.get("opening", PackedFloat32Array())
		var rise := 0.0
		for side in _wall_hands.size():
			var hand := _wall_hands[side]
			var palm := points[side] - Vector3.UP * (0.035 * unit) - forward * (0.04 * unit)
			if climb_outward.is_zero_approx():
				var fingers := forward * hand.side
				hand.pose = Transform3D(Basis(fingers, Vector3.DOWN, fingers.cross(Vector3.DOWN)), palm)
			else:
				_pose_climb_hand(hand, points[side], tangent, climb_outward, opening[side])
				palm = hand.pose.origin
			var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(hand.shoulder).origin)
			var span := palm - shoulder
			var reach := hand.arm_length * unit * 0.96
			var vertical_reach := sqrt(maxf(0.0, reach * reach - Vector2(span.x, span.z).length_squared()))
			rise = maxf(rise, span.y - vertical_reach)
		avatar.position.y += minf(rise / unit, 0.19) * _cable_weight
	for hand: WallHand in _wall_hands:
		var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(hand.shoulder).origin)
		var span := shoulder.distance_to(hand.pose.origin) / (hand.arm_length * unit)
		_set_hand_pose(hand, shoulder, forward, across, _cable_weight * (1.0 - smoothstep(1.01, 1.24, span)))
	var tuck := 0.35
	if motion.has_animation(MotionControls.CABLE):
		var clip := motion.get_animation(MotionControls.CABLE)
		_cable_phase = fposmod(_cable_phase + dt / clip.length, 1.0)
		tuck = MotionControls.weight(clip, &"hang_tuck", _cable_phase, tuck)
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	for key in ["leftLowerLeg", "rightLowerLeg"]:
		if bones.has(key):
			var bone: int = bones[key]
			var pose := skeleton.get_bone_pose_rotation(bone)
			skeleton.set_bone_pose_rotation(bone, Quaternion(Vector3.RIGHT, tuck * _cable_weight) * pose)
	return true

func climb_grip_height(fallback: float) -> float:
	if _wall_hands.is_empty():
		return fallback
	var hand := _wall_hands[0]
	var shoulder := skeleton.get_bone_global_rest(hand.shoulder).origin
	return skeleton.to_global(shoulder).y - avatar.global_position.y + _avatar_base_y * unit - hand.arm_length * unit * 0.12


func prepare_cable_grip() -> bool:
	if staff_action_active():
		return false
	_staff_ready = false
	_staff_idle_left = 0.0
	return true

func socket_item_hand_pose() -> Transform3D:
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	var pose := skeleton.global_transform * skeleton.get_bone_global_pose(int(bones.rightHand))
	pose.basis = pose.basis.orthonormalized()
	return pose


var _fishing_grip_point := Vector3.INF
var _fishing_left_point := Vector3.INF


func fishing_grip() -> Dictionary:
	var contacts := {}
	if _fishing_grip_point.is_finite(): contacts.position = _fishing_grip_point
	if _fishing_left_point.is_finite(): contacts.left_position = _fishing_left_point
	return contacts


func apply_fishing_slot(slot: StringName, duration := 0.0, fallback := &"") -> Dictionary:
	if not is_instance_valid(animation_runtime) or animation_runtime.library == null: return {}
	if not fallback.is_empty() and not animation_runtime.library.has_animation(slot):
		slot = fallback
		duration = 0.0
	if animation_runtime.library.has_animation(slot):
		animation_runtime.set_context(animation_context(), animation_action_occupied())
	if not animation_runtime.play_activity_slot(slot, duration): return {}
	var rod := animation_runtime.activity_item_frame()
	var catch_socket := animation_runtime.grip_world("fishing_left")
	return {"position": rod.origin, "direction": -rod.basis.z.normalized(), "left_position": catch_socket.origin}


func _apply_fishing_hands(dt: float) -> bool:
	var player := actor as EmberPlayer
	if player == null or not player.fishing_active or _wall_hands.size() < 2:
		_fishing_grip_point = Vector3.INF
		_fishing_left_point = Vector3.INF
		return false
	var facing := player.interaction_forward()
	var heading := ActorFacing.local_yaw(self, facing)
	rotation.y = lerp_angle(rotation.y, heading, 1.0 - exp(-10.0 * dt))
	if player.fishing_hands.is_empty():
		for hand in _wall_hands:
			hand.ik.influence = 0.0
			hand.rotation.influence = 0.0
		_fishing_grip_point = Vector3.INF
		_fishing_left_point = Vector3.INF
		return true
	var across := Vector3.UP.cross(facing).normalized()
	_fishing_grip_point = _pose_fishing_hand(_wall_hands[0], player.fishing_hands[0], facing, across)
	_fishing_left_point = _pose_fishing_hand(_wall_hands[1], player.fishing_hands[1], facing, across)
	return true


func _pose_fishing_hand(hand: WallHand, grip: Dictionary, facing: Vector3, across: Vector3) -> Vector3:
	var weight := float(grip.get("weight", 1.0))
	if grip.is_empty() or weight <= 0.0:
		hand.ik.influence = 0.0
		hand.rotation.influence = 0.0
		return Vector3.INF

	var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(hand.shoulder).origin)
	var point: Vector3 = grip.position
	var reach_axis := shoulder.direction_to(point)
	var upper := hand.upper_arm_length * unit
	var lower := hand.arm_length * unit - upper
	var reach := clampf(shoulder.distance_to(point) - 0.048 * unit,
		absf(upper - lower) + 0.01 * unit, (upper + lower) * 0.93)
	hand.pose.origin = shoulder + reach_axis * reach
	_set_hand_pose(hand, shoulder, facing, across, weight)
	# Reconstruct the elbow from the same lengths and pole as the arm IK so the
	# wrist follows the forearm even when a steep rod angle changes the grip.
	var along := (upper * upper + reach * reach - lower * lower) / (2.0 * reach)
	var bend := (hand.elbow.global_position - shoulder).slide(reach_axis).normalized()
	var elbow := shoulder + reach_axis * along + bend * sqrt(maxf(0.0, upper * upper - along * along))
	var fingers := elbow.direction_to(hand.pose.origin)
	var back := (across * hand.side + Vector3.UP * 0.48).slide(fingers)
	if back.length_squared() < 0.04:
		back = facing.slide(fingers)
	back = back.normalized()
	var hand_x := fingers * hand.side
	hand.pose.basis = Basis(hand_x, back, hand_x.cross(back))
	hand.wrist.global_basis = hand.pose.basis
	_curl_support_fingers(hand, float(grip.get("curl", 0.92)) * weight)
	return hand.pose * (Vector3(0.061 * hand.side, -0.016, 0.0) * unit)


func _apply_socket_hand() -> bool:
	if _wall_hands.is_empty() or not actor.has_method("socket_hand_target"):
		return false
	var target: Dictionary = actor.socket_hand_target()
	if target.is_empty():
		return false
	var hand := _wall_hands[0]
	var normal: Vector3 = target.normal
	var across := global_basis.x.normalized()
	var fingers := Vector3.UP.slide(normal).normalized()
	if fingers.is_zero_approx(): fingers = across
	var hand_x := -fingers
	hand.pose = Transform3D(Basis(hand_x, normal, hand_x.cross(normal)), target.position)
	var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(hand.shoulder).origin)
	var reach := shoulder.distance_to(hand.pose.origin) / (hand.arm_length * unit)
	_set_hand_pose(hand, shoulder, -normal, across, float(target.weight) * (1.0 - smoothstep(1.0, 1.22, reach)))
	_apply_wall_hand(_wall_hands[1], {}, false, -normal, across, get_process_delta_time())
	return true


func can_reach_door() -> bool:
	return visible and not _wall_hands.is_empty() and motion.has_animation(MotionControls.DOOR) and not _staff_ready and not staff_action_active()

func door_reach_duration() -> float:
	return motion.get_animation(MotionControls.DOOR).length

func _apply_door_reach() -> bool:
	if not actor.has_method("door_hand_contact"):
		return false
	var contact: Marker3D = actor.door_hand_contact()
	if not is_instance_valid(contact) or not can_reach_door():
		return false
	var hand := _wall_hands[0]
	var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(hand.shoulder).origin)
	var normal := contact.global_basis.z.normalized()
	var phase: float = actor.door_reach_phase()
	var grip := MotionControls.weight(motion.get_animation(MotionControls.DOOR), &"grip_weight", phase, phase)
	if actor.door_is_swinging():
		grip = smoothstep(0.12, 0.35, phase) * (1.0 - smoothstep(0.56, 0.74, phase))
	var fingers := Vector3.UP.slide(normal).normalized()
	var hand_x := -fingers
	hand.pose = Transform3D(Basis(hand_x, normal, hand_x.cross(normal)), contact.global_position + normal * (0.025 * unit) - fingers * (0.04 * unit))
	var reach := shoulder.distance_to(hand.pose.origin) / (hand.arm_length * unit)
	_set_hand_pose(hand, shoulder, -normal, global_basis.x.normalized(), grip * (1.0 - smoothstep(0.93, 1.12, reach)))
	_apply_wall_hand(_wall_hands[1], {}, false, -normal, global_basis.x.normalized(), get_process_delta_time())
	return true

func _install_bone_rotation(label: String, bone: int, target: Node3D) -> CopyTransformModifier3D:
	var modifier := CopyTransformModifier3D.new()
	modifier.name = label
	modifier.influence = 0.0
	modifier.setting_count = 1
	skeleton.add_child(modifier)
	modifier.set_apply_bone_name(0, skeleton.get_bone_name(bone))
	modifier.set_reference_type(0, BoneConstraint3D.REFERENCE_TYPE_NODE)
	modifier.set_reference_node(0, modifier.get_path_to(target))
	modifier.set_copy_flags(0, CopyTransformModifier3D.TRANSFORM_FLAG_ROTATION)
	modifier.set_axis_flags(0, CopyTransformModifier3D.AXIS_FLAG_ALL)
	modifier.set_amount(0, 1.0)
	modifier.set_relative(0, false)
	modifier.set_additive(0, false)
	return modifier

func _install_stop_ik() -> void:
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	_terrain_head = int(bones.head)
	for side: String in ["left", "right"]:
		var ankle := Marker3D.new()
		avatar.add_child(ankle)
		var knee := Marker3D.new()
		avatar.add_child(knee)
		knee.position = Vector3(-0.12 if side == "right" else 0.12, 0.45, 0.55)
		if side == "right":
			_right_gait_knee = knee
		var ik := TwoBoneIK3D.new()
		ik.setting_count = 1
		ik.influence = 0.0
		skeleton.add_child(ik)
		var foot: int = bones[side + "Foot"]
		ik.set_root_bone_name(0, skeleton.get_bone_name(bones[side + "UpperLeg"]))
		ik.set_middle_bone_name(0, skeleton.get_bone_name(bones[side + "LowerLeg"]))
		ik.set_end_bone_name(0, skeleton.get_bone_name(foot))
		ik.set_extend_end_bone(0, false)
		ik.set_target_node(0, ik.get_path_to(ankle))
		ik.set_pole_node(0, ik.get_path_to(knee))
		_gait_ankles.append(ankle)
		_gait_leg_ik.append(ik)
		_gait_foot_bones.append(foot)
		var toe := Marker3D.new()
		avatar.add_child(toe)
		var toe_bone: int = bones[side + "Toes"]
		_stance_toes.append(toe)
		_stance_toe_bones.append(toe_bone)
		_stance_rotations.append(_install_bone_rotation(side + "StanceFoot", foot, ankle))
		_stance_rotations.append(_install_bone_rotation(side + "StanceToe", toe_bone, toe))
func _install_rendered_foot_readback() -> void:
	var bones: Dictionary = avatar.get_meta("hoshi_bones", {})
	if _gait_foot_bones.size() == 2:
		_readback_foot_bones.assign(_gait_foot_bones)
	elif bones.has("leftFoot") and bones.has("rightFoot"):
		_readback_foot_bones.assign([int(bones.leftFoot), int(bones.rightFoot)])
	else:
		return
	_gait_rendered_feet.resize(2)
	skeleton.skeleton_updated.connect(_record_rendered_feet)


func _audio_gait() -> String:
	var gait := _gait_band(current_motion)
	if gait in ["walk", "jog", "run"] or animation_profile.is_empty(): return gait
	for context: String in ["walk", "jog", "run"]:
		if str(animation_profile.contexts.get(context, "")) == current_motion: return context
	return ""


func _record_rendered_feet() -> void:
	if not is_inside_tree() or not is_instance_valid(actor) or not actor.is_inside_tree():
		return
	if not is_instance_valid(skeleton) or not skeleton.is_inside_tree():
		return
	var review_pose := _stance_toe_bones.size() == 2 and _mixamo_start_enabled and (current_motion.begins_with("idle") or current_motion == MIXAMO_START)
	if not review_pose and _gait_stop_elapsed < 0.0 and _audio_gait() not in ["walk", "jog", "run"]:
		return
	var frame := Engine.get_process_frames()
	if frame == _gait_pose_frame: return
	var physics_frame := Engine.get_physics_frames()
	var fresh := (frame == _gait_pose_frame + 1 and physics_frame <= _gait_rendered_frame + 2
		and actor.global_position.distance_to(_gait_rendered_origin) <= unit * 0.16)
	var step := get_process_delta_time()
	for side in 2:
		var pose := skeleton.global_transform * skeleton.get_bone_global_pose(_readback_foot_bones[side])
		_gait_rendered_velocity[side] = (pose.origin - _gait_rendered_feet[side].origin) / step if fresh and step > 0.0 else Vector3.ZERO
		_gait_rendered_feet[side] = pose
	_gait_pose_frame = frame
	_gait_rendered_origin = actor.global_position
	if review_pose:
		for side in 2:
			_mixamo_rendered_toes[side] = skeleton.to_global(skeleton.get_bone_global_pose(_stance_toe_bones[side]).origin)
	_gait_rendered_frame = Engine.get_physics_frames()

func audio_contact_pose() -> Dictionary:
	if _gait_rendered_frame < 0 or _gait_rendered_feet.size() < 2 or motion == null or not motion.has_animation(current_motion):
		return {}
	var length := motion.current_animation_length
	var gait := _audio_gait()
	if length <= 0.0 or gait not in ["walk", "jog", "run"]: return {}
	var animation := motion.get_animation(current_motion)
	var contacts := [-1.0, -1.0]
	var releases := [0.0, 0.0]
	var markers := [false, false]
	var feet: Array[Vector3] = []
	for side in 2:
		var marker := &"left_contact" if side == 0 else &"right_contact"
		markers[side] = animation.has_marker(marker)
		if markers[side] or _gait_band(current_motion) in ["walk", "jog", "run"]:
			contacts[side] = _gait_contact_phase(current_motion, side)
		if contacts[side] >= 0.0:
			releases[side] = fposmod(float(contacts[side]) + _gait_stance_length(current_motion, side), 1.0)
		feet.append(_gait_rendered_feet[side].origin)
	return {"clip": current_motion, "phase": fposmod(motion.current_animation_position / length, 1.0),
		"gait": gait, "feet": feet, "velocities": _gait_rendered_velocity, "contacts": contacts, "markers": markers,
		"releases": releases, "frame": _gait_pose_frame, "physics": _gait_rendered_frame}


func _update_animation_importance()->void:
	var full_rate:=important_character or AnimationDistanceLod.is_party_visual(actor)
	if is_instance_valid(_hair_controller):
		_hair_controller.camera_visibility_enabled = crowd_pose_lod and not full_rate
	if full_rate==_animation_full_rate:return
	_animation_full_rate=full_rate
	_animation_lod.set_secondary_motion_enabled(full_rate)

func configure_locomotion_variants(alternate_idle: bool, original_walk: bool) -> void:
	_use_alt_idle = alternate_idle and motion.has_animation(&"idle_alt")
	_use_original_walk = original_walk


func _locomotion_clip() -> String:
	var gait_speed := speed_mps / _terrain_stride
	if gait_speed < 0.08:
		return _idle_base_motion()
	if gait_speed < 1.8:
		return "walk_adventure" if not _use_original_walk and motion.has_animation(&"walk_adventure") else "walk"
	if gait_speed < 3.7 and motion.has_animation(&"jog"):
		return "jog"
	return "run"

func _select_motion() -> String:
	if not animation_profile.is_empty():
		var context:=animation_context()
		return animation_profile.contexts.get(context,animation_profile.contexts.get("stand","idle"))
	if _mantle_active:
		return MotionControls.MANTLE
	if _swimming_pose and motion.has_animation(&"swim_stowed"):
		return "swim_stowed" if speed_mps > 0.12 else "swim_idle_stowed"
	if _falling and motion.has_animation(&"fall_stowed"):
		return "fall_stowed"
	if traversal_roll_active():
		return "roll_stowed"
	if (_landing_requested or (current_motion == "land_stowed" and motion.is_playing())) and motion.has_animation(&"land_stowed"):
		return "land_stowed"
	if staff_strike_active():
		return current_motion
	if _gait_waiting_contact:
		return current_motion
	if _jog_reverse_direction != 0.0:
		return current_motion
	var clip := _idle_base_motion() if _gait_braking else _locomotion_clip()
	if not _tempo_override.is_empty():
		if _gait_band(clip) == _tempo_override:
			_tempo_override = ""
		elif _tempo_override == "walk":
			clip = "walk_adventure" if not _use_original_walk and motion.has_animation(&"walk_adventure") else "walk"
		else:
			clip = _tempo_override
	return _staff_motion_variant(clip)


func _item_base_stance() -> Animation:
	var idle := _staff_motion_variant(_idle_base_motion())
	return motion.get_animation(idle) if motion.has_animation(idle) else null


func _idle_base_motion() -> String:
	return "idle_alt" if _use_alt_idle else "idle"


func _staff_motion_variant(clip: String) -> String:
	if (has_shared_staff() or not _staff_ready or not _staff_profile.is_empty()) and motion.has_animation(clip + "_stowed"):
		return clip + "_stowed"
	return clip


func mantle_duration() -> float:
	if _wall_hands.size() != 2 or _gait_ankles.size() != 2 or not has_trial_staff() or _staff_ready or staff_action_active() or not motion.has_animation(MotionControls.MANTLE):
		return 0.0
	return motion.get_animation(MotionControls.MANTLE).length


func mantle_unassisted_height() -> float:
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	var frame := avatar.global_transform.affine_inverse() * skeleton.global_transform
	var hip := frame * skeleton.get_bone_global_rest(bones.rightUpperLeg).origin
	# With the thigh horizontal and the shin vertical, the ankle sits
	# one shin length below the hip. Measure to the sole, not the ankle.
	var shin := skeleton.get_bone_rest(bones.rightFoot).origin.length()
	return (hip.y + _avatar_base_y - shin - 0.09) * unit


func mantle_waist_height() -> float:
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	var frame := avatar.global_transform.affine_inverse() * skeleton.global_transform
	var hips := frame * skeleton.get_bone_global_rest(bones.hips).origin
	return (hips.y + _avatar_base_y) * unit


func begin_mantle(points: Array[Vector3], forward: Vector3, supports: Array[Vector3], hands_first: bool, jumps: bool) -> void:
	_mantle_active = true
	_mantle_palms = points
	_mantle_facing = forward
	_mantle_hands_first = hands_first
	_mantle_jumps = jumps
	_ledge_jump_phase = 0.0
	rotation.y = atan2(forward.x, forward.z)
	_mantle_foot_start = skeleton.to_global(skeleton.get_bone_global_pose(_gait_foot_bones[1]).origin)
	_mantle_ankle_target = supports[0] + Vector3.UP * unit * 0.09
	_mantle_knee_target = supports[0] + Vector3.UP * unit * 0.065
	if hands_first:
		_mantle_left_knee_target = supports[1] + Vector3.UP * unit * 0.065
	else:
		var bones: Dictionary = avatar.get_meta("hoshi_bones")
		_mantle_back_ankle = skeleton.global_transform * skeleton.get_bone_global_pose(_gait_foot_bones[0])
		for key in ["chest", "rightUpperArm", "rightLowerArm", "rightHand", "leftUpperArm", "leftLowerArm", "leftHand"]:
			var bone: int = bones[key]
			_mantle_step_upper_pose[bone] = skeleton.get_bone_pose_rotation(bone)
	if jumps:
		for index in 2:
			_ledge_jump_start.append(skeleton.to_global(skeleton.get_bone_global_pose(_gait_foot_bones[index]).origin))
			_ledge_jump_landing.append(supports[1 - index] + Vector3.UP * unit * 0.09)
	_mantle_knee_home = _right_gait_knee.position
	wait_for_gait_stop_contact(false)
	set_gait_braking(false)
	_clear_tempo_plant()
	_falling = false
	_landing_requested = false


func set_ledge_jump_phase(phase: float) -> void:
	_ledge_jump_phase = phase


func finish_mantle() -> void:
	_mantle_active = false
	_mantle_step_upper_pose.clear()
	_mantle_palms.clear()
	_ledge_jump_start.clear()
	_ledge_jump_landing.clear()
	_mantle_knee_weight = 0.0
	_gait_leg_ik[1].influence = 0.0
	_gait_leg_ik[0].influence = 0.0
	_stance_rotations[0].influence = 0.0
	_stance_rotations[2].influence = 0.0
	_right_gait_knee.position = _mantle_knee_home
	for hand: WallHand in _wall_hands:
		hand.ik.influence = 0.0
		hand.rotation.influence = 0.0


func _apply_mantle_hands() -> bool:
	if not _mantle_active:
		return false
	var clip := motion.get_animation(MotionControls.MANTLE)
	var time := motion.current_animation_position
	var phase := time / clip.length
	if not _mantle_hands_first:
		for bone: int in _mantle_step_upper_pose:
			skeleton.set_bone_pose_rotation(bone, _mantle_step_upper_pose[bone])
		for hand: WallHand in _wall_hands:
			hand.ik.influence = 0.0
			hand.rotation.influence = 0.0
		if _mantle_jumps:
			_apply_ledge_jump(_ledge_jump_phase)
		else:
			avatar.position.y -= _mantle_foot_crouch(phase)
			_apply_mantle_foot(phase)
		return true
	_lean_into_mantle(phase)
	var touch := clip.get_marker_time(&"palms_down")
	var release := clip.get_marker_time(&"palms_release")
	var weight := smoothstep(touch - 0.12, touch, time) * (1.0 - smoothstep(release, release + 0.12, time))
	var across := Vector3.UP.cross(_mantle_facing)
	var crouch := 0.0
	for i in _wall_hands.size():
		var hand: WallHand = _wall_hands[i]
		var offset := (skeleton.to_global(skeleton.get_bone_global_pose(hand.shoulder).origin) - _mantle_palms[i]) / unit
		var vertical_reach := sqrt(maxf(0.025, pow(hand.arm_length * 0.91, 2) - Vector2(offset.x, offset.z).length_squared()))
		crouch = maxf(crouch, offset.y - minf(0.24, vertical_reach))
	crouch = minf(crouch, 0.92)
	avatar.position.y -= crouch * weight
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	var straighten := smoothstep(0.05, 0.22, phase)
	for key in ["rightUpperLeg", "rightLowerLeg", "rightFoot", "leftUpperLeg", "leftLowerLeg", "leftFoot"]:
		var bone: int = bones[key]
		var neutral := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(neutral, straighten))
	_apply_mantle_knee(phase)
	for i in _wall_hands.size():
		var hand: WallHand = _wall_hands[i]
		var fingers := _mantle_facing * hand.side
		hand.pose = Transform3D(Basis(fingers, Vector3.UP, fingers.cross(Vector3.UP)), _mantle_palms[i])
		var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(hand.shoulder).origin)
		_set_hand_pose(hand, shoulder, _mantle_facing, across, weight)
	return true


func _apply_ledge_jump(phase: float) -> void:
	var takeoff := MotionControls.LEDGE_JUMP_TAKEOFF
	var land := MotionControls.LEDGE_JUMP_LAND
	var crouch := smoothstep(0.0, 0.13, phase) * (1.0 - smoothstep(0.13, takeoff, phase))
	var recovered := MotionControls.LEDGE_JUMP_RECOVERED
	var absorb := smoothstep(land - 0.04, land + 0.07, phase) * (1.0 - smoothstep(land + 0.07, recovered, phase))
	var tuck := smoothstep(takeoff, 0.46, phase) * (1.0 - smoothstep(0.52, land, phase))
	avatar.position.y -= 0.14 * crouch + 0.13 * absorb
	var ground := (get_parent() as Node3D).global_position
	var across := Vector3.UP.cross(_mantle_facing)
	for index in 2:
		var air_ankle := ground + (Vector3.UP * (0.09 + 0.15 * tuck)
			+ across * (0.095 if index == 0 else -0.095) + _mantle_facing * 0.05 * tuck) * unit
		var goal := _ledge_jump_start[index].lerp(air_ankle, smoothstep(takeoff, 0.33, phase))
		goal = goal.lerp(_ledge_jump_landing[index], smoothstep(0.66, land, phase))
		_gait_ankles[index].global_position = goal
		_gait_ankles[index].global_basis = (skeleton.global_basis * skeleton.get_bone_global_rest(_gait_foot_bones[index]).basis).orthonormalized()
		_gait_leg_ik[index].influence = 1.0
		_stance_rotations[index * 2].influence = 1.0
	_bend_mantle_chest((0.55 * crouch + 0.6 * tuck + absorb) * deg_to_rad(17.0))
	var swing := 12.0 * crouch - 25.0 * tuck - 12.0 * absorb
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	for upper_arm: int in [bones.rightUpperArm, bones.leftUpperArm]:
		_rotate_mantle_pose(upper_arm, deg_to_rad(swing))


func _lean_into_mantle(phase: float) -> void:
	var lean := smoothstep(0.53, 0.77, phase) * (1.0 - smoothstep(0.88, 1.0, phase))
	_bend_mantle_chest(deg_to_rad(20.0) * lean)


func _bend_mantle_chest(angle: float) -> void:
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	_rotate_mantle_pose(bones.chest, angle)


func _rotate_mantle_pose(bone: int, angle: float, direction := Vector3.RIGHT) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var axis := skeleton.get_bone_global_pose(parent).basis.orthonormalized().inverse() * direction
	var pose := skeleton.get_bone_pose_rotation(bone)
	skeleton.set_bone_pose_rotation(bone, Quaternion(axis.normalized(), angle) * pose)


func _mantle_foot_crouch(phase: float) -> float:
	var plant := MotionControls.MANTLE_FOOT_PHASE
	var support := smoothstep(plant - 0.08, plant, phase) * (1.0 - smoothstep(0.84, 0.96, phase))
	if support <= 0.0:
		return 0.0
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	var hip := skeleton.to_global(skeleton.get_bone_global_pose(bones.rightUpperLeg).origin)
	var offset := (hip - _mantle_ankle_target) / unit
	var leg := skeleton.get_bone_rest(bones.rightLowerLeg).origin.length() + skeleton.get_bone_rest(bones.rightFoot).origin.length()
	var reach := sqrt(maxf(0.025, pow(leg * 0.94, 2) - Vector2(offset.x, offset.z).length_squared()))
	return clampf(offset.y - reach, 0.0, 0.30) * support


func _apply_mantle_foot(phase: float) -> void:
	var plant := MotionControls.MANTLE_FOOT_PHASE
	var lift := smoothstep(0.16, 0.33, phase)
	var step := smoothstep(0.31, plant, phase)
	var raised := _mantle_foot_start
	raised.y = maxf(raised.y, _mantle_ankle_target.y + unit * 0.12)
	var goal := _mantle_foot_start.lerp(raised, lift).lerp(_mantle_ankle_target, step)
	var weight := smoothstep(0.16, 0.29, phase) * (1.0 - smoothstep(0.84, 0.96, phase))
	# Guide the knee above the lip while the ankle moves over it.
	_right_gait_knee.global_position = _mantle_ankle_target + (Vector3.UP * 0.32 - _mantle_facing * 0.24) * unit
	_gait_ankles[1].global_position = goal
	_gait_ankles[1].global_basis = (skeleton.global_basis * skeleton.get_bone_global_rest(_gait_foot_bones[1]).basis).orthonormalized()
	_gait_leg_ik[1].influence = weight
	_stance_rotations[2].influence = weight
	var back_weight := 1.0 - smoothstep(plant, 0.60, phase)
	_gait_ankles[0].global_transform = _mantle_back_ankle
	_gait_leg_ik[0].influence = back_weight
	_stance_rotations[0].influence = back_weight


func _apply_mantle_knee(phase: float) -> void:
	var plant := MotionControls.MANTLE_KNEE_PHASE
	var weight := smoothstep(0.65, plant, phase) * (1.0 - smoothstep(0.88, 1.0, phase))
	_mantle_knee_weight = weight
	if weight <= 0.0:
		return
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	var thigh: int = bones.rightUpperLeg
	var knee: int = bones.rightLowerLeg
	var foot: int = bones.rightFoot
	var hip := skeleton.to_global(skeleton.get_bone_global_pose(thigh).origin)
	var offset := (_mantle_knee_target - hip) / unit
	var thigh_length := skeleton.get_bone_rest(knee).origin.length()
	var vertical := sqrt(maxf(0.0025, thigh_length * thigh_length - Vector2(offset.x, offset.z).length_squared()))
	# Place the knee by adjusting the height of the hips and aiming the thigh.
	# The shin trails back towards the lip, leaving the ankle off the platform.
	avatar.position.y += clampf(offset.y + vertical, -0.52, 0.22) * weight
	_aim_mantle_bone(thigh, knee, _mantle_knee_target, weight)
	var shin_direction := (-_mantle_facing - Vector3.UP * 0.12).normalized()
	var shin_origin := skeleton.to_global(skeleton.get_bone_global_pose(knee).origin)
	_aim_mantle_bone(knee, foot, shin_origin + shin_direction * unit, weight)
	# Fold the trailing leg as the hips cross the lip, so it cannot hang
	# straight through the platform while the leading knee takes weight.
	var trailing := smoothstep(0.73, 0.83, phase) * (1.0 - smoothstep(0.88, 1.0, phase))
	if trailing > 0.0:
		_aim_mantle_bone(bones.leftUpperLeg, bones.leftLowerLeg, _mantle_left_knee_target, trailing)
		var left_shin := skeleton.to_global(skeleton.get_bone_global_pose(bones.leftLowerLeg).origin)
		_aim_mantle_bone(bones.leftLowerLeg, bones.leftFoot, left_shin + shin_direction * unit, trailing)


func _aim_mantle_bone(bone: int, tip: int, target: Vector3, weight: float) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	var current := (skeleton.get_bone_global_pose(tip).origin - pose.origin).normalized()
	var desired := (skeleton.to_local(target) - pose.origin).normalized()
	if not desired.is_zero_approx() and not current.is_zero_approx():
		var turn := Quaternion.IDENTITY.slerp(Quaternion(current, desired), weight)
		pose.basis = Basis(turn) * pose.basis
		skeleton.set_bone_global_pose(bone, pose)

func update_traversal_pose(grounded: bool, swimming: bool, descending: float, dt: float, surface_y: float, previous_y: float, moving: bool) -> void:
	_swimming_pose = swimming
	_swim_entry_time = _swim_entry_time + dt if swimming else 0.0
	_swim_depth = maxf(0.0, (surface_y - actor.global_position.y) / unit) if swimming else 0.0
	if swimming:
		_fall_time = 0.0
		_falling = false
		_landing_requested = false
		_roll_requested = false
		_fall_peak_y = -INF
		_moving_land_left = 0.0
	elif grounded:
		if _falling:
			var drop := (_fall_peak_y - actor.global_position.y) / unit
			_roll_requested = drop >= 1.8 and motion.has_animation(&"roll_stowed")
			if not _roll_requested:
				if moving:
					_moving_land_left = 0.30
				else:
					_landing_requested = true
		_fall_time = 0.0
		_falling = false
		_fall_peak_y = -INF
	else:
		_fall_peak_y = maxf(_fall_peak_y, previous_y)
		if descending > unit * 0.55:
			_fall_time += dt
			_falling = _fall_time >= 0.11
	if swimming or _falling:
		_staff_overlay_time = -1.0
		_staff_idle_left = 0.0
		_staff_ready = false
		if current_motion == "staff_strike":
			current_motion = ""

func can_swim_in_trial() -> bool:
	return loaded and visible and motion.has_animation(&"swim_stowed")

func swim_entry_depth() -> float:
	var head_rest := skeleton.get_bone_global_rest(_terrain_head).origin
	return ((skeleton.transform * head_rest).y + _avatar_base_y - 0.075) * unit

func traversal_roll_active() -> bool:
	return _roll_requested or (current_motion == "roll_stowed" and motion.is_playing())

func traversal_roll_speed() -> float:
	var phase := motion.current_animation_position / maxf(motion.current_animation_length, 0.001) if current_motion == "roll_stowed" else 0.0
	return 0.7 + 1.3 * sin(PI * clampf(phase, 0.0, 1.0))

func moving_landing_speed(preserve_momentum := false) -> float:
	if preserve_momentum:
		return 1.0
	return lerpf(1.0, 0.72, _moving_land_left / 0.30)

func uses_ground_ik() -> bool:
	return loaded and visible and _gait_leg_ik.size() == 2

func uses_gait_transitions() -> bool:
	return loaded and visible and motion.has_animation(&"idle_stowed")

func _gait_band(clip: String) -> String:
	var base := clip.trim_suffix("_stowed")
	return "walk" if base.begins_with("walk") else base

func clear_gait_tempo() -> void:
	_tempo_pending = ""
	_tempo_override = ""
	_tempo_contact = -1.0

func gait_speed_for_input(requested: float, previous: float, dt: float) -> float:
	var next := "walk" if requested < 1.8 * unit else "jog" if requested < 3.7 * unit else "run"
	var old := "walk" if previous < 1.8 * unit else "jog" if previous < 3.7 * unit else "run"
	if next == old or next == "run" or old == "run" or _gait_band(current_motion) != old:
		if not _tempo_pending.is_empty():
			_tempo_pending = ""
			_tempo_contact = -1.0
		return requested
	if _tempo_pending != next:
		_animation_lod.flush(motion)
		var length := motion.current_animation_length
		if length <= 0.0: return requested
		var phase := fposmod(motion.current_animation_position / length - _gait_contact_phase(current_motion), 1.0)
		var progress := fposmod(phase, 0.5)
		_tempo_pending = next
		_tempo_contact = fposmod(phase - progress + (0.5 if progress > 0.025 else 0.0), 1.0)
		_tempo_wait = (0.5 - progress) * length / maxf(motion.speed_scale, 0.45) if progress > 0.025 else 0.0
	_tempo_wait -= dt
	if _tempo_wait > 0.0: return previous
	_tempo_pending = ""
	_tempo_override = next
	return requested

func try_commit_gait_stop(velocity: Vector3) -> float:
	if _gait_braking or _gait_ankles.size() != 2 or velocity.is_zero_approx(): return -1.0
	var contact := _gait_contact_phase(current_motion)
	if contact < 0.0: return -1.0
	_animation_lod.flush(motion)
	var length := motion.current_animation_length
	if length <= 0.0: return -1.0
	var phase := fposmod(motion.current_animation_position / length - contact, 1.0)
	var progress := fposmod(phase, 0.5)
	# The first pose of each half-cycle has the incoming foot low and
	# ahead. Later support poses have already passed that placement.
	if progress > 0.045: return -1.0
	var side := 0 if phase < 0.5 else 1
	var front := skeleton.to_global(skeleton.get_bone_global_pose(_gait_foot_bones[side]).origin)
	var ground := _gait_ground(front)
	if ground.is_empty() or front.y - ground.position.y > unit * 0.135: return -1.0
	var direction := velocity.normalized()
	var distance := (front - actor.global_position).dot(direction)
	if distance < 0.025 * unit: return -1.0
	var duration := maxf(0.22, 2.0 * distance / velocity.length())
	if duration > 0.58: return -1.0
	set_gait_braking(true, direction * distance, duration, side)
	if _gait_stop_elapsed >= 0.0:
		return distance
	set_gait_braking(false)
	return -1.0

func wait_for_gait_stop_contact(waiting: bool) -> bool:
	_gait_waiting_contact = waiting and _gait_contact_phase(current_motion) >= 0.0
	return _gait_waiting_contact

func set_gait_braking(braking: bool, travel := Vector3.ZERO, duration := 0.30,
		committed_side := -1, follow_through := false) -> void:
	if braking:
		_gait_waiting_contact = false
	if braking == _gait_braking: return
	_gait_braking = braking
	if braking:
		_mixamo_stop_gait = _mixamo_next_stop_gait
		_mixamo_stop_flat = false
	if not braking:
		_gait_stop_elapsed = -1.0
		for ik in _gait_leg_ik: ik.influence = 0.0
		return
	_clear_tempo_plant()
	var clip := current_motion.trim_suffix("_stowed")
	if _gait_ankles.size() != 2 or travel.is_zero_approx() or (current_motion != MIXAMO_START and clip not in ["walk", "walk_adventure", "jog", "run"]): return
	_animation_lod.flush(motion)
	_gait_foot_start.clear()
	_gait_stop_bases.clear()
	_gait_stop_stance.clear()
	var use_live_pose: bool = (follow_through and _gait_rendered_frame >= Engine.get_physics_frames() - 2
		and actor.global_position.distance_to(_gait_rendered_origin) <= unit * 0.16)
	for side in 2:
		var pose := _gait_rendered_feet[side] if use_live_pose else skeleton.global_transform * skeleton.get_bone_global_pose(_gait_foot_bones[side])
		_gait_foot_start.append(pose.origin)
		_gait_stop_bases.append(pose.basis.orthonormalized())
	var difference := _gait_foot_start[0] - _gait_foot_start[1]
	_gait_support = 0 if difference.y < -0.025 * unit or (absf(difference.y) <= 0.025 * unit and difference.dot(travel) >= 0.0) else 1
	if committed_side >= 0:
		_gait_support = committed_side
	elif use_live_pose and maxf(_terrain_plant_weight.x, _terrain_plant_weight.y) >= 0.6:
		_gait_support = 0 if _terrain_plant_weight.x >= _terrain_plant_weight.y else 1
	if follow_through and committed_side < 0 and _plan_stop_stance(travel):
		_mixamo_stop_flat = true
		var side := 1 - _gait_support
		var path := _gait_stop_stance[side].origin - _gait_foot_start[side]
		var length := path.length()
		_gait_stop_duration = maxf(duration, 0.19 + smoothstep(unit * 0.18, unit * 0.73, length) * 0.19)
		_gait_swing_stop_speed = clampf(_gait_rendered_velocity[side].dot(path) * _gait_stop_duration
			/ maxf(length * length, 0.001), 0.0, 1.65) if use_live_pose else 0.0
		_gait_stop_elapsed = 0.0
		return
	var swing := 1 - _gait_support
	var rest := skeleton.get_bone_global_rest(_gait_foot_bones[swing]).origin
	var stance := global_basis.orthonormalized() * Vector3(rest.x, 0.0, rest.z) * unit
	var target := actor.global_position + travel + stance
	if committed_side >= 0:
		var direction := travel.normalized()
		var anchor := _gait_foot_start[_gait_support]
		target += direction * (anchor - target).dot(direction)
	elif follow_through:
		# Place the moving foot close to its live pose before blending to idle.
		# A short stop must not send it backwards or invent another long stride.
		var direction := travel.normalized()
		var ankle := _gait_foot_start[swing]
		var planned := foot_landing[swing]
		if planned.is_finite() and planned.distance_to(ankle) < unit * 0.34 and (planned - ankle).dot(direction) >= 0.0:
			target = planned
		var along := (target - ankle).dot(direction)
		target += direction * (clampf(along, 0.0, 0.32 * unit) - along)
	var support_ground := _gait_ground(_gait_foot_start[_gait_support])
	var landing_ground := _gait_ground(target)
	if support_ground.is_empty() or landing_ground.is_empty(): return
	_mixamo_stop_flat = (actor.get_floor_normal().y >= 0.98 and support_ground.normal.y >= 0.98
		and landing_ground.normal.y >= 0.98 and not support_ground.has("tread") and not landing_ground.has("tread")
		and absf(support_ground.position.y - landing_ground.position.y) <= 0.045 * unit)
	_gait_stop_support_height = support_ground.position.y + unit * 0.09
	if not follow_through:
		_gait_foot_start[_gait_support].y = _gait_stop_support_height
	_gait_landing = landing_ground.position + Vector3.UP * unit * 0.09
	_gait_stop_duration = duration
	_gait_stop_committed = committed_side >= 0
	_gait_stop_follow_through = follow_through
	_gait_stop_elapsed = 0.0

func _plan_stop_stance(travel: Vector3) -> bool:
	if (not animation_profile.is_empty() or not actor.is_on_floor()
		or actor.get_floor_normal().y < 0.98 or absf(_low_step_offset) > unit * 0.025):
		return false
	var idle := _staff_motion_variant(_idle_base_motion())
	if not motion.has_animation(idle):
		return false
	if not _idle_stop_poses.has(idle):
		var clip := motion.get_animation(idle)
		var poses: Array[Transform3D] = []
		for bone in _gait_foot_bones:
			poses.append(_sample_gait_bone(clip, bone, 0.0))
		_idle_stop_poses[idle] = poses
	var floor := _gait_ground(actor.global_position)
	if floor.is_empty() or floor.has("tread"):
		return false
	var anchor := _gait_ground(_gait_foot_start[_gait_support])
	if anchor.is_empty() or anchor.has("tread") or absf(anchor.position.y - floor.position.y) > 0.045 * unit:
		return false
	var predicted := actor.global_position + travel
	var bones_to_world := skeleton.global_transform
	var poses: Array[Transform3D] = []
	for side in 2:
		var authored: Transform3D = _idle_stop_poses[idle][side]
		var goal := bones_to_world * authored
		goal.origin += predicted - actor.global_position
		goal.origin.y -= (avatar.position.y - _avatar_base_y) * unit
		var hit := _gait_ground(goal.origin)
		if hit.is_empty() or hit.has("tread") or hit.normal.y < 0.98 or absf(hit.position.y - floor.position.y) > 0.045 * unit:
			return false
		goal.origin.y += hit.position.y - floor.position.y
		goal.basis = goal.basis.orthonormalized()
		poses.append(goal)
		if side == _gait_support:
			_gait_stop_support_height = goal.origin.y + anchor.position.y - hit.position.y
	_gait_stop_stance.assign(poses)
	return true


func _gait_ground(at: Vector3) -> Dictionary:
	var excluded: Array[RID] = []
	if actor is CollisionObject3D:
		excluded.append(actor.get_rid())
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * unit * 0.4, at - Vector3.UP * unit * 0.6, 1, excluded)
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(ray)
	var stair := hit.get("collider") as StairFlight
	if stair != null:
		var tread := stair.tread_surface_at(hit.position)
		if tread.is_finite() and tread.y <= ray.from.y and tread.y >= ray.to.y:
			hit.position = tread
			hit.normal = stair.global_basis.y.normalized()
			hit.tread = true
	return hit

func sample_stance_support(standing: bool) -> void:
	_stance_support.clear()
	_stance_foot_basis.clear()
	_stance_toe_basis.clear()
	_stance_toe_only.clear()
	_stance_surface_weight = 0.0
	if not standing or not uses_ground_ik() or not current_motion.begins_with("idle"):
		return
	if _gait_stop_elapsed >= 0.0 or _tempo_plant_left > 0.0:
		return
	for side in 2:
		var foot_pose := skeleton.global_transform * skeleton.get_bone_global_pose(_gait_foot_bones[side])
		var toe_pose := skeleton.global_transform * skeleton.get_bone_global_pose(_stance_toe_bones[side])
		var ankle := foot_pose.origin
		var forward := global_basis.z.normalized()
		var heel := _gait_ground(ankle - forward * unit * 0.035)
		var toe := _gait_ground(toe_pose.origin)
		if toe.is_empty() or toe.normal.y < 0.7:
			_stance_support.clear()
			return
		var toe_height: float = toe.position.y
		var toe_only: bool = heel.is_empty() or toe_height - heel.position.y > unit * 0.055
		var normal: Vector3 = toe.normal
		if not toe_only:
			normal = (normal + heel.normal).normalized()
		var tilt := Quaternion(Vector3.UP, normal)
		_stance_surface_weight = maxf(_stance_surface_weight, smoothstep(0.05, 0.15, tilt.get_angle()))
		var surface := Quaternion.IDENTITY.slerp(tilt, minf(1.0, deg_to_rad(18.0) / maxf(tilt.get_angle(), 0.001)))
		var lift := Quaternion(global_basis.x.normalized(), deg_to_rad(16.0)) if toe_only else Quaternion.IDENTITY
		var foot_basis := Basis(surface * lift) * foot_pose.basis.orthonormalized()
		var toe_basis := Basis(surface) * toe_pose.basis.orthonormalized()
		var contact_height := toe_height if heel.is_empty() else maxf(toe_height, float(heel.position.y))
		var toe_contact := Vector3(toe_pose.origin.x, contact_height + unit * 0.045, toe_pose.origin.z)
		var toe_offset := skeleton.get_bone_rest(_stance_toe_bones[side]).origin
		var target := toe_contact - foot_basis * toe_offset * unit
		if absf(contact_height - actor.global_position.y) > unit * 0.26:
			_stance_support.clear()
			return
		_stance_support.append(target)
		_stance_foot_basis.append(foot_basis)
		_stance_toe_basis.append(toe_basis)
		_stance_toe_only.append(toe_only)

func _apply_stance_support(dt: float) -> void:
	var owns_feet := current_motion.begins_with("idle") and _gait_stop_elapsed < 0.0 and _tempo_plant_left <= 0.0
	var has_support: bool = owns_feet and _stance_support.size() == 2 and visible and actor.is_on_floor()
	var amount := 0.0
	var pelvis_goal := 0.0
	if has_support:
		var left := _stance_support[0].y
		var right := _stance_support[1].y
		var height_gap := absf(left - right) / unit
		amount = maxf(smoothstep(0.03, 0.07, height_gap), _stance_surface_weight)
		if _stance_toe_only.has(true):
			amount = 1.0
		var low_ground := (minf(left, right) - actor.global_position.y) / unit - 0.09
		# The lower leg limits how high the hips can sit without stretching.
		pelvis_goal = clampf(low_ground - height_gap * 0.18, -0.23, 0.0) * amount
	_stance_pelvis_offset = move_toward(_stance_pelvis_offset, pelvis_goal, dt * 0.8)
	avatar.position.y = _avatar_base_y + _stance_pelvis_offset
	if not owns_feet:
		if _stance_weight > 0.0:
			for ik in _gait_leg_ik: ik.influence = 0.0
			for modifier in _stance_rotations: modifier.influence = 0.0
			_stance_weight = 0.0
		return
	if amount > 0.0:
		for side in 2:
			_gait_ankles[side].global_position = _stance_support[side]
			_gait_ankles[side].global_basis = _stance_foot_basis[side]
			_stance_toes[side].global_basis = _stance_toe_basis[side]
	_stance_weight = move_toward(_stance_weight, amount, dt * 7.0)
	for ik in _gait_leg_ik: ik.influence = _stance_weight
	for modifier in _stance_rotations: modifier.influence = _stance_weight

func terrain_stride_for(travel: Vector3, floor_normal: Vector3) -> float:
	var grade := absf(floor_normal.dot(travel.normalized()))
	return lerpf(1.0, 0.82, smoothstep(0.055, 0.35, grade))

func _terrain_stride_ankle(ankle: Vector3) -> Vector3:
	var along := (ankle - actor.global_position).dot(_terrain_travel)
	return ankle - _terrain_travel * along * (1.0 - _terrain_stride)

func _terrain_support(at: Vector3, direction: Vector3, allow_fallback: bool, debug_side := -1, next := false) -> Dictionary:
	var hit := _gait_ground(at)
	if not hit.is_empty() and hit.normal.y >= 0.70:
		_record_step_probe(at, hit, debug_side, next, false)
		return hit
	if allow_fallback:
		var toward_actor := actor.global_position - at
		toward_actor.y = 0.0
		for offset in [toward_actor.limit_length(unit * 0.14), -direction * unit * 0.18]:
			hit = _gait_ground(at + offset)
			if not hit.is_empty() and hit.normal.y >= 0.70:
				_record_step_probe(at, hit, debug_side, next, true)
				return hit
	_record_step_probe(at, {}, debug_side, next, false)
	return {}

func _record_step_probe(at: Vector3, hit: Dictionary, side: int, next: bool, fallback: bool) -> void:
	if side < 0 or not is_instance_valid(_step_debug_view) or not _step_debug_view.visible: return
	_step_debug_samples.append({"from": at, "to": hit.get("position", at - Vector3.UP * unit * 0.20),
		"side": side, "next": next, "status": "промах" if hit.is_empty() else "запасная" if fallback else "опора"})

func _touchdown_pose(side: int) -> Vector3:
	if not _touchdown_poses.has(current_motion):
		var animation := motion.get_animation(current_motion)
		var poses: Array[Vector3] = []
		for leg in 2:
			var time := _gait_contact_phase(current_motion, leg) * animation.length
			poses.append(_sample_gait_bone(animation, _gait_foot_bones[leg], time).origin)
		_touchdown_poses[current_motion] = poses
	return _touchdown_poses[current_motion][side]


func _sample_gait_bone(animation: Animation, bone: int, time: float) -> Transform3D:
	var prefix := str(motion.get_node(motion.root_node).get_path_to(skeleton)) + ":"
	var pose := Transform3D.IDENTITY
	while bone >= 0:
		var path := NodePath(prefix + str(skeleton.get_bone_name(bone)))
		var local := skeleton.get_bone_rest(bone)
		var rotation := animation.find_track(path, Animation.TYPE_ROTATION_3D)
		var position_track := animation.find_track(path, Animation.TYPE_POSITION_3D)
		if rotation >= 0 and animation.track_is_enabled(rotation):
			local.basis = Basis(animation.rotation_track_interpolate(rotation, time)).scaled(local.basis.get_scale())
		if position_track >= 0 and animation.track_is_enabled(position_track):
			local.origin = animation.position_track_interpolate(position_track, time)
		pose = local * pose
		bone = skeleton.get_bone_parent(bone)
	return pose


func _plan_stair_contact(side: int, ankle: Vector3, travel: Vector3, time_left: float,
		fallback: Dictionary) -> void:
	var heading := travel.normalized()
	var advance := (travel * time_left).limit_length(unit * 0.48)
	var authored := skeleton.to_global(_touchdown_pose(side)) - global_position
	var facing := global_basis.z.normalized()
	var turn := facing.signed_angle_to(heading, Vector3.UP)
	var future := _terrain_stride_ankle(global_position + authored.rotated(Vector3.UP, turn)) + advance
	future.y = ankle.y
	var next := _gait_ground(future)
	if not next.get("tread", false):
		next = fallback
	if next.get("tread", false):
		var candidate: Vector3 = next.position
		var height_error := candidate.y - actor.global_position.y
		if absf(height_error) <= unit * 0.26 and candidate.distance_to(ankle) < unit * 0.64 and (candidate - ankle).dot(heading) > -unit * 0.09:
			foot_landing[side] = candidate + Vector3.UP * unit * 0.09
			_record_step_probe(future, next, side, true, false)

func sample_terrain_step(travel: Vector3, floor_normal: Vector3, dt: float, stepping: bool) -> void:
	_step_debug_samples.clear()
	_terrain_step_goal = Vector2.ZERO
	_terrain_step_has_support = Vector2.ZERO
	_terrain_step_contact = Vector2.ZERO
	_terrain_plant_weight = Vector2.ZERO
	_terrain_shift_goal = [Vector3.ZERO, Vector3.ZERO]
	_terrain_head_goal = 0.0
	_terrain_stride = 1.0
	_terrain_travel_speed = 0.0
	_terrain_exit_time = maxf(0.0, _terrain_exit_time - dt)
	var gait := _gait_band(current_motion)
	if gait not in ["walk", "jog", "run"] or travel.is_zero_approx() or _gait_stop_elapsed >= 0.0 or _gait_waiting_contact:
		_terrain_plant.fill(Vector3.INF)
		foot_landing.fill(Vector3.INF)
		return
	var direction := travel.normalized()
	if floor_normal.y < 0.70:
		_terrain_plant.fill(Vector3.INF)
		foot_landing.fill(Vector3.INF)
		return
	if direction.dot(_terrain_travel) < 0.65:
		foot_landing.fill(Vector3.INF)
		_terrain_plant.fill(Vector3.INF)
	_terrain_travel = direction
	_terrain_travel_speed = travel.length()
	_terrain_stride = terrain_stride_for(travel, floor_normal)
	_terrain_head_goal = clampf(floor_normal.dot(direction) * 0.60, -0.17, 0.17)
	var length := motion.current_animation_length
	if length <= 0.0: return
	var phase := motion.current_animation_position / length
	var ankles: Array[Vector3] = []
	var supports: Array[Dictionary] = []
	var uneven := floor_normal.y < 0.998 or stepping
	var on_terrain := not stepping
	for side in 2:
		var ankle := skeleton.to_global(skeleton.get_bone_global_pose(_gait_foot_bones[side]).origin)
		ankle.y -= _terrain_pelvis_offset * unit
		ankle = _terrain_stride_ankle(ankle)
		ankles.append(ankle)
		var support := _terrain_support(ankle, direction, uneven or _terrain_exit_time > 0.0, side)
		supports.append(support)
		on_terrain = on_terrain and support.get("collider") is Terrain3D
	if not uneven and not supports[0].is_empty() and not supports[1].is_empty():
		uneven = absf(supports[0].position.y - supports[1].position.y) > unit * 0.03
	if uneven:
		_terrain_exit_time = 0.18
	var adjusts_feet := uneven or _terrain_exit_time > 0.0
	for side in 2:
		var foot_phase := fposmod(phase - _gait_contact_phase(current_motion, side), 1.0)
		var stance_end := _gait_stance_length(current_motion, side)
		var ankle := ankles[side]
		var under := supports[side]
		var landing := foot_landing[side]
		if foot_phase >= stance_end:
			_terrain_plant[side] = Vector3.INF
		elif foot_phase < 0.12 and not _terrain_plant[side].is_finite():
			if landing.is_finite() and landing.distance_to(ankle) <= unit * 0.23:
				_terrain_plant[side] = landing
				if under.get("tread", false) and absf(float(under.position.y) + unit * 0.09 - landing.y) <= unit * 0.01:
					# Refine the horizontal target using the arrival on the same tread.
					_terrain_plant[side] = under.position + Vector3.UP * unit * 0.09
				_terrain_plant_normal[side] = Vector3.UP
			elif on_terrain and not under.is_empty():
				var contact_point: Vector3 = under.position
				if absf(ankle.y - contact_point.y - unit * 0.09) <= unit * 0.13:
					_terrain_plant[side] = contact_point + Vector3.UP * unit * 0.09
					_terrain_plant_normal[side] = under.normal
		if foot_phase >= 0.12 and foot_phase < stance_end:
			foot_landing[side] = Vector3.INF
		if _terrain_plant[side].is_finite():
			var discrepancy: Vector3 = _terrain_plant[side] - ankle
			var stretch := Vector2(discrepancy.x, discrepancy.z).length() / unit
			# Keep the plant through the authored contact. The applied offset decays
			# into swing instead of pulling the foot off the tread early.
			var envelope := smoothstep(0.0, 0.05, foot_phase)
			_terrain_plant_weight[side] = envelope * (1.0 - smoothstep(0.18, 0.34, stretch))
		var lookahead := clampf(travel.length() * 0.15, unit * 0.14, unit * 0.35)
		var next_support := {}
		var swing := 0.0
		if foot_phase > stance_end and (adjusts_feet or (is_instance_valid(_step_debug_view) and _step_debug_view.visible)):
			swing = inverse_lerp(stance_end, 1.0, foot_phase)
			next_support = _terrain_support(ankle + direction * lookahead, direction, adjusts_feet, side, true)
			if not landing.is_finite() and swing >= 0.12 and (stepping or under.get("collider") is StairFlight or next_support.get("collider") is StairFlight):
				var time_left := (1.0 - foot_phase) * length / maxf(motion.speed_scale, 0.45)
				_plan_stair_contact(side, ankle, travel, time_left, next_support)
				landing = foot_landing[side]
		if not adjusts_feet: continue
		# At a crest the foot can be over the edge while its predicted
		# landing is already on top. Use that hit near touchdown.
		if under.is_empty() and swing >= 0.55 and not next_support.is_empty():
			under = next_support
		if under.is_empty(): continue
		_terrain_step_has_support[side] = 1.0
		var support_position: Vector3 = under.position
		_terrain_shift_goal[side] = Vector3(support_position.x - ankle.x, 0.0, support_position.z - ankle.z)
		var support_offset := float(under.position.y) + unit * 0.09 - ankle.y
		var contact := 1.0 - smoothstep(stance_end - 0.08, stance_end, foot_phase)
		var lift := lerpf(maxf(0.0, support_offset), support_offset, contact)
		if foot_phase > stance_end:
			contact = smoothstep(0.78, 1.0, swing)
			lift = lerpf(maxf(0.0, support_offset), support_offset, contact)
			if not next_support.is_empty() and next_support.normal.y >= 0.70:
				var rise := maxf(0.0, float(next_support.position.y - under.position.y))
				lift += rise * sin(PI * swing)
			if landing.is_finite():
				var approach := smoothstep(0.40, 0.94, swing)
				var gap := landing - ankle
				var shift := Vector3(gap.x, 0.0, gap.z).limit_length(unit * 0.11)
				_terrain_shift_goal[side] = _terrain_shift_goal[side].lerp(shift, approach)
				lift = lerpf(lift, gap.y, approach)
		elif _terrain_plant[side].is_finite() and (not on_terrain or landing.is_finite()):
			lift = lerpf(lift, float(_terrain_plant[side].y - ankle.y), _terrain_plant_weight[side])
		_terrain_step_goal[side] = clampf(lift, -unit * 0.12, unit * 0.16)
		_terrain_step_normals[side] = under.normal
		_terrain_step_contact[side] = contact

func _apply_terrain_step(dt: float) -> void:
	var gait := _gait_band(current_motion)
	var smoothing := 1.0 - exp(-18.0 * dt)
	_terrain_head_pitch = lerpf(_terrain_head_pitch, _terrain_head_goal, smoothing)
	if absf(_terrain_head_pitch) > 0.001:
		var head_parent := skeleton.get_bone_parent(_terrain_head)
		var parent_basis := skeleton.get_bone_global_pose(head_parent).basis.orthonormalized()
		var axis := parent_basis.inverse() * Vector3.RIGHT
		var head_rotation := skeleton.get_bone_pose_rotation(_terrain_head)
		skeleton.set_bone_pose_rotation(_terrain_head, Quaternion(axis.normalized(), _terrain_head_pitch) * head_rotation)
	if gait not in ["walk", "jog", "run"] or _gait_stop_elapsed >= 0.0 or _tempo_plant_left > 0.0 or _gait_waiting_contact:
		_terrain_shift = [Vector3.ZERO, Vector3.ZERO]
		_terrain_plant_shift.fill(Vector3.ZERO)
		_terrain_step_weight = Vector2.ZERO
		_terrain_pelvis_offset = move_toward(_terrain_pelvis_offset, 0.0, 0.75 * dt)
		avatar.position.y += _terrain_pelvis_offset
		_terrain_step_offset = Vector2.ZERO
		if _gait_stop_elapsed < 0.0 and _tempo_plant_left <= 0.0 and _stance_weight <= 0.0:
			for ik in _gait_leg_ik: ik.influence = 0.0
		if _stance_weight <= 0.0:
			for modifier in _stance_rotations: modifier.influence = 0.0
		return
	_terrain_step_offset = _terrain_step_offset.lerp(_terrain_step_goal, 1.0 - exp(-22.0 * dt))
	var pelvis_goal := clampf(minf(_terrain_step_goal.x, _terrain_step_goal.y) / unit * 0.8, -0.075, 0.0)
	_terrain_pelvis_offset = move_toward(_terrain_pelvis_offset, pelvis_goal, 0.75 * dt)
	avatar.position.y += _terrain_pelvis_offset
	var has_plant := (not _terrain_plant_weight.is_zero_approx()
		or not _terrain_plant_shift[0].is_zero_approx() or not _terrain_plant_shift[1].is_zero_approx())
	if _terrain_step_offset.length() < unit * 0.0005 and _terrain_step_contact.is_zero_approx() and not has_plant and is_equal_approx(_terrain_stride, 1.0) and _terrain_shift[0].length_squared() + _terrain_shift[1].length_squared() < 0.00001:
		_terrain_step_offset = Vector2.ZERO
		_terrain_step_weight = Vector2.ZERO
		for ik in _gait_leg_ik: ik.influence = 0.0
		for modifier in _stance_rotations: modifier.influence = 0.0
		return
	for side in 2:
		_terrain_shift[side] = _terrain_shift[side].lerp(_terrain_shift_goal[side], smoothing)
		_terrain_step_weight[side] = move_toward(_terrain_step_weight[side], _terrain_step_has_support[side], dt * 8.0)
		var foot := skeleton.global_transform * skeleton.get_bone_global_pose(_gait_foot_bones[side])
		var target := _terrain_stride_ankle(foot.origin) + _terrain_shift[side]
		target.y += _terrain_step_offset[side] - _terrain_pelvis_offset * unit
		var plant_weight := _terrain_plant_weight[side]
		var shift_goal := Vector3.ZERO
		if plant_weight > 0.0:
			var plant_delta: Vector3 = _terrain_plant[side] - target
			plant_delta.y = 0.0
			shift_goal = plant_delta.limit_length(unit * 0.19) * plant_weight
		# Keep the correction continuous when a tread or clip transition drops contact.
		var plant_rate := lerpf(unit * 0.9, maxf(unit * 0.9, _terrain_travel_speed * 0.95), plant_weight)
		_terrain_plant_shift[side] = _terrain_plant_shift[side].move_toward(shift_goal, dt * plant_rate)
		target += _terrain_plant_shift[side]
		_gait_ankles[side].global_position = target
		var active_plant := smoothstep(0.0, unit * 0.012, _terrain_plant_shift[side].length())
		_gait_leg_ik[side].influence = maxf(_terrain_step_weight[side] * smoothstep(0.0, unit * 0.012, target.distance_to(foot.origin)), active_plant)
		var normal: Vector3 = _terrain_step_normals[side].slerp(_terrain_plant_normal[side], plant_weight)
		var tilt := Quaternion(Vector3.UP, normal)
		var local_rotation := Quaternion.IDENTITY.slerp(tilt, minf(1.0, deg_to_rad(18.0) / maxf(tilt.get_angle(), 0.001)))
		_gait_ankles[side].global_basis = Basis(local_rotation) * foot.basis.orthonormalized()
		_stance_rotations[side * 2].influence = maxf(_terrain_step_contact[side] * _terrain_step_weight[side], plant_weight)

func set_jog_turn_input(wish: Vector3, responsive := false) -> void:
	_responsive_jog_turn = responsive
	_mixamo_wish = wish.normalized() if responsive or _custom_start else Vector3.ZERO
	if not wish.is_zero_approx():
		var pace := wish.length() / unit
		_mixamo_next_stop_gait = "walk" if pace < 1.8 else "jog" if pace < 3.7 else "run"
	var pace := wish.length() / unit
	_jog_turn_input = wish.normalized() if pace >= 1.8 and pace < 3.7 else Vector3.ZERO

func configure_mixamo_start_review(enabled: bool) -> bool:
	if MiraSlots.settings(_mira_slots, "start").get("mode") == "off":
		return false
	if enabled and motion.has_animation(&"idle_stowed") and not motion.has_animation(MIXAMO_START):
		var library := load(MIXAMO_REVIEW) as AnimationLibrary
		if library != null and library.has_animation(MIXAMO_START):
			motion.get_animation_library(&"").add_animation(MIXAMO_START, library.get_animation(MIXAMO_START))
	_mixamo_start_enabled = enabled and motion.has_animation(MIXAMO_START)
	return _mixamo_start_enabled

func _mixamo_start_choice(next: String, turn: float, dt: float) -> String:
	if _custom_start:
		if (not _mixamo_start_enabled or _mixamo_wish.is_zero_approx() or not next.ends_with("_stowed")
			or not actor.is_on_floor() or actor.get_floor_normal().y < 0.99 or _gait_stop_elapsed >= 0.0):
			return next
		var gait := _gait_band(next)
		if current_motion == MIXAMO_START:
			_start_remaining -= dt
			return MIXAMO_START if motion.is_playing() and _start_remaining > 0.0 and _mixamo_direction.dot(_mixamo_wish) > 0.84 else next
		if current_motion.begins_with("idle") and gait in ["walk", "jog", "run"]:
			_mixamo_direction = _mixamo_wish
			_start_remaining = 0.32
			return MIXAMO_START
		return next
	if not _mixamo_start_enabled or _mixamo_wish.is_zero_approx() or not next.ends_with("_stowed"):
		return next
	if _gait_band(next) != "walk" or not _jog_turn_input.is_zero_approx() or not actor.is_on_floor() or actor.get_floor_normal().y < 0.99:
		return next
	if current_motion == MIXAMO_START:
		if _mixamo_direction.dot(_mixamo_wish) > 0.84 and motion.is_playing():
			return MIXAMO_START
		return next
	if (current_motion.begins_with("idle") and _gait_stop_elapsed < 0.0 and absf(turn) > deg_to_rad(65.0)
		and _gait_rendered_frame >= Engine.get_physics_frames() - 2
		and actor.global_position.distance_to(_gait_rendered_origin) < unit * 0.16):
		_mixamo_direction = _mixamo_wish
		_mixamo_toes.assign(_mixamo_rendered_toes)
		var right := Vector3.UP.cross(_mixamo_direction)
		_mixamo_landing = actor.global_position + (_mixamo_direction * 0.63 + right * 0.09) * unit
		_mixamo_landing.y = _mixamo_toes[1].y
		return MIXAMO_START
	return next

func _apply_mixamo_start_support(dt: float) -> void:
	if _custom_start:
		return
	if current_motion != MIXAMO_START:
		if _mixamo_exit_time > 0.0 and _gait_stop_elapsed < 0.0 and _gait_band(current_motion) == "walk" and actor.is_on_floor():
			var weight := smoothstep(0.0, MIXAMO_EXIT_BLEND, _mixamo_exit_time)
			_mixamo_exit_time = maxf(0.0, _mixamo_exit_time - dt)
			var elapsed := MIXAMO_EXIT_BLEND - _mixamo_exit_time
			for side in 2:
				var ankle := _gait_ankles[side]
				var foot_rotation := _stance_rotations[side * 2]
				# Layer the outgoing pose over the new gait's ground correction.
				# Its planted foot must still have the same target when this blend ends.
				var position_weight := lerpf(_gait_leg_ik[side].influence, 1.0, weight)
				var rotation_weight := lerpf(foot_rotation.influence, 1.0, weight)
				var from := _mixamo_exit_feet[side]
				from.origin += (_mixamo_exit_velocity[side] * elapsed * 0.65).limit_length(unit * 0.09)
				ankle.global_position = ankle.global_position.lerp(from.origin, weight / maxf(position_weight, 0.00001))
				ankle.global_basis = ankle.global_basis.orthonormalized().slerp(from.basis.orthonormalized(),
					weight / maxf(rotation_weight, 0.00001))
				_gait_leg_ik[side].influence = position_weight
				foot_rotation.influence = rotation_weight
		else:
			_mixamo_exit_time = 0.0
		return
	var elapsed := motion.current_animation_position
	var phase := elapsed / motion.current_animation_length
	for side in 2:
		var ankle := skeleton.global_transform * skeleton.get_bone_global_pose(_gait_foot_bones[side])
		var toe := skeleton.to_global(skeleton.get_bone_global_pose(_stance_toe_bones[side]).origin)
		var target := _mixamo_toes[side]
		var weight := 1.0 - smoothstep(0.72, 0.98, phase) if side == 0 else 1.0
		if side == 1:
			var swing := inverse_lerp(0.06, 0.94, clampf(phase, 0.06, 0.94))
			target = target.lerp(_mixamo_landing, smoothstep(0.0, 1.0, swing))
			# Keep the released toe above the floor until the new plant.
			target.y += maxf(0.0, sin(PI * swing)) * unit * 0.11
		var delta := (target - toe).limit_length(unit * 0.58)
		_gait_ankles[side].global_position = ankle.origin + delta
		_gait_ankles[side].global_basis = ankle.basis.orthonormalized()
		_gait_leg_ik[side].influence = weight
		_stance_rotations[side * 2].influence = weight


func _face_jog_reversal(dt: float) -> float:
	if (
		_jog_turn_input.is_zero_approx() or _gait_band(current_motion) != "jog" or not actor.is_on_floor()
		or _swimming_pose or _cable_weight > 0.0 or staff_action_active()
	):
		_jog_reverse_direction = 0.0
		_jog_reverse_rate = 0.0
		return 0.0
	var target := ActorFacing.local_yaw(self, _jog_turn_input)
	var error := angle_difference(rotation.y, target)
	if _jog_reverse_direction == 0.0:
		if absf(error) < deg_to_rad(135.0):
			return 0.0
		# An exact reversal has two equivalent arcs. Use the current support
		# to choose once instead of letting floating-point yaw choose each frame.
		_jog_reverse_direction = signf(error)
		if absf(error) > deg_to_rad(175.0):
			_jog_reverse_direction = -1.0 if _jog_support_side() == 1 else 1.0
	var remaining := fposmod(error * _jog_reverse_direction, TAU) if absf(error) > deg_to_rad(175.0) else error * _jog_reverse_direction
	if remaining <= deg_to_rad(0.5):
		_jog_reverse_direction = 0.0
		_jog_reverse_rate = 0.0
		return 0.0
	var acceleration := TAU * (11.0 if _responsive_jog_turn else 4.0)
	var max_rate := deg_to_rad(840.0 if _responsive_jog_turn else 420.0)
	var rate_goal := minf(max_rate, sqrt(2.0 * acceleration * remaining))
	_jog_reverse_rate = move_toward(_jog_reverse_rate, rate_goal, acceleration * dt)
	var turn := _jog_reverse_direction * remaining
	_sample_jog_turn(turn)
	rotation.y += _jog_reverse_direction * minf(remaining, _jog_reverse_rate * dt)
	# Lean follows the speed of the body, not the full angle still to travel.
	return _jog_reverse_direction * minf(remaining, _jog_reverse_rate * 0.10)


func _jog_support_side() -> int:
	if (
		_gait_leg_ik.size() != 2 or _gait_band(current_motion) != "jog" or not actor.is_on_floor()
		or _gait_stop_elapsed >= 0.0 or _gait_waiting_contact or _tempo_plant_left > 0.0
		or _swimming_pose or _cable_weight > 0.0 or staff_action_active()
	):
		return -1
	var length := motion.current_animation_length
	if length <= 0.0:
		return -1
	var phase := fposmod(motion.current_animation_position / length - _gait_contact_phase(current_motion), 1.0)
	var side := int(phase >= 0.5)
	return side if phase - side * 0.5 < 0.25 else -1


func _sample_jog_turn(turn: float) -> void:
	var side := _jog_support_side()
	if side != _jog_turn_side:
		_jog_turn_side = -1
	if side >= 0 and _jog_turn_side < 0 and absf(turn) >= deg_to_rad(9.0):
		_jog_turn_side = side
		# Capture before yaw and undo this frame's inherited actor translation.
		_jog_turn_foot = skeleton.global_transform * skeleton.get_bone_global_pose(_gait_foot_bones[side])
		if _jog_has_last_origin:
			_jog_turn_foot.origin -= global_position - _jog_last_origin
		if _terrain_exit_time > 0.0:
			var support := _gait_ground(_jog_turn_foot.origin)
			if support.is_empty() or support.normal.y < 0.70:
				_jog_turn_side = -1
			else:
				_jog_turn_foot.origin.y = support.position.y + unit * 0.09
				var tilt := Quaternion(Vector3.UP, support.normal)
				var weight := minf(1.0, deg_to_rad(18.0) / maxf(tilt.get_angle(), 0.001))
				_jog_turn_foot.basis = Basis(Quaternion.IDENTITY.slerp(tilt, weight)) * _jog_turn_foot.basis
	_jog_last_origin = global_position
	_jog_has_last_origin = true


func _apply_jog_turn(turn: float, dt: float) -> void:
	var jogging: bool = (
		uses_gait_transitions() and _gait_band(current_motion) == "jog" and actor.is_on_floor()
		and not _gait_waiting_contact and _gait_stop_elapsed < 0.0
		and not _swimming_pose and not staff_action_active()
	)
	var goal := clampf(turn * 0.13, -deg_to_rad(7.0), deg_to_rad(7.0)) if jogging else 0.0
	_jog_turn_lean = lerpf(_jog_turn_lean, goal, 1.0 - exp(-11.0 * dt))
	if absf(_jog_turn_lean) > 0.0005:
		var bones: Dictionary = avatar.get_meta("hoshi_bones")
		_jog_turn_chest = bones.chest
		var parent := skeleton.get_bone_parent(_jog_turn_chest)
		var axis := skeleton.get_bone_global_pose(parent).basis.orthonormalized().inverse() * Vector3.FORWARD
		_jog_turn_chest_base = skeleton.get_bone_pose_rotation(_jog_turn_chest)
		skeleton.set_bone_pose_rotation(_jog_turn_chest, Quaternion(axis.normalized(), _jog_turn_lean) * _jog_turn_chest_base)
	var side := _jog_turn_side
	if side < 0 or _jog_support_side() != side:
		_jog_turn_side = -1
		return
	var foot := skeleton.to_global(skeleton.get_bone_global_pose(_gait_foot_bones[side]).origin)
	var reach := Vector2(foot.x - _jog_turn_foot.origin.x, foot.z - _jog_turn_foot.origin.z).length() / unit
	var phase := fposmod(motion.current_animation_position / motion.current_animation_length - _gait_contact_phase(current_motion), 0.5)
	# Ease out before swing or before the turn would overextend the leg.
	var weight := (1.0 - smoothstep(0.18, 0.25, phase)) * (1.0 - smoothstep(0.18, 0.30, reach))
	if weight <= 0.0:
		return
	var terrain_weight := _gait_leg_ik[side].influence
	var ankle := _gait_ankles[side]
	# On a slope the terrain correction stays active as the planted foot releases.
	ankle.global_transform = ankle.global_transform.interpolate_with(_jog_turn_foot, weight) if terrain_weight > 0.0 else _jog_turn_foot
	_gait_leg_ik[side].influence = maxf(terrain_weight, weight)
	_stance_rotations[side * 2].influence = maxf(_stance_rotations[side * 2].influence, weight)


func configure_mixamo_stop_review(enabled: bool) -> bool:
	_mixamo_stop_enabled = enabled and _mixamo_stop != null
	if not _mixamo_stop_enabled: _mixamo_stop_weight = 0.0
	return _mixamo_stop_enabled


func uses_mixamo_stop_review() -> bool:
	return _mixamo_stop_enabled and _mixamo_stop != null


func _apply_mixamo_stop_pose(dt: float) -> void:
	if not uses_mixamo_stop_review() or not _mixamo_stop_flat or not actor.is_on_floor() or actor.get_floor_normal().y < 0.98 or _falling or _swimming_pose:
		_mixamo_stop_weight = 0.0
		return
	if _gait_stop_elapsed >= 0.0:
		var duration := maxf(_gait_stop_duration, 0.15)
		_mixamo_stop_phase = clampf(_gait_stop_elapsed / duration, 0.0, 1.0)
		var window: Vector3 = MixamoStopPose.WINDOWS[_mixamo_stop_gait]
		var fade_in := 0.22
		var fade_out := 0.31
		if _stop_blend >= 0.0:
			fade_in = clampf(_stop_blend / duration, 0.10, 0.5)
			fade_out = fade_in
		_mixamo_stop_weight = window.z * smoothstep(0.0, fade_in, _mixamo_stop_phase) * (1.0 - smoothstep(1.0 - fade_out, 1.0, _mixamo_stop_phase))
		_mixamo_stop_support = _gait_support
	else:
		_mixamo_stop_weight = move_toward(_mixamo_stop_weight, 0.0, dt / 0.065)
	if _mixamo_stop_weight > 0.0:
		_mixamo_stop.apply_pose(skeleton, _mixamo_stop_gait, _mixamo_stop_phase, _mixamo_stop_support, _mixamo_stop_weight)


func _apply_gait_stop(dt: float) -> void:
	if _gait_stop_elapsed < 0.0: return
	_gait_stop_elapsed += dt
	if not _gait_stop_stance.is_empty():
		_apply_stop_stance()
		return
	var progress := clampf(_gait_stop_elapsed / _gait_stop_duration, 0.0, 1.0)
	var release_seconds := 0.35 if _gait_stop_follow_through else 0.18
	var end_time := _gait_stop_duration + release_seconds
	var release := 1.0 - smoothstep(_gait_stop_duration, end_time, _gait_stop_elapsed)
	var blend := smoothstep(0.0, 0.055, _gait_stop_elapsed) * release
	var swing := 1 - _gait_support
	_gait_ankles[_gait_support].global_position = _gait_foot_start[_gait_support]
	if _gait_stop_follow_through:
		_gait_ankles[_gait_support].global_position.y = lerpf(_gait_foot_start[_gait_support].y, _gait_stop_support_height, smoothstep(0.0, 0.64, progress))
	var arc := Vector3.UP * unit * 0.055 * sin(progress * PI)
	_gait_ankles[swing].global_position = _gait_foot_start[swing].lerp(_gait_landing, smoothstep(0.0, 1.0, progress)) + arc
	for ik in _gait_leg_ik: ik.influence = blend
	if _gait_stop_committed:
		_gait_leg_ik[_gait_support].influence = release
	if _gait_stop_follow_through:
		for side in 2:
			_gait_leg_ik[side].influence = release
			_gait_ankles[side].global_basis = _gait_stop_bases[side]
			_stance_rotations[side * 2].influence = release
	if _gait_stop_elapsed >= end_time:
		_gait_stop_elapsed = -1.0

func _apply_stop_stance() -> void:
	# Finish the moving foot in the authored stance, then settle the support
	# only as the other foot arrives. Do not release a split stance into idle.
	var swing_end := _gait_stop_duration
	var support_start := minf(0.18, swing_end * 0.70)
	var support_end := maxf(swing_end + 0.09, support_start + 0.20)
	var end := support_end + 0.11
	var release := 1.0 - smoothstep(support_end, end, _gait_stop_elapsed)
	for side in 2:
		var support := side == _gait_support
		var start := Transform3D(_gait_stop_bases[side], _gait_foot_start[side])
		var goal := _gait_stop_stance[side]
		if support:
			# The jogging clip may be airborne when braking begins. Lower
			# the support at its current location before it can move again.
			var plant := smoothstep(0.0, support_start, _gait_stop_elapsed)
			start.origin.y = lerpf(start.origin.y, _gait_stop_support_height, plant)
			start.basis = start.basis.slerp(goal.basis, plant)
		var phase := clampf(inverse_lerp(support_start if support else 0.0,
			support_end if support else swing_end, _gait_stop_elapsed), 0.0, 1.0)
		var blend := smoothstep(0.0, 1.0, phase)
		var continuation := 0.0 if support else _gait_swing_stop_speed * phase * (1.0 - phase) * (1.0 - phase)
		var pose := start.interpolate_with(goal, blend)
		pose.origin += (goal.origin - start.origin) * continuation
		var distance := start.origin.slide(Vector3.UP).distance_to(goal.origin.slide(Vector3.UP))
		var lift := minf(distance * 0.20, unit * (0.012 if support else 0.045))
		pose.origin.y += lift * sin(phase * PI)
		_gait_ankles[side].global_transform = pose
		_gait_leg_ik[side].influence = release
		_stance_rotations[side * 2].influence = release
	if _gait_stop_elapsed >= end:
		_gait_stop_elapsed = -1.0


func _gait_contact_phase(clip: String, side := 0) -> float:
	if motion != null and motion.has_animation(clip):
		var animation := motion.get_animation(clip)
		if side == 1 and animation.has_marker(&"right_contact"):
			return fposmod(animation.get_marker_time(&"right_contact") / animation.length, 1.0)
		if animation.has_marker(&"left_contact"):
			return fposmod(animation.get_marker_time(&"left_contact") / animation.length + side * 0.5, 1.0)
	match clip.trim_suffix("_stowed"):
		"walk", "walk_adventure": return side * 0.5
		"jog", "run": return 1.0 / 24.0 + side * 0.5
	return -1.0

func _gait_stance_length(clip: String, side: int) -> float:
	var animation := motion.get_animation(clip)
	var marker := &"left_release" if side == 0 else &"right_release"
	if animation.has_marker(marker):
		var phase := fposmod(animation.get_marker_time(marker) / animation.length - _gait_contact_phase(clip, side), 1.0)
		return clampf(phase, 0.10, 0.68)
	return 0.46 if _gait_band(clip) == "walk" else 0.25

func _match_gait_phase(next: String) -> float:
	var outgoing_contact := _gait_contact_phase(current_motion)
	var incoming_contact := _gait_contact_phase(next)
	if current_motion == MIXAMO_START and incoming_contact >= 0.0:
		if _custom_start:
			return incoming_contact * motion.get_animation(next).length
		var from := motion.get_animation(MIXAMO_START)
		var side := 1 if motion.current_animation_position >= from.get_marker_time(&"right_contact") else 0
		_mixamo_exit_feet.assign(_gait_rendered_feet)
		_mixamo_exit_velocity.assign(_gait_rendered_velocity)
		if _mixamo_direction.dot(_mixamo_wish) > 0.84:
			_terrain_plant.fill(Vector3.INF)
			_terrain_plant[side] = _gait_rendered_feet[side].origin
			_terrain_plant_normal[side] = Vector3.UP
			_mixamo_exit_velocity[side] = Vector3.ZERO
		_mixamo_exit_time = MIXAMO_EXIT_BLEND
		return _gait_contact_phase(next, side) * motion.get_animation(next).length
	if not uses_gait_transitions() or incoming_contact < 0.0 or outgoing_contact < 0.0:
		return -1.0
	var length := motion.current_animation_length
	if length <= 0.0: return -1.0
	var phase := motion.current_animation_position / length
	if _tempo_contact >= 0.0:
		phase = fposmod(outgoing_contact + _tempo_contact, 1.0)
		_tempo_contact = -1.0
	_clear_tempo_plant()
	var left := fposmod(phase - outgoing_contact, 1.0)
	var right := fposmod(phase - _gait_contact_phase(current_motion, 1), 1.0)
	var side := 0 if left <= right else 1
	var support_progress := minf(left, right)
	if _gait_leg_ik.size() == 2 and _gait_stop_elapsed < 0.0 and support_progress < 0.17 and actor.is_on_floor():
		_tempo_plant_side = side
		_tempo_plant_position = _gait_rendered_feet[side].origin if _gait_rendered_frame >= Engine.get_physics_frames() - 2 else skeleton.to_global(skeleton.get_bone_global_pose(_gait_foot_bones[side]).origin)
		# Release before the outgoing foot would lift again.
		_tempo_plant_left = minf(0.14, (0.20 - support_progress) * length / maxf(motion.speed_scale, 0.45))
	return fposmod(_gait_contact_phase(next, side) + support_progress, 1.0) * motion.get_animation(next).length

func _clear_tempo_plant() -> void:
	if _tempo_plant_left > 0.0:
		_gait_leg_ik[_tempo_plant_side].influence = 0.0
		_tempo_plant_left = 0.0

func _apply_tempo_plant(dt: float) -> void:
	if _tempo_plant_left <= 0.0: return
	if not actor.is_on_floor() or staff_strike_active():
		_clear_tempo_plant()
		return
	_tempo_plant_left = maxf(0.0, _tempo_plant_left - dt)
	_gait_ankles[_tempo_plant_side].global_position = _tempo_plant_position
	_gait_leg_ik[_tempo_plant_side].influence = smoothstep(0.0, 0.09, _tempo_plant_left)

func staff_strike_active() -> bool:
	return loaded and visible and current_motion == "staff_strike"

func staff_action_active() -> bool:
	if has_shared_staff(): return not animation_runtime.actions.is_empty()
	return staff_strike_active() or (visible and (_staff_overlay_time >= 0.0 or _profile_action != null))

func configure_staff_profile(library: AnimationLibrary) -> String:
	if not loaded or not is_instance_valid(_back_weapon):return "У персонажа нет посоха с креплением."
	if staff_action_active():return "Сначала заверши действие."
	var profile := StaffProfile.read(library)
	var error := StaffProfile.validate(library, profile)
	if not error.is_empty():return error
	_staff_profile = profile.duplicate(true)
	_staff_poses = profile.poses.duplicate()
	var target := motion.get_animation_library("")
	for local_name: StringName in [profile.draw] + profile.actions.values():
		if not local_name.is_empty():target.add_animation(local_name,library.get_animation(local_name))
	_staff_overlay_time = -1.0
	_staff_idle_left = 0.0
	_profile_attached = _staff_ready
	return ""

func staff_profile_state() -> String:
	if _profile_action != null:return String(_profile_slot) + (" · отмена" if _profile_cancel>=0.0 else "")
	if _staff_overlay_time>=0.0:return "доставание" if _staff_drawing else "уборка"
	return "в руке" if _staff_ready else "за спиной"

func set_staff_equipped(held: bool) -> String:
	if _staff_profile.is_empty():return "Профиль не подключён."
	if _profile_action != null:return "Сначала отмени или заверши действие."
	if animation_action_context().is_empty():return "Доступно стоя или на ходу."
	if _staff_profile_hand_busy():return "Правая рука занята другим взаимодействием."
	if _staff_overlay_time<0.0:
		if held==_staff_ready:return ""
		_staff_overlay_time = 0.0 if held else motion.get_animation(_staff_profile.draw).length
	_staff_drawing = held
	return ""

func play_staff_profile_action(slot: StringName) -> String:
	if _staff_profile.is_empty() or slot not in StaffProfile.SLOTS:return "Неизвестный слот."
	if not _staff_ready or _staff_overlay_time>=0.0:return "Сначала достань посох."
	if _profile_action != null:return "Действие уже выполняется."
	if animation_action_context().is_empty():return "Доступно стоя или на ходу."
	if _staff_profile_hand_busy():return "Правая рука занята другим взаимодействием."
	var local_name: StringName = _staff_profile.actions.get(slot,&"")
	if local_name.is_empty():return "Слот пока не назначен."
	_profile_action = motion.get_animation(local_name)
	_profile_action_time = 0.0;_profile_action_emitted = false;_profile_slot = slot;_profile_cancel = -1.0
	return ""

func _staff_profile_hand_busy() -> bool:
	if actor.has_meta("ember_carried_item"):return true
	if actor.has_method("carried_crate") and actor.carried_crate()!=null:return true
	for hand:WallHand in _wall_hands:
		if hand.side<0.0 and hand.ik.influence>0.001:return true
	return false

func cancel_staff_profile_action() -> void:
	if _profile_action!=null and _profile_cancel<0.0:
		_profile_cancel_weight = StaffProfile.pose_weight(_profile_action,_profile_action_time)
		_profile_cancel = 0.0

func _update_staff_profile(dt: float) -> void:
	if _profile_action != null:
		if _swimming_pose or _falling or _mantle_active or _cable_weight>0.0 or _staff_profile_hand_busy():cancel_staff_profile_action()
		if _profile_cancel>=0.0:_profile_cancel += dt
		else:_profile_action_time = minf(_profile_action_time+dt,_profile_action.length)
	if _staff_overlay_time>=0.0:
		var length := motion.get_animation(_staff_profile.draw).length
		_staff_overlay_time = clampf(_staff_overlay_time + (dt if _staff_drawing else -dt),0.0,length)
		if (_staff_drawing and _staff_overlay_time>=length) or (not _staff_drawing and _staff_overlay_time<=0.0):
			_staff_ready = _staff_drawing
			_staff_overlay_time = -1.0

func _apply_staff_profile() -> void:
	var draw := motion.get_animation(_staff_profile.draw)
	var seconds := _staff_overlay_time if _staff_overlay_time>=0.0 else (draw.length if _staff_ready else 0.0)
	var phase := seconds/draw.length
	var attached := seconds>=draw.get_marker_time(_staff_profile.attach_marker)
	var chest := skeleton.global_transform*skeleton.get_bone_global_pose(_back_weapon_bone)
	var holstered := avatar.global_transform.affine_inverse()*chest*_back_weapon_socket.transform
	# Both binding rules share the exact holster transform at the marker.
	# Keep the common parent: reparenting mid-frame would create a second owner.
	_back_weapon.transform = MotionControls.draw_pose(draw,phase,holstered,_staff_ready_pose()) if attached else holstered
	var completed_job := MotionControls.weight(draw,&"ready_blend",phase,phase)
	(_back_weapon.get_node("RightGrip/Wrist") as Marker3D).position.z = lerpf(_staff_profile.pickup_grip,_staff_poses.grip,completed_job)
	(avatar.get_node("RightElbowHint") as Node3D).position = MotionControls.sample(draw,&"elbow_hint",phase,Vector3(-0.49,0.83,-0.15))
	_set_staff_grip(MotionControls.weight(draw,&"grip_weight",phase,phase))
	if attached != _profile_attached:
		_profile_attached = attached
		staff_profile_event.emit(&"grip" if attached else &"release",&"equipment",draw.get_marker_time(_staff_profile.attach_marker))
	if _profile_action==null:return
	var weight := StaffProfile.pose_weight(_profile_action,_profile_action_time)
	if _profile_cancel>=0.0:weight = _profile_cancel_weight*(1.0-smoothstep(0.0,0.20,_profile_cancel))
	var delta := _staff_chest_motion()
	var contact := _back_weapon.to_local((_back_weapon.get_node("RightGrip/Wrist") as Node3D).global_position)
	_back_weapon.transform = StaffProfile.interpolate_at_contact(_staff_poses.staff_pose(delta,false),_staff_poses.staff_pose(delta,true),contact,weight)
	if _profile_cancel<0.0 and not _profile_action_emitted and _profile_slot!=&"guard" and _profile_action_time>=_profile_action.get_marker_time(&"impact"):
		_profile_action_emitted = true
		staff_profile_event.emit(&"impact",_profile_slot,_profile_action.get_marker_time(&"impact"))
	if _profile_cancel>=0.20 or (_profile_cancel<0.0 and _profile_action_time>=_profile_action.length):
		_profile_action = null;_profile_cancel = -1.0

func has_shared_staff() -> bool:
	return not _casting_action("cast").is_empty()

func _casting_action(slot: String) -> StringName:
	if animation_runtime == null: return &""
	var prop := animation_runtime.equipped_visual if animation_runtime.equipment_bound else animation_runtime.item_id
	return animation_runtime.item_action(prop, slot)

func has_trial_staff() -> bool:
	if not loaded or not visible: return false
	if animation_runtime != null and animation_runtime.equipment_bound: return has_shared_staff()
	return has_shared_staff() or motion.has_animation(&"staff_strike")

func staff_needs_draw() -> bool:
	if has_shared_staff(): return animation_runtime.active_id.is_empty()
	return has_trial_staff() and not _staff_ready and motion.has_animation(&"staff_draw")

func review_staff_transition(held: bool) -> bool:
	if has_shared_staff(): return animation_runtime.play(_casting_action("equip" if held else "unequip")).is_empty()
	if not is_instance_valid(_back_weapon) or not motion.has_animation(MotionControls.DRAW):
		return false
	if staff_action_active() or held == _staff_ready:
		return false
	_staff_overlay_time = 0.0
	_staff_drawing = held
	if not held: _staff_ready = false
	_strike_after_staff_draw = false
	_staff_idle_left = 0.0
	return true

func crate_motion_duration(action: String, fallback: float) -> float:
	var local_name: StringName = MotionControls.ACTIONS.get(action, &"")
	return motion.get_animation(local_name).length if not local_name.is_empty() and motion.has_animation(local_name) else fallback

func crate_motion_weight(action: String, channel: StringName, phase: float, fallback: float) -> float:
	var local_name: StringName = MotionControls.ACTIONS.get(action, &"")
	return MotionControls.weight(motion.get_animation(local_name), channel, phase, fallback) if not local_name.is_empty() and motion.has_animation(local_name) else fallback

func _staff_draw_seconds() -> float:
	if has_shared_staff(): return animation_runtime.library.get_animation(_casting_action("equip")).length
	return motion.get_animation(MotionControls.DRAW).length if motion.has_animation(MotionControls.DRAW) else motion.get_animation(&"staff_draw").length

func staff_impact_delay() -> float:
	var draw := _staff_draw_seconds() if (_staff_overlay_time >= 0.0 and _staff_drawing) or _strike_after_staff_draw else 0.0
	return staff_contact_time() + draw

func staff_contact_time() -> float:
	var clip := animation_runtime.library.get_animation(_casting_action("cast")) if has_shared_staff() else motion.get_animation(&"staff_strike")
	return clampf(clip.get_marker_time(&"impact"), 0.0, clip.length) if clip.has_marker(&"impact") else minf(0.38, clip.length)

func enter_combat_pose() -> void:
	if _combat_pose_active or not loaded or motion == null:
		return
	_combat_pose_mode = process_mode
	_exploration_visual_yaw = rotation.y
	_combat_pose_active = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	_suspend_crowd_pose(false)
	_animation_lod.flush(motion)
	_release_exploration_pose()
	speed_mps = 0.0
	_strike_after_staff_draw = false
	_staff_overlay_time = -1.0
	_spell_released = false
	if is_instance_valid(animation_runtime):
		animation_runtime.cancel()
		animation_runtime.set_context(&"stand")
	if _combat_idle != null and not motion.has_animation_library(&"battle"):
		var stance := AnimationLibrary.new()
		stance.add_animation(&"idle", _combat_idle)
		motion.add_animation_library(&"battle", stance)
	play_combat_clip(&"idle")


func leave_combat_pose() -> void:
	if not _combat_pose_active:
		return
	finish_combat_cue()
	_combat_pose_active = false
	# Followers own their heading on the parent. The controlled hero owns it here.
	if not actor is CharacterBody3D:
		rotation.y = _exploration_visual_yaw
	if is_instance_valid(_step_debug_view):
		_step_debug_view.visible = _exploration_step_debug
	_animation_lod.sample_next_frame()
	process_mode = _combat_pose_mode
	current_motion = ""


func _release_exploration_pose() -> void:
	if is_instance_valid(_action_layer):
		_action_layer.clear()
	wait_for_gait_stop_contact(false)
	set_gait_braking(false)
	clear_gait_tempo()
	_clear_tempo_plant()
	_gait_stop_elapsed = -1.0
	_gait_rendered_frame = -1
	_jog_has_last_origin = false
	_jog_reverse_direction = 0.0
	_jog_reverse_rate = 0.0
	_jog_turn_input = Vector3.ZERO
	if _jog_turn_chest >= 0:
		skeleton.set_bone_pose_rotation(_jog_turn_chest, _jog_turn_chest_base)
		_jog_turn_chest = -1
	if _mantle_active:
		finish_mantle()
	sample_stance_support(false)
	sample_terrain_step(Vector3.ZERO, Vector3.UP, 0.0, false)
	_terrain_step_weight = Vector2.ZERO
	_terrain_step_offset = Vector2.ZERO
	_terrain_pelvis_offset = 0.0
	_stance_weight = 0.0
	_stance_pelvis_offset = 0.0
	_swim_visual_offset = 0.0
	avatar.position -= _crate_body_clearance
	_crate_body_clearance = Vector3.ZERO
	avatar.position.y = _avatar_base_y
	position.y -= _low_step_offset
	_low_step_offset = 0.0
	for ik in _gait_leg_ik:
		ik.influence = 0.0
	for constraint in _stance_rotations:
		constraint.influence = 0.0
	_restore_interaction_bone_offsets()
	for hand in _wall_hands:
		hand.ik.influence = 0.0
		hand.rotation.influence = 0.0
	if is_instance_valid(_step_debug_view):
		_exploration_step_debug = _step_debug_view.visible
		_step_debug_mesh.clear_surfaces()
		_step_debug_view.hide()
		_step_debug_label.hide()


func _support_combat_feet() -> void:
	if not is_instance_valid(_ground_sole_rig) or _gait_leg_ik.is_empty() or _ground_soles.size() != 2:
		return
	# ACT publishes the displayed rig after modifiers. Use the same on-demand
	# mapping as weapon sockets here, before this frame's ground IK runs.
	var visible_pose: Callable = skeleton.get_meta("workshop_socket_pose", Callable()) if _ground_sole_rig != skeleton else Callable()
	for side in 2:
		var lift := 0.0
		for bone: int in _ground_soles[side]:
			var bone_pose: Transform3D = visible_pose.call(bone) if visible_pose.is_valid() \
				else skeleton.global_transform * skeleton.get_bone_global_pose(bone)
			for point: Vector3 in _ground_soles[side][bone]:
				var sole: Vector3 = bone_pose * point
				var floor_hit := _gait_ground(sole)
				if not floor_hit.is_empty() and floor_hit.normal.y >= 0.70:
					lift = maxf(lift, floor_hit.position.y - sole.y)
		var adjust := minf(lift, unit * 0.24)
		var foot := skeleton.global_transform * skeleton.get_bone_global_pose(_gait_foot_bones[side])
		var weight := 1.0 if adjust > unit * 0.002 else 0.0
		_gait_leg_ik[side].influence = weight
		_stance_rotations[side * 2].influence = weight
		if _gait_leg_ik[side].influence > 0.0:
			_gait_ankles[side].global_position = foot.origin + Vector3.UP * adjust
			_gait_ankles[side].global_basis = foot.basis.orthonormalized()


func _restore_interaction_bone_offsets() -> void:
	for hand in _wall_hands:
		for finger: int in hand.finger_base:
			skeleton.set_bone_pose_rotation(finger, hand.finger_base[finger])
		hand.finger_base.clear()
		if hand.clavicle_overlaid:
			skeleton.set_bone_pose_rotation(hand.clavicle, hand.clavicle_base)
			hand.clavicle_overlaid = false


func play_combat_clip(clip: StringName, world_speed := 0.0) -> void:
	if not _combat_pose_active or not is_instance_valid(motion):
		return
	var chosen := &"battle/idle" if motion.has_animation(&"battle/idle") else &"idle"
	speed_mps = world_speed / unit if clip == &"walk" else 0.0
	if is_instance_valid(animation_runtime):
		animation_runtime.set_context(animation_context(), animation_action_occupied())
	var clip_speed := 0.0
	if clip == &"walk":
		var gait := str(animation_profile.get("contexts", {}).get(animation_context(), _locomotion_clip()))
		var equipped_gait := _staff_motion_variant(gait)
		if motion.has_animation(equipped_gait):
			chosen = StringName(equipped_gait)
		elif motion.has_animation(gait):
			chosen = StringName(gait)
		elif motion.has_animation(&"walk"):
			chosen = &"walk"
		match _gait_band(String(chosen)):
			"jog": clip_speed = _jog_clip_speed
			"run": clip_speed = _run_clip_speed
			_: clip_speed = _walk_clip_speed
	if not motion.has_animation(chosen):
		return
	motion.speed_scale = clampf(speed_mps / clip_speed, 0.45, 1.8) if clip_speed > 0.0 else 1.0
	if motion.current_animation == chosen and motion.is_playing():
		return
	current_motion = String(chosen)
	motion.play(chosen, 0.12)
	motion.advance(0.0)
	_support_combat_feet()


func face_combat_direction(direction: Vector3) -> void:
	face_crate(direction)


func combat_forward() -> Vector3:
	return ActorFacing.world_forward(self)


func begin_combat_cue(style: String, direction: Vector3, aim: Vector3, speed: float) -> bool:
	if not _combat_pose_active:
		return false
	_combat_rate = speed
	face_combat_direction(direction)
	if is_instance_valid(animation_runtime):
		animation_runtime.presentation_rate = speed
	if style in ["water", "fire", "frost", "lightning", "heal"] and has_trial_staff():
		spell_aim_point = aim
		return begin_battle_staff_strike(direction)
	if style != "melee" or not is_instance_valid(animation_runtime):
		return false
	var weapon := animation_runtime.equipped_visual
	var sequence := animation_runtime.bound_primary_sequence()
	var strike: StringName = sequence[0] if not sequence.is_empty() else animation_runtime.item_action(weapon, "strike")
	if strike.is_empty():
		return false
	if animation_runtime.active_id == weapon:
		return animation_runtime.play(strike).is_empty()
	var draw := animation_runtime.item_action(weapon, "equip")
	if draw.is_empty() or not animation_runtime.play(draw).is_empty():
		return false
	_combat_attack = strike
	return true


func combat_release_delay() -> float:
	if _battle_staff:
		return staff_impact_delay()
	var seconds := 0.0
	for layer in animation_runtime.actions:
		if layer.cancel >= 0.0:
			continue
		var clip: Animation = layer.clip
		var contact := clip.get_marker_time(&"impact") if clip.has_marker(&"impact") else clip.length
		seconds = maxf(seconds, contact - float(layer.seconds))
	if not _combat_attack.is_empty():
		var strike := animation_runtime.library.get_animation(_combat_attack)
		seconds += strike.get_marker_time(&"impact") if strike.has_marker(&"impact") else strike.length
	return seconds


func finish_combat_cue() -> void:
	end_battle_staff_strike()
	_combat_attack = &""
	spell_aim_point = Vector3.INF
	if is_instance_valid(animation_runtime):
		animation_runtime.presentation_rate = 1.0
		animation_runtime.cancel()
	play_combat_clip(&"idle")


func begin_battle_staff_strike(direction: Vector3) -> bool:
	if _battle_staff or not has_trial_staff():
		return false
	if not has_shared_staff():
		if staff_strike_active():
			motion.stop()
		if staff_action_active() and not _staff_ready:
			_staff_overlay_time = -1.0
	if not begin_staff_action(direction, true):
		return false
	_battle_previous_process_mode = process_mode
	_battle_staff = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	return true

func battle_staff_at_contact() -> bool:
	if has_shared_staff(): return _spell_released or (not _strike_after_staff_draw and not staff_action_active())
	if not staff_strike_active():
		return not staff_action_active()
	return not motion.is_playing() or motion.current_animation_position >= staff_contact_time()

func end_battle_staff_strike() -> void:
	if not _battle_staff:
		return
	_battle_staff = false
	_strike_after_staff_draw = false
	if has_shared_staff():
		animation_runtime.cancel()
	else:
		_staff_overlay_time = -1.0
		if staff_strike_active():
			motion.stop()
			current_motion = ""
	process_mode = _battle_previous_process_mode

signal spell_released(origin: Vector3, direction: Vector3)
var spell_aim_point := Vector3.INF
var _spell_released := false

func note_field_cast() -> void:
	_spell_released = false
	_staff_idle_left = STAFF_READY_SECONDS


func begin_staff_action(direction: Vector3, strike: bool) -> bool:
	if not has_trial_staff():
		return false
	if has_shared_staff():
		if staff_action_active(): return false
		face_crate(direction)
		var draw := staff_needs_draw()
		if not animation_runtime.play(_casting_action("equip" if draw else "cast")).is_empty(): return false
		note_field_cast()
		_strike_after_staff_draw = draw and strike
		return true
	_spell_released = false
	face_crate(direction)
	wait_for_gait_stop_contact(false)
	set_gait_braking(false)
	_animation_lod.flush(motion)
	motion.speed_scale = 1.0
	_staff_idle_left = 0.0
	if staff_needs_draw():
		_staff_overlay_time = 0.0
		_staff_drawing = true
		_strike_after_staff_draw = strike
	else:
		_start_staff_cast()
	return true

func _start_staff_cast() -> void:
	current_motion = "staff_strike"
	motion.play(current_motion, 0.09)

func _update_staff(dt: float) -> void:
	if has_shared_staff():
		_staff_ready = not animation_runtime.active_id.is_empty()
		if staff_action_active(): return
		if _strike_after_staff_draw:
			_strike_after_staff_draw = false
			if _staff_ready: animation_runtime.play(_casting_action("cast"))
		elif _staff_ready and _staff_idle_left > 0.0:
			_staff_idle_left = maxf(0.0,_staff_idle_left-dt)
			if _staff_idle_left == 0.0:
				var stow := _casting_action("unequip")
				if not stow.is_empty(): animation_runtime.play(stow)
		return
	if not _staff_profile.is_empty():
		_update_staff_profile(dt)
		return
	if _staff_overlay_time >= 0.0:
		_staff_overlay_time += dt
		if _staff_overlay_time >= _staff_draw_seconds():
			_staff_overlay_time = -1.0
			if _staff_drawing:
				_staff_ready = true
				if _strike_after_staff_draw:
					_start_staff_cast()
				else:
					_staff_idle_left = STAFF_READY_SECONDS
		return
	if current_motion == "staff_strike" and not motion.is_playing():
		current_motion = ""
		_staff_idle_left = STAFF_READY_SECONDS if _staff_ready else 0.0
	elif _staff_idle_left > 0.0:
		_staff_idle_left -= dt
		if _staff_idle_left <= 0.0:
			_staff_ready = false
			_staff_overlay_time = 0.0
			_staff_drawing = false

func _apply_staff_overlay() -> void:
	_staff_native_release_time = -1.0
	if not _staff_profile.is_empty():
		_apply_staff_profile()
		return
	if is_instance_valid(_back_weapon) and staff_strike_active():
		var animation_clip := motion.get_animation(StaffPoses.CAST)
		var seconds := motion.current_animation_position
		_staff_poses.apply_spell_pose(_back_weapon, skeleton, _back_weapon_bone, animation_clip, seconds, spell_aim_point)
		if not _spell_released and seconds >= staff_contact_time():
			_staff_native_release_time = seconds
		return
	if is_instance_valid(_back_weapon_socket) and not _staff_ready and not staff_strike_active():
		var chest := skeleton.global_transform * skeleton.get_bone_global_pose(_back_weapon_bone)
		_back_weapon.global_transform = chest * _back_weapon_socket.transform
	if is_instance_valid(_back_weapon):
		var wrist := _back_weapon.get_node("RightGrip/Wrist") as Marker3D
		wrist.position.z = 0.0
		if _staff_ready and not staff_strike_active() and not _swimming_pose:
			_back_weapon.transform = _staff_ready_pose()
			wrist.position.z = _staff_poses.grip
			_set_staff_grip(1.0)
	if _staff_overlay_time < 0.0: return
	if not motion.has_animation(MotionControls.DRAW):
		return
	var clip := motion.get_animation(MotionControls.DRAW)
	var phase := clampf(_staff_overlay_time / clip.length, 0.0, 1.0)
	if not _staff_drawing:
		phase = 1.0 - phase
	var staff := _back_weapon
	staff.transform = MotionControls.draw_pose(clip, phase, staff.transform, _staff_ready_pose())
	var ready_weight := MotionControls.weight(clip, &"ready_blend", phase, phase)
	(staff.get_node("RightGrip/Wrist") as Marker3D).position.z = lerpf(0.18, _staff_poses.grip, ready_weight)
	var elbow: Vector3 = MotionControls.sample(clip, &"elbow_hint", phase, Vector3(-0.49, 0.83, -0.15))
	(avatar.get_node("RightElbowHint") as Node3D).position = elbow
	_set_staff_grip(MotionControls.weight(clip, &"grip_weight", phase, phase))

func _install_legacy_staff_contact() -> void:
	var bones: Dictionary = avatar.get_meta("hoshi_bones")
	_staff_hand_bone = int(bones.rightHand)
	skeleton.skeleton_updated.connect(_sync_staff_palm)
	_workshop_ready_wrist = Marker3D.new()
	_workshop_ready_wrist.name = "WorkshopReadyWrist"
	avatar.add_child(_workshop_ready_wrist)

func _stage_staff_palm() -> void:
	_staff_palm_weight = 0.0
	if not is_instance_valid(_back_weapon) or not is_instance_valid(_workshop_ready_wrist):
		return
	var wrist := _back_weapon.get_node("RightGrip/Wrist") as Marker3D
	if _staff_profile.is_empty() and not _swimming_pose and not _mantle_active and _cable_weight <= 0.0:
		if _staff_overlay_time >= 0.0 and motion.has_animation(MotionControls.DRAW):
			var draw := motion.get_animation(MotionControls.DRAW)
			var phase := clampf(_staff_overlay_time / draw.length, 0.0, 1.0)
			_staff_palm_weight = MotionControls.draw_lock_weight(draw, phase if _staff_drawing else 1.0 - phase)
		elif _staff_ready or staff_strike_active():
			_staff_palm_weight = 1.0
	if _staff_palm_weight > 0.0:
		_workshop_ready_wrist.global_transform = wrist.global_transform
		MotionControls.set_right_grip_target(skeleton, _workshop_ready_wrist)
	else:
		MotionControls.set_right_grip_target(skeleton, wrist)


func _sync_staff_palm() -> void:
	if not is_instance_valid(_back_weapon): return
	if _staff_palm_weight > 0.0:
		var hand := skeleton.global_transform * skeleton.get_bone_global_pose(_staff_hand_bone)
		_staff_poses.hold_in_right_palm(_back_weapon, hand, _staff_palm_weight)
	if _staff_native_release_time >= 0.0:
		var seconds := _staff_native_release_time
		_staff_native_release_time = -1.0
		_release_staff_spell(seconds)


func _release_staff_spell(seconds: float) -> void:
	if _spell_released or seconds < staff_contact_time():
		return
	_spell_released = true
	var gem := _back_weapon.get_node("Geometry/Gem") as Node3D
	var direction := _back_weapon.global_basis.z.normalized()
	spell_released.emit(gem.global_position, direction)

func _staff_ready_pose() -> Transform3D:
	return _staff_poses.staff_pose(_staff_chest_motion(), false)

func _staff_chest_motion() -> Transform3D:
	return _staff_poses.chest_motion(avatar, skeleton, _back_weapon_bone)

func _set_staff_grip(grip: float) -> void:
	(skeleton.get_node("RightGripIK") as SkeletonModifier3D).influence = grip
	(skeleton.get_node("RightGripRotation") as SkeletonModifier3D).influence = grip
	(skeleton.get_node("LeftGripIK") as SkeletonModifier3D).influence = 0.0
	(skeleton.get_node("LeftGripRotation") as SkeletonModifier3D).influence = 0.0

func _unhandled_key_input(event: InputEvent) -> void:
	if _combat_pose_active:
		return
	if not loaded or not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_K and motion.has_animation(&"idle_alt"):
		_use_alt_idle = not _use_alt_idle
	elif event.physical_keycode == KEY_L and motion.has_animation(&"walk_adventure"):
		_use_original_walk = not _use_original_walk
	elif event.physical_keycode == KEY_F9 and uses_gait_transitions():
		_toggle_step_debug()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_F10 and "--ember-mixamo-start-review" in OS.get_cmdline_user_args() and motion.has_animation(&"idle_stowed"):
		configure_mixamo_start_review(not _mixamo_start_enabled)
		get_viewport().set_input_as_handled()

func _toggle_step_debug() -> void:
	if is_instance_valid(_step_debug_view):
		_step_debug_view.visible = not _step_debug_view.visible
		_step_debug_label.visible = _step_debug_view.visible
		return
	_step_debug_mesh = ImmediateMesh.new()
	_step_debug_view = MeshInstance3D.new()
	_step_debug_view.top_level = true
	_step_debug_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_step_debug_view.mesh = _step_debug_mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.no_depth_test = true
	_step_debug_view.material_override = material
	add_child(_step_debug_view)
	_step_debug_view.global_transform = Transform3D.IDENTITY
	var overlay := CanvasLayer.new()
	overlay.layer = 12
	add_child(overlay)
	_step_debug_label = Label.new()
	overlay.add_child(_step_debug_label)
	_step_debug_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_step_debug_label.position = Vector2(20, get_viewport().get_visible_rect().size.y - 105)
	_step_debug_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_step_debug_label.add_theme_constant_override("outline_size", 5)

func _draw_step_debug() -> void:
	if not is_instance_valid(_step_debug_view) or not _step_debug_view.visible: return
	_step_debug_label.visible = is_visible_in_tree()
	if not _step_debug_label.visible: return
	var phase := motion.current_animation_position / maxf(motion.current_animation_length, 0.001)
	var state := "финальный шаг" if _gait_stop_elapsed >= 0.0 else "ждём касания" if _gait_waiting_contact else "движение"
	var notes := PackedStringArray()
	var has_stop := _gait_stop_elapsed >= 0.0 and _gait_foot_start.size() == 2
	var has_ik := _gait_leg_ik.size() == 2 and (_gait_leg_ik[0].influence > 0.05 or _gait_leg_ik[1].influence > 0.05)
	var has_plan := foot_landing[0].is_finite() or foot_landing[1].is_finite()
	_step_debug_mesh.clear_surfaces()
	if not _step_debug_samples.is_empty() or has_stop or has_ik or has_plan:
		_step_debug_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		for sample in _step_debug_samples:
			var status: String = sample.status
			var color := Color.TOMATO if status == "промах" else Color.GOLD if status == "запасная" else Color.PALE_GREEN
			var target: Vector3 = sample.to
			_debug_step_line(sample.from, target, color)
			_debug_step_cross(target, color, 0.22 if sample.next else 0.10)
			if sample.next:
				_debug_step_line(target, target + Vector3.UP * unit * 0.30, color)
			notes.append("%s %s: %s" % ["Л" if sample.side == 0 else "П", "след." if sample.next else "сейчас", status])
		for side in 2:
			if foot_landing[side].is_finite():
				_debug_step_cross(foot_landing[side] - Vector3.UP * unit * 0.09, Color.AQUAMARINE, 0.14)
				notes.append("%s: ступень выбрана" % ("Л" if side == 0 else "П"))
		if has_stop:
			_debug_step_cross(_gait_foot_start[_gait_support], Color.DEEP_SKY_BLUE, 0.14)
			_debug_step_cross(_gait_landing, Color.VIOLET, 0.14)
		elif has_ik:
			for side in 2:
				if _gait_leg_ik[side].influence > 0.05:
					_debug_step_cross(_gait_ankles[side].global_position, Color.DEEP_SKY_BLUE if side == 0 else Color.VIOLET, 0.09)
		_step_debug_mesh.surface_end()
	_step_debug_label.text = "F9 · Шаги    %s    фаза %.2f    %s\n%s\nЗелёный: опора · жёлтый: запасная · красный: промах · синий/фиолетовый: цели IK" % [
		_gait_band(current_motion), phase, state, "   ".join(notes)]

func _debug_step_line(start: Vector3, finish: Vector3, color: Color) -> void:
	_step_debug_mesh.surface_set_color(color)
	_step_debug_mesh.surface_add_vertex(start)
	_step_debug_mesh.surface_add_vertex(finish)

func _debug_step_cross(at: Vector3, color: Color, radius: float) -> void:
	at.y += unit * 0.012
	for axis in [Vector3.RIGHT, Vector3.FORWARD]:
		var offset: Vector3 = axis * unit * radius
		_debug_step_line(at - offset, at + offset, color)

func animation_action_context() -> StringName:
	if animation_runtime!=null:return animation_context()
	if _mantle_active or _cable_weight > 0.0 or (staff_action_active() and _staff_profile.is_empty()) or _swimming_pose or _falling:
		return &""
	if current_motion.begins_with("idle"):
		return &"stand"
	if current_motion.begins_with("walk"):
		return &"walk"
	return &""

func animation_action_occupied() -> PackedStringArray:
	# Fishing fallback IK yields its hands to an authored clip on the next phase.
	if actor is EmberPlayer and actor.fishing_active: return PackedStringArray()
	var occupied := PackedStringArray()
	if is_instance_valid(actor) and actor.has_meta("ember_carried_item") and not (
			has_shared_staff() and actor.has_method("uses_crate_magic") and actor.uses_crate_magic() and actor.carried_crate() != null):
		return PackedStringArray(["left_arm","right_arm"])
	var left := skeleton.get_node_or_null("LeftGripIK") as SkeletonModifier3D
	if left != null and left.influence > 0.001:
		occupied.append(String(AnimationAction.LEFT))
	for hand: WallHand in _wall_hands:
		var side:="left_arm" if hand.side>0.0 else "right_arm"
		if hand.ik.influence>0.001 and side not in occupied:occupied.append(side)
	return occupied

func sync_animation_equipment(equipment:Dictionary,inventory:Dictionary={})->void:
	if animation_runtime == null: return
	var previous := animation_runtime.equipped_item
	var weapon_id := str(equipment.weapon) if equipment.get("weapon") != null else ""
	if previous != weapon_id:
		var weapon := EmberItemCatalog.definition(weapon_id)
		_weapon_animation_item_id = str(weapon.get("animationItemId", ""))
	animation_runtime.sync_equipment(weapon_id, inventory, _weapon_animation_item_id)
	if previous != animation_runtime.equipped_item:
		_strike_after_staff_draw = false
		_staff_ready = false
		_staff_idle_left = 0.0

func play_pickup_feedback()->String:
	if animation_runtime==null:return ""
	var clip:String=animation_profile.get("pickup_action","")
	if clip.is_empty():return ""
	# Feedback follows a successful inventory transaction; it cannot grant loot or hit.
	var source:=animation_runtime.library.get_animation(clip)
	var data:=AnimationAction.settings(source)
	if source==null or not data.get("weapon","").is_empty() or source.has_marker(&"impact") or source.has_marker(&"grip") or source.has_marker(&"release"):return "Подбору нужен жест без предмета и игровых маркеров."
	animation_runtime.set_context(animation_context(),animation_action_occupied())
	return animation_runtime.play(clip)

func play_animation_action(clip_name: StringName, previous: Dictionary = {}, blend := -1.0) -> String:
	if animation_runtime!=null:return animation_runtime.play(clip_name, previous, blend)
	if not loaded or not motion.has_animation(clip_name):
		return "Клип действия не загружен."
	if _action_layer == null:
		_action_layer = ActionModifier.new()
		_action_layer.name = "AnimationAction"
		skeleton.add_child(_action_layer)
	return _action_layer.request(motion.get_animation(clip_name), animation_action_context(), animation_action_occupied())

func animation_context()->StringName:
	if _combat_pose_active:
		if speed_mps >= 1.8: return &"run"
		return &"walk" if speed_mps > 0.08 else &"stand"
	if _mantle_active or _cable_weight>0.0:return &"unavailable"
	if _swimming_pose:return &"swim"
	if _falling:return &"fall"
	if animation_profile.is_empty():
		if speed_mps >= 1.8 * _terrain_stride: return &"run"
	elif speed_mps >= 1.8 and animation_profile.get("contexts",{}).has("run"):return &"run"
	return &"walk" if speed_mps>.08 else &"stand"

func set_animation_stance(clip_name:StringName)->String:
	return animation_runtime.set_stance(clip_name) if animation_runtime!=null else "Не подключена библиотека общей мастерской."

func _animation_marker_reached(marker:StringName,clip_name:StringName)->void:
	animation_marker.emit(marker,clip_name)
	if marker!=&"impact" or animation_runtime==null:return
	var data:=AnimationAction.settings(animation_runtime.library.get_animation(clip_name))
	if data.get("slot","")!="cast" or animation_runtime.active_id.is_empty() or not is_instance_valid(animation_runtime.item):return
	_spell_released = true
	var tip := animation_runtime.mounts[animation_runtime.active_id].contacts.get("aim") as Node3D
	var origin := tip.global_position if tip != null else animation_runtime.item.global_position
	var direction:Vector3=(spell_aim_point-origin).normalized() if spell_aim_point.is_finite() else global_basis.z.normalized()
	spell_released.emit(origin,direction)

func smooth_low_step(rise: float) -> void:
	_low_step_offset -= rise
	position.y -= rise


func _animation_camera() -> Camera3D:
	var camera := get_viewport().get_camera_3d()
	return camera if is_instance_valid(camera) and camera.get_world_3d() == get_world_3d() else null


func _suspend_crowd_pose(value: bool) -> void:
	if _crowd_pose_suspended == value:
		return
	_crowd_pose_suspended = value
	if value:
		skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
		if is_instance_valid(_hair_controller):
			_crowd_hair_was_processing = _hair_controller.is_processing()
			_hair_controller.set_process(false)
	else:
		_animation_lod.sample_next_frame()
		if is_instance_valid(_hair_controller):
			_hair_controller.set_process(_crowd_hair_was_processing)


func _process(dt:float)->void:
	if _combat_pose_active:
		var legacy_staff := not has_shared_staff() and has_trial_staff()
		var motion_delta := dt * _combat_rate if _battle_staff and legacy_staff else dt
		if motion.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
			motion.advance(motion_delta)
		if _battle_staff:
			_update_staff(dt * _combat_rate)
		elif not _combat_attack.is_empty() and animation_runtime.active_id == animation_runtime.equipped_visual:
			var drawing := animation_runtime.actions.any(func(layer: Dictionary) -> bool:
				return layer.cancel < 0.0 and layer.data.get("slot") == "equip")
			if not drawing:
				animation_runtime.play(_combat_attack)
				_combat_attack = &""
		if legacy_staff:
			_apply_staff_overlay()
			_stage_staff_palm()
		_support_combat_feet()
		if skeleton.modifier_callback_mode_process == Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL:
			skeleton.advance(minf(dt, 0.1))
		return
	if _low_step_offset != 0.0:
		var local_next := move_toward(_low_step_offset, 0.0, unit * dt * 1.4)
		position.y += local_next - _low_step_offset
		_low_step_offset = local_next
	if not loaded or not is_instance_valid(actor):return
	if not _act_path.is_empty():
		_act_poll_left -= dt
		if _act_poll_left <= 0.0:
			_act_poll_left = 1.0
			_refresh_act_appearance()
	_update_animation_importance()
	var camera: Camera3D = null
	var resumed_pose := _crowd_pose_suspended
	if not Engine.is_editor_hint():
		camera = _animation_camera()
		# The renderer measures against each mesh's bounds. Pad the pose range
		# so the rig is awake before any of its surfaces can become visible.
		var pose_range := crowd_draw_distance + 2.0 * height_m * unit
		_suspend_crowd_pose(crowd_draw_distance > 0.0 and not _animation_full_rate and camera != null
			and camera.global_position.distance_squared_to(global_position) > pose_range * pose_range)
		if _crowd_pose_suspended:
			return
	if _action_layer != null:
		_action_layer.update_context(animation_action_context(), animation_action_occupied())
	avatar.position -= _crate_body_clearance
	var bracing: bool = _crate_push_left > 0.0 and _pushed_crate != null and is_instance_valid(_pushed_crate.get_ref()) and not actor.uses_crate_magic()
	# The exploration capsule is narrower than a forward step.
	var brace_offset := global_basis.inverse() * _crate_push_normal * (unit * 0.24) if bracing else Vector3.ZERO
	_crate_body_clearance = _crate_body_clearance.move_toward(brace_offset, dt * (4.0 if bracing else 1.6))
	avatar.position += _crate_body_clearance
	if _jog_turn_chest >= 0:
		skeleton.set_bone_pose_rotation(_jog_turn_chest, _jog_turn_chest_base)
		_jog_turn_chest = -1
	_restore_interaction_bone_offsets()
	_update_staff(dt)
	_moving_land_left = maxf(0.0, _moving_land_left - dt)
	age+=dt
	var body := actor as CharacterBody3D
	var velocity := Vector3.ZERO if _battle_staff else (body.get_real_velocity() if body != null else follower_velocity) / unit
	velocity.y=0
	speed_mps=velocity.length() if resumed_pose else lerpf(speed_mps,velocity.length(),1.0-exp(-12.0*dt))
	if is_instance_valid(_idle_gaze):
		_idle_gaze.elapsed = age
		var gaze_weight := 1.0 - smoothstep(0.20, 0.85, speed_mps)
		_idle_gaze.weight = move_toward(_idle_gaze.weight, gaze_weight, 5.0 * dt)
	var pushing_with_magic: bool = actor.has_method("magic_push_active") and actor.magic_push_active()
	var turn := _face_jog_reversal(dt) if uses_gait_transitions() and not pushing_with_magic and not _mantle_active else 0.0
	if body != null and not _mantle_active and _jog_reverse_direction == 0.0 and velocity.length()>0.08 and not staff_strike_active() and not pushing_with_magic and _cable_weight <= 0.0:
		var heading := ActorFacing.local_yaw(self, velocity)
		turn = angle_difference(rotation.y, heading)
		if uses_gait_transitions():
			_sample_jog_turn(turn)
		rotation.y=lerp_angle(rotation.y,heading,1.0-exp(-12.0*dt))
	elif _jog_reverse_direction == 0.0 and uses_gait_transitions():
		_sample_jog_turn(0.0)
	var next := _mixamo_start_choice(_select_motion(), turn, dt)
	if next!=current_motion:
		_animation_lod.flush(motion)
		var matched_time := _match_gait_phase(next)
		var blend := 0.18
		if uses_gait_transitions() and (current_motion.begins_with("idle") or next.begins_with("idle")):
			blend = 0.26
		if next == MIXAMO_START:
			blend = 0.08
		elif current_motion == MIXAMO_START and _gait_contact_phase(next) >= 0.0:
			blend = 0.14
		if next.begins_with("swim") != current_motion.begins_with("swim"):
			blend = 0.40
		var slot := "start" if next == MIXAMO_START or current_motion == MIXAMO_START else "idle" if next.begins_with("idle") else _gait_band(next)
		var settings := MiraSlots.settings(_mira_slots, slot)
		if settings.get("mode") == "custom":
			blend = float(settings.blend)
			if next == MIXAMO_START:
				matched_time = float(settings.phase) * motion.get_animation(next).length
		if resumed_pose:
			blend = 0.0
		motion.play(next, blend)
		if next == "land_stowed":
			_landing_requested = false
		elif next == "roll_stowed":
			_roll_requested = false
		if matched_time >= 0.0:
			motion.seek(matched_time, false)
		current_motion = next
	var clip_speed := 0.0
	match next.trim_suffix("_stowed"):
		"walk", "walk_adventure": clip_speed = _walk_clip_speed
		"jog": clip_speed = _jog_clip_speed
		"run": clip_speed = _run_clip_speed
	if animation_runtime!=null:
		if not animation_profile.is_empty(): clip_speed=_walk_clip_speed if animation_context()==&"walk" else 0.0
		animation_runtime.set_context(animation_context(),animation_action_occupied())
	motion.speed_scale = clampf(speed_mps / (clip_speed * _terrain_stride), 0.45, 1.5) if clip_speed > 0.0 else 1.0
	if next == MIXAMO_START and _custom_start:
		var start_phase: float = MiraSlots.settings(_mira_slots, "start").get("phase", 0.0)
		motion.speed_scale = maxf(1.0, motion.current_animation_length * (1.0 - start_phase) / 0.32)
	elif next == "land_stowed":
		motion.speed_scale = 2.35
	elif next == "roll_stowed":
		motion.speed_scale = 1.4
	if _gait_waiting_contact and motion.current_animation_length > 0.0:
		var half_cycle := motion.current_animation_length * 0.5
		var contact_offset := maxf(0.0, _gait_contact_phase(current_motion)) * motion.current_animation_length
		var until_contact := half_cycle - fposmod(motion.current_animation_position - contact_offset, half_cycle)
		if until_contact > 0.0001:
			motion.speed_scale = minf(motion.speed_scale, until_contact / maxf(dt, 0.00001))
	if not Engine.is_editor_hint():
		var center:=global_position+Vector3.UP*height_m*unit*0.5
		var pixels := _projected_height(camera, center) if crowd_pose_lod else NAN
		var elapsed := _animation_lod.advance(motion, dt, camera, center, height_m * unit,
			unit, _animation_full_rate, is_visible_in_tree(), pixels)
		_update_render_tier(_animation_lod.distance_tier(), camera, center, pixels)
		if elapsed < 0.0: return
		if not _gait_leg_ik.is_empty():
			_apply_stance_support(dt)
			_apply_terrain_step(dt)
			_apply_mixamo_start_support(dt)
			_apply_jog_turn(turn, dt)
			if _moving_land_left > 0.0 and _gait_contact_phase(current_motion) >= 0.0:
				var impact := sin(PI * _moving_land_left / 0.30)
				avatar.position.y -= impact * 0.065
				var bones: Dictionary = avatar.get_meta("hoshi_bones")
				var chest: int = bones.chest
				var chest_pose := skeleton.get_bone_pose_rotation(chest)
				skeleton.set_bone_pose_rotation(chest, Quaternion(Vector3.RIGHT, impact * 0.13) * chest_pose)
			var swim_offset_goal := _swim_depth
			if _swimming_pose and _swim_entry_time < 0.52:
				var head := skeleton.to_global(skeleton.get_bone_global_pose(_terrain_head).origin)
				var head_height := (head.y - actor.global_position.y) / unit
				var at_waterline := maxf(0.0, _swim_depth + 0.07 - head_height)
				swim_offset_goal = lerpf(at_waterline, _swim_depth, smoothstep(0.34, 0.52, _swim_entry_time))
			_swim_visual_offset = lerpf(_swim_visual_offset, swim_offset_goal, 1.0 - exp(-18.0 * dt))
			avatar.position.y += _swim_visual_offset
		_apply_staff_overlay()
		_apply_tempo_plant(dt)
		_apply_mixamo_stop_pose(dt)
		_apply_gait_stop(dt)
		if not _apply_mantle_hands() and not _apply_cable_grip(dt) and not _apply_fishing_hands(dt) and not _apply_socket_hand() and not _apply_door_reach() and not _apply_crate_pose(dt):
			_update_wall_hand(dt)
		_stage_staff_palm()
		_draw_step_debug()
	# Native morph targets are kept; no replacement face or exported rest edits.
	var blink:=pow(maxf(0.0,cos(age*TAU/4.6)),80.0)
	for target in blink_targets:target[0].set_blend_shape_value(target[1],blink)
