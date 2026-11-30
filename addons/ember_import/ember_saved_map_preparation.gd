@tool
extends Node
## One background bake queue for saved maps, using the existing validated CLI.
## Never runs game simulation or writes authored scenes/resources.
const Bundle = preload("res://scripts/prototypes/ember_terrain_prepared_bundle.gd")
signal status_changed(message: String, failed: bool)
signal finished(source: String, report: Dictionary)
var _pending: Dictionary = {}
var _active := ""
var _pid := -1
var _report := ""
var _log := ""
var _due := 0
var _started := 0
var _report_stamp := 0
var _poll_due := 0

const WORKER_TIMEOUT_MS := 300000
const WORKER_IPC_GUARD := "--ember-library-check=foliage-preparation"

static func _worker_args(source: String, output: String, report: String, log_path: String) -> PackedStringArray:
	return ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", log_path,
		"--script", "res://tools/prepare_grass_positions.gd", "--",
		"--source=" + source, "--output=" + output, "--report=" + report, WORKER_IPC_GUARD]

static func prepare_for_export(source: String) -> Dictionary:
	var output := ProjectSettings.globalize_path(Bundle.map_root(source))
	var ticket := "%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var report_path := ProjectSettings.globalize_path("user://ember-map-preparation/export-" + ticket + ".json")
	if DirAccess.make_dir_recursive_absolute(report_path.get_base_dir()) != OK:
		return {"error": "Cannot create foliage preparation log directory"}
	var log_path := report_path.get_base_dir().path_join("export-" + source.sha256_text() + ".log")
	var args := _worker_args(source, output, report_path, log_path)
	args.append("--for-export")
	var pid := OS.create_process(OS.get_executable_path(), args, false)
	if pid < 0:
		return {"error": "Cannot start foliage worker"}
	var deadline := Time.get_ticks_msec() + WORKER_TIMEOUT_MS
	var report_stamp := 0
	while OS.is_process_running(pid):
		var stamp := FileAccess.get_modified_time(report_path) if FileAccess.file_exists(report_path) else 0
		if stamp > report_stamp:
			report_stamp = stamp
			deadline = Time.get_ticks_msec() + WORKER_TIMEOUT_MS
		if Time.get_ticks_msec() >= deadline:
			OS.kill(pid)
			return {"error": "Foliage preparation timed out", "log": log_path}
		OS.delay_msec(100)
	var report: Variant = JSON.parse_string(FileAccess.get_file_as_string(report_path)) if FileAccess.file_exists(report_path) else null
	if FileAccess.file_exists(report_path):
		DirAccess.remove_absolute(report_path)
	if not report is Dictionary or report.get("state") not in ["ready", "skipped", "failed"]:
		return {"error": "Foliage worker did not complete", "log": log_path}
	report.log = log_path
	return report

func request(source: String) -> void:
	if not source.begins_with("res://") or source.get_extension() not in ["tscn","scn"]: return
	var packed := load(source) as PackedScene
	if packed == null: return
	if not _has_map(packed.get_state(),{}): return
	_pending[source] = true # Save bursts coalesce; a second save during work is rerun.
	_due = Time.get_ticks_msec() + 750
	set_process(true)

func _has_map(state:SceneState,seen:Dictionary)->bool:
	if state==null or seen.has(state.get_instance_id()):return false
	seen[state.get_instance_id()]=true
	for i in state.get_node_count():
		for j in state.get_node_property_count(i):
			if state.get_node_property_name(i,j)!=&"script":continue
			var script:Variant=state.get_node_property_value(i,j)
			while script is Script:
				if script.resource_path=="res://scripts/ember_map_loader.gd":return true
				script=script.get_base_script()
		var instance:=state.get_node_instance(i)
		if instance!=null and _has_map(instance.get_state(),seen):return true
	return _has_map(state.get_base_scene_state(),seen)

func _process(_delta: float) -> void:
	if _pid > 0:
		if OS.is_process_running(_pid):
			var now:=Time.get_ticks_msec()
			if now<_poll_due:return
			_poll_due=now+500
			var stamp:=FileAccess.get_modified_time(_report) if FileAccess.file_exists(_report) else 0
			if stamp>_report_stamp:_report_stamp=stamp;_started=now
			# Bound a stalled job, not the total size of a valid world bake.
			if now-_started<WORKER_TIMEOUT_MS:return
			OS.kill(_pid)
		_pid = -1
		var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(_report)) if FileAccess.file_exists(_report) else null
		if FileAccess.file_exists(_report): DirAccess.remove_absolute(_report)
		if not result is Dictionary or result.get("state")=="working": result = {"error":"Подготовка прервана; подробности: " + _log}
		if not _pending.has(_active):
			var failed: bool = not str(result.get("error", "Missing result")).is_empty()
			status_changed.emit("Не удалось подготовить растения: " + str(result.get("error", "Missing result")) if failed else "Размещения растений подготовлены.",failed)
			finished.emit(_active,result)
		_active = ""
	if _pending.is_empty(): set_process(false); return
	if Time.get_ticks_msec() < _due: return
	_active = str(_pending.keys()[0]); _pending.erase(_active)
	var output := ProjectSettings.globalize_path(Bundle.map_root(_active))
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		status_changed.emit("Не удалось создать папку подготовки растений.",true)
		finished.emit(_active,{"error":"Cannot create output directory"}); _active = ""; return
	# Report names are unique to this process/job; never mistake an old success
	# for a crashed worker. Logs survive for diagnosis, outputs use atomic records.
	var ticket := "%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	_report = ProjectSettings.globalize_path("user://ember-map-preparation/"+ticket+".json")
	DirAccess.make_dir_recursive_absolute(_report.get_base_dir())
	_log = _report.get_base_dir().path_join(_active.sha256_text()+".log")
	_pid = OS.create_process(OS.get_executable_path(), _worker_args(_active, output, _report, _log), false)
	_started = Time.get_ticks_msec();_report_stamp=0;_poll_due=0
	if _pid < 0:
		status_changed.emit("Не удалось запустить подготовку растений.",true)
		finished.emit(_active,{"error":"Cannot start worker"}); _active = ""
	else: status_changed.emit("Карта сохранена. Растения готовятся в фоне…",false)

func _exit_tree() -> void:
	if _pid > 0 and OS.is_process_running(_pid): OS.kill(_pid)
	_pid = -1
	if FileAccess.file_exists(_report): DirAccess.remove_absolute(_report)
