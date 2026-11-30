extends "res://world_look/ember_local_water_ripples.gd"

var threaded := false
var _job_id := -1
var _observer := Vector2.ZERO
var _observer_inlets := PackedVector2Array()
var _commands: Array[Array] = []
var _pending: Array[Array] = []
var _result := PackedByteArray()

func update_observer(at:Vector2) -> void:
	_observer = at
	if not threaded: super.update_observer(at)

func set_simulated_inlets(points: PackedVector2Array) -> void:
	_observer_inlets = points
	if not threaded: super.set_simulated_inlets(points)

func impulse(point:Vector2,amplitude:float,surface_level:=INF) -> void:
	if threaded: _commands.append([0,point,amplitude,surface_level])
	else: super.impulse(point,amplitude,surface_level)

func push_at(center:Vector2,heading:Vector2,immersion:float,impulse_strength:float,surface_level:=INF) -> void:
	if threaded: _commands.append([1,center,heading,immersion,impulse_strength,surface_level])
	else: super.push_at(center,heading,immersion,impulse_strength,surface_level)

func emit_downstream(center:Vector2,heading:Vector2,width:float,amplitude:float,level:float) -> void:
	if threaded: _commands.append([2,center,heading,width,amplitude,level])
	else: super.emit_downstream(center,heading,width,amplitude,level)

func advance() -> void:
	if threaded: _queue(false)
	else: super.advance()

func clear() -> void:
	if threaded: _queue(true)
	else: super.clear()

func publish() -> void:
	if threaded: poll()
	else: super.publish()

func _queue(clear_field:bool) -> void:
	_pending.append([_observer,_commands,clear_field,_observer_inlets])
	_commands = []
	_start_pending()

func _start_pending() -> void:
	if _job_id!=-1 or _pending.is_empty(): return
	var batch := _pending
	_pending = []
	_job_id = WorkerThreadPool.add_task(_run_batch.bind(batch),false,"Local water waves")

func _run_batch(batch:Array[Array]) -> void:
	for step in batch:
		super.set_simulated_inlets(step[3])
		super.update_observer(step[0])
		for event:Array in step[1]:
			match event[0]:
				0: super.impulse(event[1],event[2],event[3])
				1: super.push_at(event[1],event[2],event[3],event[4],event[5])
				2: super.emit_downstream(event[1],event[2],event[3],event[4],event[5])
		if step[2]: super.clear()
		else: super.advance()
	_result = height.to_byte_array()

func poll() -> void:
	if _job_id==-1 or not WorkerThreadPool.is_task_completed(_job_id): return
	_finish(true)
	_start_pending()

func _finish(show:bool) -> void:
	WorkerThreadPool.wait_for_task_completion(_job_id)
	_job_id = -1
	if show:
		wave_texture.update(Image.create_from_data(size.x,size.y,false,Image.FORMAT_RF,_result))
	_result = PackedByteArray()

func drain(show:bool) -> void:
	while _job_id!=-1 or not _pending.is_empty():
		_start_pending()
		_finish(show)
