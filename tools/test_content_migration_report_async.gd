extends SceneTree
## Guarded disposable report scan: parity, responsiveness, cache isolation and cancellation.
const Fixture = preload("res://tools/fixtures/ember_native_editor_test_fixture.gd")
const Report = preload("res://addons/ember_import/ember_content_migration_report.gd")
var _state: Dictionary

func _init() -> void:
	_state = Fixture.prepare(self)
	if _state.refused:
		quit.call_deferred(2)
		return
	_run.call_deferred()

func _run() -> void:
	var saved := Fixture.diagnostic_source(_state)
	if saved.is_empty(): quit(1); return
	var errors: Array[String] = []
	var packed := EmberVoxelPrefab.ensure_saved(Fixture.ID, 16.0, {}, true)
	if packed == null: errors.append("fixture prefab could not be built")
	var cached := ResourceLoader.load(saved.source) as EmberVoxelModelResource
	var title := cached.display_name
	cached.display_name = "Pending Inspector title"
	var expected := Report.build()
	if cached.display_name != "Pending Inspector title": errors.append("synchronous report overwrote unsaved Resource")
	var frames := [0]
	var heartbeat := func(): frames[0] += 1
	process_frame.connect(heartbeat)
	var job := Report.new()
	var result := await job.run(self)
	process_frame.disconnect(heartbeat)
	if result.is_empty() or result.get("domains") != expected.domains or result.get("totals") != expected.totals:
		errors.append("responsive scan changed the synchronous report")
	if frames[0] < 2: errors.append("scan blocked the frame loop")
	if cached.display_name != "Pending Inspector title": errors.append("responsive report overwrote unsaved Resource")
	var cancelled := Report.new()
	var cancelled_result := await cancelled.run(self, func(_done, _total, _label): cancelled.cancel())
	if not cancelled_result.is_empty(): errors.append("cancelled scan published partial results")
	var original := FileAccess.get_file_as_bytes(saved.source)
	var extra := cached.duplicate(true) as EmberVoxelModelResource
	extra.model_id = "zzz_async_report_fixture"
	ResourceSaver.save(extra, EmberVoxelCatalog.native_path(extra.model_id))
	var changed := Report.new()
	var changed_result := await changed.run(self, func(done, _total, _label):
		if done == 1:
			var file := FileAccess.open(saved.source, FileAccess.WRITE)
			file.store_buffer(original); file.store_string("\n"); file.close()
	)
	var restore := FileAccess.open(saved.source, FileAccess.WRITE)
	restore.store_buffer(original); restore.close()
	if not changed_result.is_empty() or changed.failure.is_empty(): errors.append("changed source published an obsolete report")
	# Change an already checked prefab while another source is being read.
	var prefab_path := EmberVoxelPrefab.prefab_path(Fixture.ID)
	var prefab_bytes := FileAccess.get_file_as_bytes(prefab_path)
	var prefab_changed := Report.new()
	var prefab_result := await prefab_changed.run(self, func(done, _total, _label):
		if done == 1:
			var file := FileAccess.open(prefab_path, FileAccess.READ_WRITE)
			file.seek_end(); file.store_string("\n"); file.close()
	)
	var restore_prefab := FileAccess.open(prefab_path, FileAccess.WRITE)
	restore_prefab.store_buffer(prefab_bytes); restore_prefab.close()
	if not prefab_result.is_empty() or prefab_changed.failure.is_empty(): errors.append("changed prefab published an obsolete report")
	var completed := [null]
	var started := Report.new()
	started.completed.connect(func(snapshot): completed[0] = snapshot)
	started.start(self)
	while completed[0] == null: await process_frame
	if completed[0].is_empty(): errors.append("signal-owned scan did not complete")
	started.dispose()
	cached.display_name = title
	if not Fixture.unchanged(saved): errors.append("scan changed source or poison JSON")
	if not errors.is_empty():
		printerr("FAIL responsive content report: ", "; ".join(errors)); quit(1); return
	print("PASS responsive content report: parity/frames/private cached source/cancel/stale source+prefab/signal/frozen files")
	quit(0)
