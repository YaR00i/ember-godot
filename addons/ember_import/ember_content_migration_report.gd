@tool
class_name EmberContentMigrationReport
extends RefCounted
## Read-only G1/G2 inventory. It measures canonical ownership and derived-data
## health without creating Resources, rebuilding prefabs or touching JOI files.

const VoxelCatalog = preload("res://scripts/ember_voxel_catalog.gd")
const VoxelPrefab = preload("res://scripts/ember_voxel_prefab.gd")
const ActionCatalog = preload("res://scripts/ember_action_catalog.gd")
const ActionStore = preload("res://addons/ember_import/ember_action_script_store.gd")
const DialogueCatalog = preload("res://scripts/ember_dialogue_catalog.gd")
const DialogueStore = preload("res://addons/ember_import/ember_dialogue_store.gd")
const ItemCatalog = preload("res://scripts/ember_item_catalog.gd")
const ItemStore = preload("res://addons/ember_import/ember_item_store.gd")
const ShopCatalog = preload("res://scripts/ember_shop_catalog.gd")
const ShopStore = preload("res://addons/ember_import/ember_shop_store.gd")
const VnAssets = preload("res://scripts/ember_vn_assets.gd")
const DOMAIN_ORDER := ["voxel", "action", "dialogue", "item", "shop", "vn"]


static func build() -> Dictionary:
	var started := Time.get_ticks_msec()
	var domains := _document_domains()
	domains["voxel"] = _voxel_domain()
	return _finish_report(domains, started)


static func _document_specs() -> Array[Dictionary]:
	return [
		{"kind": "action", "ids": ActionCatalog.ids, "owner": ActionCatalog.owner, "document": ActionStore.document, "validation": ActionStore.validation_errors},
		{"kind": "dialogue", "ids": DialogueCatalog.ids, "owner": DialogueCatalog.owner, "document": DialogueStore.document, "validation": DialogueStore.graph_validation_errors},
		{"kind": "item", "ids": ItemCatalog.ids, "owner": ItemCatalog.owner, "document": ItemStore.document, "validation": ItemStore.validation_errors},
		{"kind": "shop", "ids": ShopCatalog.ids, "owner": ShopCatalog.owner, "document": ShopStore.document, "validation": ShopStore.validation_errors},
	]


static func _document_domains() -> Dictionary:
	var domains := {}
	for spec in _document_specs():
		domains[spec.kind] = _document_domain(spec.ids.call(), spec.owner, spec.document, spec.validation)
	domains["vn"] = _vn_domain()
	return domains


static func _finish_report(domains: Dictionary, started: int) -> Dictionary:
	var totals := _empty_counts()
	for raw_domain in domains.values():
		var domain: Dictionary = raw_domain
		_add_counts(totals, domain.get("counts", {}))
	return {
		"schema": 1,
		"generated_unix": int(Time.get_unix_time_from_system()),
		"duration_ms": Time.get_ticks_msec() - started,
		"totals": totals,
		"domains": domains,
	}


signal completed(report: Dictionary)

var cancelled := false
var failure := ""
var _sources_unchanged := true
var _prepared_source: Dictionary = {}
var _validation_scripts: Array[Script] = []
var _worker_task := -1
var _read_path := ""
var _prepared_references: Dictionary = {}
var _current_fingerprint := ""

func cancel() -> void:
	cancelled = true


func dispose() -> void:
	cancel()
	if _worker_task >= 0: _join_worker(_worker_task)
	# Drain completed engine loads without blocking on an in-progress request.
	if not _read_path.is_empty() and ResourceLoader.load_threaded_get_status(_read_path) == ResourceLoader.THREAD_LOAD_LOADED:
		ResourceLoader.load_threaded_get(_read_path)
		_read_path = ""
	_prepared_source.clear()


func _worker_busy(task: int) -> bool:
	return _worker_task == task and not WorkerThreadPool.is_task_completed(task)


func _join_worker(task: int) -> void:
	if _worker_task != task: return
	WorkerThreadPool.wait_for_task_completion(task)
	_worker_task = -1


func start(tree: SceneTree, progress := Callable()) -> void:
	completed.emit(await run(tree, progress))


