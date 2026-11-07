extends SceneTree
const Preview=preload("res://addons/animation_workshop/preview.gd")
const Profile=preload("res://addons/animation_workshop/profile.gd")
const Action=preload("res://addons/animation_workshop/action.gd")
var a:Preview
var b:Preview
var snapshots:={}
var errors:=[]
var results:=[]
func _initialize():run.call_deferred()
func check(value:bool,message:String):
 if not value:errors.append(message);push_error(message)
func snapshot(key:String,sk:Skeleton3D):
 var values:=[]
 for bone in sk.get_bone_count():values.append(sk.get_bone_global_pose(bone))
 snapshots[key]=values
func frames(count:int):
 for frame in count:
  a.motion.advance(1.0/60);b.motion.advance(1.0/60)
  await process_frame
func run():
 for id in ["hoshi","mana"]:
  var library:=load("res://content/animation_workshop/"+id+".tres") as AnimationLibrary
  a=Preview.new();b=Preview.new();root.add_child(a);root.add_child(b)
  check(a.open(library).is_empty(),"open "+id);check(b.open(library).is_empty(),"open baseline")
  a.motion.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL;b.motion.callback_mode_process=a.motion.callback_mode_process
  a.skeleton.skeleton_updated.connect(snapshot.bind("a",a.skeleton));b.skeleton.skeleton_updated.connect(snapshot.bind("b",b.skeleton))
  a.set_context(&"walk");b.set_context(&"walk");await frames(30)
  var data:={"id":id,"weapons":[],"off_mask_mm":0.0,"phase_error_s":0.0,"correctives":a.avatar.pcor.size()}
  for item in ["staff","dagger"]:
   check(a.assignments.play(item+"_draw").is_empty(),"draw starts");check(b.assignments.play(item+"_draw").is_empty(),"baseline draw")
   await frames(80)
   check(a.assignments.attached,"attached after grip");check(not a.assignments.stance.is_empty(),"held stance active")
   var handoff:=a.assignments.handoff_error_mm
   check(a.assignments.play(&"wave").is_empty(),"wave while held")
   var mask:PackedStringArray=Action.settings(library.get_animation("wave")).bones
   for frame in 120:
    await frames(1)
    for bone in a.skeleton.get_bone_count():
     if a.skeleton.get_bone_name(bone) in mask:continue
     data.off_mask_mm=maxf(data.off_mask_mm,snapshots.a[bone].origin.distance_to(snapshots.b[bone].origin)*1000)
    data.phase_error_s=maxf(data.phase_error_s,absf(a.motion.current_animation_position-b.motion.current_animation_position))
   check(a.assignments.contact_error_mm<.01,"held contact")
   check(a.assignments.play(item+"_stow").is_empty(),"stow starts");check(b.assignments.play(item+"_stow").is_empty(),"baseline stow")
   await frames(80);check(not a.assignments.attached,"release fired");check(a.assignments.stance.is_empty(),"returned to base")
   data.weapons.append({"type":item,"grip_mm":handoff,"release_mm":a.assignments.handoff_error_mm})
  check(not a.assignments.play(&"full_step").is_empty(),"full body rejected on walk")
  a.set_context(&"stand");b.set_context(&"stand")
  check(a.assignments.play(&"full_step").is_empty(),"full body accepted standing")
  await frames(20);a.assignments.cancel();await frames(20);check(a.assignments.actions.is_empty(),"cancellation completed")
  a.assignments.set_context(&"stand",PackedStringArray(["left_arm"]))
  check(not a.assignments.play(&"wave").is_empty(),"occupied hand rejected")
  a.assignments.set_context(&"stand")
  check(a.assignments.play(&"wave").is_empty(),"wave starts");check(not a.assignments.play(&"wave").is_empty(),"equal priority overlap rejected")
  await frames(120)
  check(data.off_mask_mm<.001,"off-mask bones unchanged");check(data.phase_error_s<.000001,"locomotion phase unchanged")
  var file:String="user://general-workshop-check-"+id+".tres";check(ResourceSaver.save(library,file)==OK,"save")
  var reload:=ResourceLoader.load(file,"AnimationLibrary",ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
  check(Profile.validate(reload,a.skeleton).is_empty(),"reload validation");check(reload.get_animation("staff_draw").has_marker(&"grip"),"marker persisted")
  DirAccess.remove_absolute(file)
  results.append(data);a.queue_free();b.queue_free();await process_frame
 var output:={"errors":errors,"results":results}
 FileAccess.open(OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://animation-workshop-runtime-check.json",FileAccess.WRITE).store_string(JSON.stringify(output," "))
 print("GENERAL_RUNTIME ",JSON.stringify(output));quit(0 if errors.is_empty() else 1)

