extends SceneTree
const Preparation=preload("res://scripts/ember_detail_preparation.gd")
class ReadyWorld extends Node3D:
 func is_world_preparation_complete()->bool:return true
class ScatterHost extends Node:
 var _detail_priority_pending:=false
var progressed:=false
func queued_job(context:RefCounted,host:Node)->void:
 progressed=await context.wait_for_turn(host)
func _initialize()->void:
 var world=ReadyWorld.new();root.add_child(world)
 var projection=Node3D.new();world.add_child(projection)
 var host=ScatterHost.new();world.add_child(host)
 var context=Preparation.new();context.projection_ref=weakref(projection)
 queued_job(context,host)
 # A real caller obeys available(), yet can spend the complete shared allowance.
 # Queued scatter must get a turn without increasing that allowance.
 var began=Time.get_ticks_usec()
 while context.available():pass
 context._foreground_frame=Engine.get_process_frames()
 context._foreground_us=Time.get_ticks_usec()-began
 context._poll_budget_waiters()
 var data={"pass":progressed,"queued_job_resumed":progressed,"foreground_us":context._foreground_us,"budget_us":context.frame_budget_us()}
 print("DETAIL_BUDGET_FAIRNESS ",JSON.stringify(data))
 context._release();world.free();quit(0 if progressed else 1)