func run(tree: SceneTree, progress := Callable()) -> Dictionary:
	var started := Time.get_ticks_msec()
	# Resolve dynamic validation leaves on the main thread and keep them alive.
	# Workers only read an already loaded script and their private source.
	for path in ["res://scripts/ember_voxel_model_resource.gd", "res://scripts/ember_voxel_prop.gd", "res://scripts/ember_external_mesh_surface.gd", "res://scripts/ember_voxel_material_profiles.gd", "res://scripts/ember_tree_surface.gd", "res://scripts/ember_voxel_solid_surface.gd"]:
		_validation_scripts.append(load(path))
	var paths := _source_paths()
	var reference_task := WorkerThreadPool.add_task(_prepare_references)
	_worker_task = reference_task
	while _worker_busy(reference_task): await tree.process_frame
	_join_worker(reference_task)
	if cancelled: return {}
	var references := _prepared_references
	var by_id := {}
	var fingerprints := {}
	var counts := _voxel_counts()
	for index in paths.size():
		if cancelled: return {}
		if progress.is_valid(): progress.call(index, paths.size(), str(paths[index]).get_file())
		var fingerprint := await _read_fingerprint(tree, paths[index])
		if cancelled: return {}
		fingerprints[paths[index]] = fingerprint
		var source := await _read(tree, paths[index]) as EmberVoxelModelResource
		if cancelled: return {}
		if source == null or source.model_id.strip_edges().is_empty(): continue
		var model_id := source.model_id
		var preparation := WorkerThreadPool.add_task(_prepare_source.bind(source))
		_worker_task = preparation
		while _worker_busy(preparation): await tree.process_frame
		_join_worker(preparation)
		if cancelled: return {}
		var definition: Dictionary = _prepared_source.definition
		var packed: PackedScene
		var prefab_path := VoxelPrefab.prefab_path(model_id)
		if "surface" not in source.tags: fingerprints[prefab_path] = _prepared_source.prefab_fingerprint
		if "surface" not in source.tags and ResourceLoader.exists(prefab_path):
			packed = await _read(tree, prefab_path) as PackedScene
		if cancelled: return {}
		var entry := _voxel_entry(model_id, source, definition, packed, references, counts, _prepared_source)
		_prepared_source.clear()
		by_id[model_id] = entry
		# Release each private resource before continuing; no library-sized cache.
		source = null; packed = null; definition.clear()
		await tree.process_frame
	if cancelled: return {}
	var domains := await _document_domains_incremental(tree, progress)
	if cancelled: return {}
	var task := WorkerThreadPool.add_task(_check_sources.bind(fingerprints.duplicate()))
	_worker_task = task
	while _worker_busy(task): await tree.process_frame
	_join_worker(task)
	if cancelled: return {}
	if not _sources_unchanged or _source_paths() != paths:
		failure = "Исходники изменились во время проверки. Запусти проверку снова."
		return {}
	var entries: Array[Dictionary] = []
	for entry in by_id.values(): entries.append(entry)
	domains["voxel"] = _finish_voxel_domain(entries, counts, references)
	if progress.is_valid(): progress.call(paths.size(), paths.size(), "Готово")
	return _finish_report(domains, started)


func _document_domains_incremental(tree: SceneTree, progress: Callable) -> Dictionary:
	var domains := {}
	for spec in _document_specs():
		if cancelled: return {}
		var ids: Array[String] = spec.ids.call()
		var entries: Array[Dictionary] = []
		var counts := _empty_counts()
		var slice_started := Time.get_ticks_usec()
		for index in ids.size():
			if cancelled: return {}
			if progress.is_valid(): progress.call(index, ids.size(), "Каталог " + str(spec.kind) + " · " + ids[index])
			var entry := _document_entry(ids[index], spec.owner, spec.document, spec.validation)
			entries.append(entry)
			_count_entry(counts, str(entry.owner), entry.errors)
			if Time.get_ticks_usec() - slice_started >= 2000:
				await tree.process_frame
				slice_started = Time.get_ticks_usec()
		domains[spec.kind] = {"entries": entries, "counts": counts}
		await tree.process_frame
	if cancelled: return {}
	if progress.is_valid(): progress.call(0, 1, "Каталог VN")
	domains["vn"] = _vn_domain()
	await tree.process_frame
	return domains


func _prepare_references() -> void:
	_prepared_references = _voxel_references()


func _prepare_fingerprint(path: String) -> void:
	_current_fingerprint = _fingerprint(path)


