extends SceneTree
## Addressing/state contract on real profiles. User data only; no built-in writes.
const Preview=preload("res://addons/animation_workshop/preview.gd")
const Profile=preload("res://addons/animation_workshop/profile.gd")
const Action=preload("res://addons/animation_workshop/action.gd")
const Package=preload("res://addons/animation_workshop/package.gd")
const Exchange=preload("res://addons/animation_workshop/exchange.gd")
const Import=preload("res://addons/animation_workshop/character_import.gd")
var failures:Array[String]=[]
var events:Array=[]
var stage:Preview
var report:Dictionary={}
func _initialize():run.call_deferred()
func check(ok:bool,message:String):
	if not ok:failures.append(message);push_error(message)
func tick(dt:float):
	stage.skeleton.reset_bone_poses();stage.motion.advance(dt)
	stage.assignments._process_modification_with_delta(dt)
func fixture(source:AnimationLibrary)->AnimationLibrary:
	var library:=source.duplicate(true) as AnimationLibrary;var p:=Profile.read(library)
	p.id+="_attachments";p.title+=" · три крепления";p.loadout={}
	var definitions:={"staff":["back","chest",Vector3(0,.04,-.16),Vector3(0,0,.2)],"sword":["side","hips",Vector3(.17,-.05,0),Vector3(0,0,PI)],"dagger":["rear_belt","hips",Vector3(0,.02,-.13),Vector3(0,0,PI/2)]}
	for id in definitions:
		var spec:Array=definitions[id];var socket:String=spec[0]
		p.holsters[socket]={"bone":p.rig.roles[spec[1]],"title":socket,"frame":Transform3D(Basis.from_euler(spec[3]),spec[2])}
		p.items[id].stow=Transform3D(Basis.IDENTITY,Vector3(0,.025,0))
		p.loadout[id]={"grip":"right","holster":socket,"visible":true}
		for pair in [["draw","equip"],["stow","unequip"],["held","held"]]:
			var template:=library.get_animation("staff_"+pair[0]);var data:=Action.settings(template).duplicate(true)
			data.weapon=id;data.holster=socket;data.title=id+" · "+pair[0];data.next_stance=id+"_held" if pair[0]=="draw" else "@base" if pair[0]=="stow" else ""
			library.add_animation(id+"_"+pair[0],Action.configure_general(template,data))
	p.pickup_action="wave";library.set_meta(Profile.META,p)
	var two_hands:=Action.settings(library.get_animation("staff_guard")).duplicate(true)
	two_hands.hands=PackedStringArray(["left_arm","right_arm"])
	library.add_animation("two_hand_guard",Action.configure_general(library.get_animation("staff_guard"),two_hands))
	return library