func _read_fingerprint(tree: SceneTree, path: String) -> String:
	var task := WorkerThreadPool.add_task(_prepare_fingerprint.bind(path))
	_worker_task = task
	while _worker_busy(task): await tree.process_frame
	_join_worker(task)
	return _current_fingerprint


func _prepare_source(source: EmberVoxelModelResource) -> void:
	# Only this job owns the loaded source. No nodes, physics or shared cache writes.
	var definition := source.to_definition(true)
	_prepared_source = {
		"definition": definition,
		"errors": source.validation_errors(),
		"signature": VoxelPrefab.source_signature(source.model_id, definition),
		"prefab_fingerprint": _fingerprint(VoxelPrefab.prefab_path(source.model_id)) if "surface" not in source.tags else "",
	}


static func _fingerprint(path: String) -> String:
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""


func _check_sources(fingerprints: Dictionary) -> void:
	# Private CPU/file work only; the result is read after the task is joined.
	for path in fingerprints:
		if _fingerprint(path) != fingerprints[path]:
			_sources_unchanged = false
			return


func _read(tree: SceneTree, path: String) -> Resource:
	var err := ResourceLoader.load_threaded_request(path, "", false, ResourceLoader.CACHE_MODE_IGNORE)
	if err != OK: return null
	_read_path = path
	while not _read_path.is_empty() and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await tree.process_frame
	if _read_path.is_empty(): return null
	_read_path = ""
	# Drain the single outstanding engine request even when cancelled.
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_LOADED: return null
	var resource := ResourceLoader.load_threaded_get(path)
	return null if cancelled else resource


static func filtered_entries(
	report: Dictionary,
	domain_filter := "all",
	state_filter := "all",
	query := "",
) -> Array[Dictionary]:
	## Read-only projection for editor dashboards. Filters never mutate the
	## inventory or its source catalogs.
	var result: Array[Dictionary] = []
	var domains: Dictionary = report.get("domains", {})
	var normalized_query := query.strip_edges().to_lower()
	for domain_name in DOMAIN_ORDER:
		if domain_filter != "all" and domain_filter != domain_name:
			continue
		var domain: Dictionary = domains.get(domain_name, {})
		for raw_entry in domain.get("entries", []):
			var entry: Dictionary = (raw_entry as Dictionary).duplicate(true)
			entry["domain"] = domain_name
			if not _matches_state_filter(entry, state_filter):
				continue
			if not normalized_query.is_empty() and not _entry_search_text(entry).contains(normalized_query):
				continue
			result.append(entry)
	return result


static func _matches_state_filter(entry: Dictionary, state_filter: String) -> bool:
	match state_filter:
		"native", "legacy":
			return str(entry.get("owner", "")) == state_filter
		"attention":
			return entry_needs_attention(entry)
		"scene_used":
			return int(entry.get("reference_count", 0)) > 0
		_:
			return true


static func entry_needs_attention(entry: Dictionary) -> bool:
	return (
		str(entry.get("status", "")) in ["missing", "invalid"]
		or str(entry.get("derived_status", "")) in ["missing", "stale", "invalid"]
		or not (entry.get("errors", []) as Array).is_empty()
		or not (entry.get("derived_errors", []) as Array).is_empty()
	)


static func _entry_search_text(entry: Dictionary) -> String:
	var fragments := PackedStringArray([
		str(entry.get("domain", "")),
		str(entry.get("id", "")),
		str(entry.get("owner", "")),
		str(entry.get("status", "")),
		str(entry.get("kind", "")),
		str(entry.get("derived_status", "")),
		str(entry.get("prefab_path", "")),
	])
	for key in ["errors", "derived_errors", "referenced_in"]:
		for value in entry.get(key, []):
			fragments.append(str(value))
	return " ".join(fragments).to_lower()


static func _document_domain(
	ids: Array[String],
	owner_callable: Callable,
	document_callable: Callable,
	validation_callable: Callable,
) -> Dictionary:
	var entries: Array[Dictionary] = []
	var counts := _empty_counts()
	for content_id in ids:
		var entry := _document_entry(content_id, owner_callable, document_callable, validation_callable)
		entries.append(entry)
		_count_entry(counts, str(entry.owner), entry.errors)
	return {"counts": counts, "entries": entries}


static func _document_entry(content_id: String, owner_callable: Callable, document_callable: Callable, validation_callable: Callable) -> Dictionary:
	var owner := _normalized_owner(str(owner_callable.call(content_id)))
	var document: Dictionary = document_callable.call(content_id)
	var errors: Array[String] = []
	for error in validation_callable.call(document):
		errors.append(str(error))
	var entry := {
		"id": content_id,
		"owner": owner,
		"status": _entry_status(owner, errors),
		"errors": errors,
	}
	return entry


static func _source_paths() -> Array[String]:
	if not DirAccess.dir_exists_absolute(VoxelCatalog.NATIVE_DIR): return []
	return VoxelCatalog._resource_paths()


static func _voxel_counts() -> Dictionary:
	var counts := _empty_counts()
	for key in ["derived_ready", "derived_missing", "derived_stale", "derived_invalid", "reference_missing"]: counts[key] = 0
	return counts


static func _voxel_domain() -> Dictionary:
	var by_id := {}
	var references := _voxel_references()
	var counts := _voxel_counts()
	for path in _source_paths():
		var source := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as EmberVoxelModelResource
		if source == null or source.model_id.strip_edges().is_empty(): continue
		var definition := source.to_definition(true)
		var packed: PackedScene
		if "surface" not in source.tags and ResourceLoader.exists(VoxelPrefab.prefab_path(source.model_id)):
			packed = ResourceLoader.load(VoxelPrefab.prefab_path(source.model_id), "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		by_id[source.model_id] = _voxel_entry(source.model_id, source, definition, packed, references, counts)
	var entries: Array[Dictionary] = []
	for entry in by_id.values(): entries.append(entry)
	return _finish_voxel_domain(entries, counts, references)


static func _voxel_entry(model_id: String, resource: EmberVoxelModelResource, definition: Dictionary, packed: PackedScene, references: Dictionary, counts: Dictionary, prepared: Dictionary = {}) -> Dictionary:
	var owner := "native"
	var errors: Array[String] = []
	if owner == "native":
		if resource == null:
			errors.append("Native Resource не загружается")
		else:
			errors.append_array(prepared.errors if prepared.has("errors") else resource.validation_errors())
	var tags := _string_array(definition.get("tags", []))
	var is_surface := "surface" in tags
	var prefab_path := VoxelPrefab.prefab_path(model_id)
	var derived_status := "not_required" if is_surface else "missing"
	var derived_errors: Array[String] = []
	var referenced_in: Array = references.get(model_id, [])
	if not is_surface and ResourceLoader.exists(prefab_path):
		var validation: Dictionary = VoxelPrefab.validate_packed(model_id, packed, definition, str(prepared.get("signature", "")))
		for error in validation.get("errors", []):
			derived_errors.append(str(error))
		if bool(validation.get("ok", false)):
			derived_status = "ready"
			counts["derived_ready"] += 1
		elif _has_stale_error(derived_errors):
			derived_status = "stale"
			counts["derived_stale"] += 1
		else:
			derived_status = "invalid"
			counts["derived_invalid"] += 1
	else:
		if not is_surface:
			counts["derived_missing"] += 1
	var entry := {
		"id": model_id,
		"owner": owner,
		"kind": "surface" if is_surface else "model",
		"status": _entry_status(owner, errors),
		"errors": errors,
		"prefab_path": prefab_path if not is_surface else "",
		"derived_status": derived_status,
		"derived_errors": derived_errors,
		"reference_count": referenced_in.size(),
		"referenced_in": referenced_in.duplicate(),
	}
	_count_entry(counts, owner, errors)
	return entry


static func _finish_voxel_domain(entries: Array[Dictionary], counts: Dictionary, references: Dictionary) -> Dictionary:
	counts = _voxel_counts()
	for entry in entries:
		_count_entry(counts, str(entry.owner), entry.errors)
		var state := str(entry.derived_status)
		if state in ["ready", "missing", "stale", "invalid"]: counts["derived_" + state] += 1
	entries.sort_custom(func(a, b): return str(a.id) < str(b.id))
	var present := {}
	for entry in entries: present[entry.id] = true
	var missing_references: Array[String] = []
	for model_id in references:
		if not present.has(model_id): missing_references.append(str(model_id))
	missing_references.sort()
	counts.reference_missing = missing_references.size()
	return {"counts": counts, "entries": entries, "missing_references": missing_references}


static func _vn_domain() -> Dictionary:
	var assets := VnAssets.new() as EmberVnAssets
	var entries: Array[Dictionary] = []
	var counts := _empty_counts()
	for raw_entry in assets.art_entries():
		var entry: Dictionary = raw_entry
		_append_vn_entry(entries, counts, "background", str(entry.get("id", "")), entry)
	for speaker in assets.speaker_ids():
		for raw_entry in assets.portrait_entries(speaker):
			var entry: Dictionary = raw_entry
			_append_vn_entry(
				entries, counts, "portrait", "%s/%s" % [speaker, entry.get("key", "")], entry,
			)
	return {"counts": counts, "entries": entries}


static func _append_vn_entry(
	entries: Array[Dictionary],
	counts: Dictionary,
	kind: String,
	content_id: String,
	entry: Dictionary,
) -> void:
	var owner := "native" if bool(entry.get("native", false)) else "legacy"
	var errors: Array[String] = []
	if content_id.strip_edges().is_empty():
		errors.append("Пустой ID")
	if not bool(entry.get("exists", false)):
		errors.append("Файл изображения не найден")
	entries.append({
		"id": content_id,
		"kind": kind,
		"owner": owner,
		"status": _entry_status(owner, errors),
		"errors": errors,
	})
	_count_entry(counts, owner, errors)


static func _empty_counts() -> Dictionary:
	return {
		"total": 0,
		"native": 0,
		"legacy_remaining": 0,
		"missing": 0,
		"invalid": 0,
		"native_invalid": 0,
	}


static func _count_entry(counts: Dictionary, owner: String, errors: Array[String]) -> void:
	counts["total"] = int(counts.get("total", 0)) + 1
	if owner == "native":
		counts["native"] = int(counts.get("native", 0)) + 1
	elif owner == "legacy":
		counts["legacy_remaining"] = int(counts.get("legacy_remaining", 0)) + 1
	else:
		counts["missing"] = int(counts.get("missing", 0)) + 1
	if not errors.is_empty():
		counts["invalid"] = int(counts.get("invalid", 0)) + 1
		if owner == "native":
			counts["native_invalid"] = int(counts.get("native_invalid", 0)) + 1


static func _add_counts(target: Dictionary, source: Dictionary) -> void:
	for key in target:
		target[key] = int(target.get(key, 0)) + int(source.get(key, 0))


static func _normalized_owner(raw: String) -> String:
	if raw in ["native", "godot"]:
		return "native"
	if raw in ["legacy", "legacy_import"]:
		return "legacy"
	return "missing"


static func _entry_status(owner: String, errors: Array[String]) -> String:
	if owner == "missing":
		return "missing"
	if not errors.is_empty():
		return "invalid"
	return owner


static func _string_array(raw: Variant) -> Array[String]:
	var result: Array[String] = []
	if typeof(raw) == TYPE_ARRAY or typeof(raw) == TYPE_PACKED_STRING_ARRAY:
		for value in raw:
			result.append(str(value))
	return result


static func _has_stale_error(errors: Array[String]) -> bool:
	for error in errors:
		if error.contains("текущих исходников"):
			return true
	return false


static func _voxel_references() -> Dictionary:
	var found := {}
	_scan_scene_references("res://scenes", found)
	return found


static func _scan_scene_references(directory: String, found: Dictionary) -> void:
	var absolute := ProjectSettings.globalize_path(directory)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	for child_directory in DirAccess.get_directories_at(absolute):
		_scan_scene_references(directory.path_join(child_directory), found)
	for filename in DirAccess.get_files_at(absolute):
		if filename.get_extension().to_lower() != "tscn":
			continue
		var scene_path := directory.path_join(filename)
		var text := FileAccess.get_file_as_string(scene_path)
		_collect_regex_values(text, "model_id\\s*=\\s*\"([^\"]+)\"", scene_path, found)
		_collect_regex_values(text, "prefabs/voxels/([^\".]+)\\.tscn", scene_path, found)


static func _collect_regex_values(
	text: String,
	pattern: String,
	source_path: String,
	found: Dictionary,
) -> void:
	var expression := RegEx.new()
	if expression.compile(pattern) != OK:
		return
	for match_value in expression.search_all(text):
		var value := match_value.get_string(1).strip_edges()
		if not value.is_empty():
			if not found.has(value):
				found[value] = []
			var paths: Array = found[value]
			if source_path not in paths:
				paths.append(source_path)