func run():
	var output:=OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://attachments-check.json"
	for who in ["hoshi","mana"]:
		var source:=load("res://content/animation_workshop/"+who+".tres") as AnimationLibrary
		var original_hash:=FileAccess.get_sha256(source.resource_path)
		var library:=fixture(source)
		stage=Preview.new();root.add_child(stage);check(stage.open(library).is_empty(),who+" config")
		var rt=stage.assignments;rt.active=false;stage.motion.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		rt.marker_reached.connect(func(marker,id):events.append([marker,id]))
		check(rt.mounts.size()==3,"three simultaneous instances")
		var identities:={}
		for id in rt.mounts:identities[id]=rt.mounts[id].node.get_instance_id()
		stage.set_context(&"walk");tick(.01)
		var jumps:={}
		for id in ["staff","sword","dagger"]:
			var clip:=library.get_animation(id+"_draw");var at:=clip.get_marker_time(&"grip")
			check(rt.play(id+"_draw").is_empty(),id+" draw")
			check(not rt.play(("sword" if id=="staff" else "staff")+"_draw").is_empty(),"reject concurrent draw")
			tick(at*.4);rt.cancel();tick(.3)
			check(rt.active_id.is_empty(),"cancel before grip stays stowed")
			check(rt.play(id+"_draw").is_empty(),"redraw")
			tick(at+.001);check(rt.active_id==id,"addressed grip")
			check(rt.select_item(id,"right",rt.mounts[id].holster).is_empty() and rt.active_id==id,"select same held item is idempotent")
			jumps[id]={"mm":rt.handoff_error_mm,"degrees":rt.handoff_angle_deg}
			rt.cancel();tick(.3);check(rt.active_id==id,"cancel after grip keeps held")
			check(rt.mounts.size()==3,"other props survive selection")
			for other in identities:check(rt.mounts[other].node.get_instance_id()==identities[other],"stable instance "+other)
			for other in rt.mounts:
				if other==id:continue
				var binding:Dictionary=rt.profile.holsters[rt.mounts[other].holster]
				var expected:Transform3D=stage.skeleton.global_transform*stage.skeleton.get_bone_global_pose(stage.skeleton.find_bone(binding.bone))*binding.frame*rt.profile.items[other].stow.affine_inverse()
				check(rt.mounts[other].node.global_position.distance_to(expected.origin)<.000001,"unaddressed item stays on its socket")
			check(rt.play(&"wave").is_empty(),"free left hand while walking")
			rt.cancel();tick(.3)
			if id=="staff":
				rt.set_context(&"walk",PackedStringArray(["left_arm"]))
				check(not rt.play(&"two_hand_guard").is_empty(),"explicit second-hand reservation")
				rt.set_context(&"walk")
				var impact:=library.get_animation("staff_cast").get_marker_time(&"impact")
				check(rt.play(&"staff_cast").is_empty(),"cast starts")
				tick(impact*.4);rt.cancel();tick(.3)
				check(events.filter(func(e):return str(e[0])=="impact").is_empty(),"cancel suppresses impact")
				check(rt.play(&"staff_cast").is_empty(),"cast restarts")
				tick(library.get_animation("staff_cast").length+.01);tick(.1)
				check(events.filter(func(e):return str(e[0])=="impact").size()==1,"impact once")
			check(rt.play(id+"_stow").is_empty(),"stow")
			var release:=library.get_animation(id+"_stow").get_marker_time(&"release")
			tick(release*.4);rt.cancel();tick(.3);check(rt.active_id==id,"cancel before release keeps held")
			check(rt.play(id+"_stow").is_empty(),"restow")
			tick(release+.001);rt.cancel();tick(.3);check(rt.active_id.is_empty(),"cancel after release keeps stowed")
			check(rt.stance.is_empty(),"release returns to base")
		# One marker belongs to one addressed item; no replay after cancellation.
		for id in ["staff","sword","dagger"]:
			check(events.filter(func(e):return str(e[0])=="grip" and str(e[1])==id+"_draw").size()==1,"grip exactly once "+id)
			check(events.filter(func(e):return str(e[0])=="release" and str(e[1])==id+"_stow").size()==1,"release exactly once "+id)
		rt.set_context(&"walk",PackedStringArray(["right_arm"]));check(not rt.play(&"staff_draw").is_empty(),"right conflict")
		check(rt.play(&"wave").is_empty(),"left stays free")
		rt.set_context(&"walk",PackedStringArray(["left_arm","right_arm"]));tick(.3);check(rt.actions.is_empty(),"both occupied cancel")
		rt.set_context(&"walk")
		# Existing library is unaffected; optional game binding uses authoritative equipped ID.
		rt.profile.items.staff.equipment_item="game_staff"
		rt.sync_equipment("");check(not rt.play(&"staff_draw").is_empty(),"unequipped mapped prop rejected")
		rt.sync_equipment("game_staff");check(rt.play(&"staff_draw").is_empty(),"equipped mapped prop allowed")
		tick(library.get_animation("staff_draw").get_marker_time(&"grip")+.001)
		rt.sync_equipment("game_sword");tick(.3);check(rt.active_id.is_empty(),"equipment replacement cancels/stows")
		var file:=output.get_base_dir().path_join(who+"-attachments.tres")
		check(ResourceSaver.save(library,file)==OK,"save fixture")
		var reopen:=ResourceLoader.load(file,"AnimationLibrary",ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
		check(Profile.validate(reopen,stage.skeleton).is_empty(),"reopen validation")
		check(Profile.read(reopen).loadout.size()==3 and Profile.read(reopen).items.dagger.stow==Profile.read(library).items.dagger.stow,"mounts/anchors persisted")
		var decoded:Dictionary=Package.decode(Package.encode(Profile.read(library)))
		check(decoded==Profile.read(library),"package profile roundtrip")
		var migrated:=Profile.migrate(source);check(Profile.validate(migrated.library,stage.skeleton).is_empty(),"old library compatible")
		check(FileAccess.get_sha256(source.resource_path)==original_hash,"built-in unchanged")
		report[who]={"fixture":file,"handoffs_unmodified_source_clips":jumps,"instances":rt.mounts.size()}
		stage.queue_free();await process_frame;events.clear()
	await positive_contacts(output.get_base_dir())
	report.errors=failures;FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify(report," "))
	print("ATTACHMENTS ",JSON.stringify(report));quit(0 if failures.is_empty() else 1)

func positive_contacts(directory:String):
	# Explicitly simple authoring rig. Contact keys move the hand to the unchanged
	# named socket; the prop/socket is never adjusted to make the test pass.
	var rig:=Node3D.new();rig.name="ContactRig"
	var sk:=Skeleton3D.new();sk.name="Skeleton";rig.add_child(sk);sk.owner=rig
	for name in ["hips","chest","rightHand","leftHand"]:sk.add_bone(name)
	sk.set_bone_parent(1,0);sk.set_bone_parent(2,1);sk.set_bone_parent(3,1)
	for index in 4:sk.set_bone_rest(index,Transform3D(Basis.IDENTITY,[Vector3(0,1,0),Vector3(0,.4,0),Vector3(.4,0,0),Vector3(-.4,0,0)][index]))
	var motion:=AnimationPlayer.new();motion.name="Motion";rig.add_child(motion);motion.owner=rig
	var rest:={}
	for index in 4:rest[String(sk.get_bone_name(index))]=sk.get_bone_rest(index)
	# A small real skin keeps the rig standard glTF/Blender-compatible too.
	var box:=BoxMesh.new();box.size=Vector3(.25,.35,.12);var arrays:=box.surface_get_arrays(0)
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size():vertices[i]+=Vector3(0,1.18,0)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	var weights:=PackedFloat32Array();var joints:=PackedInt32Array()
	for i in vertices.size():weights.append_array(PackedFloat32Array([1,0,0,0]));joints.append_array(PackedInt32Array([0,0,0,0]))
	arrays[Mesh.ARRAY_WEIGHTS]=weights;arrays[Mesh.ARRAY_BONES]=joints
	var skin:=Skin.new()
	for i in 4:skin.add_bind(i,sk.get_bone_global_rest(i).affine_inverse())
	var torso:=MeshInstance3D.new();torso.name="RigReference";var skin_mesh:=ArrayMesh.new();skin_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);torso.mesh=skin_mesh;torso.skin=skin;torso.skeleton=^"../Skeleton";rig.add_child(torso);torso.owner=rig
	for index in 4:
		var attachment:=BoneAttachment3D.new();attachment.bone_idx=index;sk.add_child(attachment);attachment.owner=rig
		var mesh:=MeshInstance3D.new();var sphere:=SphereMesh.new();sphere.radius=.025;sphere.height=.05;mesh.mesh=sphere;attachment.add_child(mesh);mesh.owner=rig
	var packed:=PackedScene.new();packed.pack(rig);var rig_path:=directory.path_join("contact-rig.tscn");check(ResourceSaver.save(packed,rig_path)==OK,"save simple rig")
	var lib:=AnimationLibrary.new();var p:={"version":1,"id":"attachment_contact_examples","title":"Контакты · простой проверочный риг","scene":rig_path,"contexts":{"stand":"idle","walk":"idle"},"rig":{"roles":{"hips":"hips","chest":"chest","rightHand":"rightHand","leftHand":"leftHand"},"groups":{"all":PackedStringArray(["hips","chest","rightHand","leftHand"]),"right_arm":PackedStringArray(["rightHand"]),"left_arm":PackedStringArray(["leftHand"]),"legs":PackedStringArray(),"upper":PackedStringArray(["chest","rightHand","leftHand"]),"head":PackedStringArray()},"rest":rest},"grips":{"right":{"bone":"rightHand","frame":Transform3D(Basis.from_euler(Vector3(.2,0,0)),Vector3(.02,0,0)),"title":"Ладонь"}},"holsters":{},"items":{},"loadout":{}}
	var idle:=Animation.new();idle.length=1.;idle.loop_mode=Animation.LOOP_LINEAR;lib.add_animation("idle",idle)
	var points:={"staff":["back","chest",Vector3(0,0,-.2),Vector3(0,0,.2)],"sword":["side","hips",Vector3(.2,0,0),Vector3(0,0,PI)],"dagger":["rear_belt","hips",Vector3(0,.05,-.16),Vector3(0,0,PI/2)]}
	for id in points:
		var spec:Array=points[id];var mount:=Transform3D(Basis.from_euler(spec[3]),spec[2])
		p.holsters[spec[0]]={"bone":spec[1],"frame":mount,"title":spec[0]}
		p.items[id]={"title":id,"scene":"res://content/animation_workshop/"+id+".tscn","primary":Transform3D.IDENTITY,"stow":Transform3D(Basis.from_euler(Vector3(0,.15,0)),Vector3(0,.03,0))}
		p.loadout[id]={"grip":"right","holster":spec[0]}
		var socket_world:Transform3D=sk.get_bone_global_rest(sk.find_bone(spec[1]))*mount
		var hand:Transform3D=sk.get_bone_global_rest(1).affine_inverse()*socket_world*p.items[id].stow.affine_inverse()*p.items[id].primary*p.grips.right.frame.affine_inverse()
		var held:=Transform3D(Basis.IDENTITY,Vector3(.3,.05,-.25))
		for kind in ["draw","stow","held"]:
			var clip:=Animation.new();clip.length=1.
			var pos:=clip.add_track(Animation.TYPE_POSITION_3D);clip.track_set_path(pos,^"Skeleton:rightHand")
			var rot:=clip.add_track(Animation.TYPE_ROTATION_3D);clip.track_set_path(rot,^"Skeleton:rightHand")
			for row in ([[0.,sk.get_bone_rest(2)],[.4,hand],[.6,hand],[1.,held]] if kind=="draw" else [[0.,held],[.4,hand],[.6,hand],[1.,sk.get_bone_rest(2)]] if kind=="stow" else [[0.,held],[1.,held]]):
				clip.position_track_insert_key(pos,row[0],row[1].origin);clip.rotation_track_insert_key(rot,row[0],row[1].basis.get_rotation_quaternion())
			if kind!="held":clip.add_marker(&"grip" if kind=="draw" else &"release",.5)
			else:clip.loop_mode=Animation.LOOP_LINEAR
			clip=Action.configure_general(clip,{"title":id+" "+kind,"role":"stance" if kind=="held" else "action","slot":"held" if kind=="held" else "equip" if kind=="draw" else "unequip","bones":PackedStringArray(["rightHand"]),"weapon":id,"grip":"right","holster":spec[0],"fade_in":0.,"fade_out":0.,"next_stance":id+"_held" if kind=="draw" else "@base" if kind=="stow" else ""})
			lib.add_animation(id+"_"+kind,clip)
	lib.set_meta(Profile.META,p);rig.free()
	stage=Preview.new();root.add_child(stage);check(stage.open(lib).is_empty(),"open contact rig")
	stage.assignments.active=false;stage.motion.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var measured:={}
	for id in points:
		check(stage.assignments.play(id+"_draw").is_empty(),"contact draw "+id);tick(.499);tick(.002)
		var entry:={"grip_mm":stage.assignments.handoff_error_mm,"grip_degrees":stage.assignments.handoff_angle_deg}
		check(entry.grip_mm<.01 and entry.grip_degrees<.05,"authored contact "+id)
		tick(.5);check(stage.assignments.play(id+"_stow").is_empty(),"contact stow "+id);tick(.499);tick(.002)
		entry.release_mm=stage.assignments.handoff_error_mm;entry.release_degrees=stage.assignments.handoff_angle_deg
		check(entry.release_mm<.01 and entry.release_degrees<.05,"authored release "+id);tick(.5);measured[id]=entry
	var file:=directory.path_join("contact-examples.tres");check(ResourceSaver.save(lib,file)==OK,"save contact examples")
	report.positive_contacts={"library":file,"results":measured}
	stage.queue_free();await process_frame
