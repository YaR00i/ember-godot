extends SceneTree
## Bake the saved map's authored grass and flowers with the same placement code as play.
## --headless --path . --script res://tools/prepare_grass_positions.gd -- --source=res://scenes/landscape_compact.tscn --output=<dedicated bundle directory>
const NativeFoliage = preload("res://scripts/ember_terrain3d_foliage.gd")
const GrassProfile = preload("res://scripts/ember_grass_profile.gd")
const Patch = preload("res://scripts/ember_grass_patch.gd")
const Preparation = preload("res://scripts/ember_detail_preparation.gd")
const Storage = preload("res://scripts/prototypes/ember_derived_data_cache.gd")
const Bundle = preload("res://scripts/prototypes/ember_terrain_prepared_bundle.gd")

var report_path := ""
var inputs := {}
var entries := {}
var reused := 0
var generated := 0
var generation_counts := {}
var for_export := false
var store := Storage.new()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	NativeFoliage.preparation_mode = true
	var source := "res://scenes/landscape_compact.tscn"
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--source="): source = arg.trim_prefix("--source=")
		elif arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
		elif arg.begins_with("--output="): output = arg.trim_prefix("--output=").simplify_path()
		elif arg == "--for-export": for_export = true
		elif arg not in ["--ember-library-check=foliage-preparation", NativeFoliage.ENABLE_ARGUMENT]: fail("Unknown argument: " + arg); return
	if output.is_empty() or not output.is_absolute_path():
		fail("Specify a dedicated absolute --output directory."); return
	if FileAccess.file_exists(output.path_join("manifest.json")):
		var manifest_file:=FileAccess.open(output.path_join("manifest.json"),FileAccess.READ)
		if manifest_file==null or manifest_file.get_length()>Bundle.MAX_MANIFEST_BYTES:
			fail("Cannot verify output ownership.");return
		var existing:Variant=JSON.parse_string(manifest_file.get_as_text());manifest_file.close()
		if not existing is Dictionary or existing.get("version")!=Bundle.VERSION or existing.get("kind") not in ["painted-grass","painted-details"] or existing.get("source")!=source:
			fail("Output belongs to another bundle or has an invalid manifest.");return
		# Ownership is established independently of payload integrity. Individual
		# invalid records are cache misses and are repaired before atomic publication.
	elif DirAccess.dir_exists_absolute(output):
		# A failed first build may have written immutable records before the manifest.
		if not DirAccess.get_files_at(output).is_empty() or DirAccess.get_directories_at(output) not in [PackedStringArray(),PackedStringArray(["details"])]:
			fail("Refusing to mix a grass bundle with unrelated output."); return
	var source_hash := FileAccess.get_sha256(source)
	var packed := load(source) as PackedScene
	if packed == null: fail("Cannot load saved map: " + source); return
	var scene := packed.instantiate()
	var maps:Array[EmberMapLoader]=[]
	if scene is EmberMapLoader and scene.compact_terrain!=null:maps.append(scene)
	for node in scene.find_children("*","Node3D",true,false):
		if node is EmberMapLoader and node.compact_terrain!=null:maps.append(node)
	if maps.is_empty() and for_export:
		scene.free()
		write_report({"state": "skipped", "error": "", "reason": "No compact terrain"})
		quit()
		return
	if maps.size()!=1:
		scene.free();fail("Expected exactly one compact terrain map in the saved scene.");return
	var map:EmberMapLoader=maps[0]
	if not is_finite(map.imported_tile_size) or map.imported_tile_size<=0:
		scene.free(); fail("Invalid map scale."); return
	var terrain_path := map.compact_terrain.resource_path.get_slice("::",0)
	var terrain_hash := FileAccess.get_sha256(terrain_path) if not terrain_path.is_empty() else ""
	var native_source:Resource=map.native_terrain
	var native_stamp:String=native_source.region_stamp() if native_source!=null else ""
	# Enter only the map and its physical props. Preserve the scene's coordinate
	# system without starting player simulation, recovery or game saves.
	var map_world:Transform3D=map.transform
	var ancestor:Node=map.get_parent()
	while ancestor is Node3D:
		map_world=ancestor.transform*map_world
		ancestor=ancestor.get_parent()
	if map.get_parent()!=null:map.get_parent().remove_child(map)
	map.transform=map_world
	if scene!=map:scene.free()
	var groups := {}
	var empty_masks := 0
	for node in map.find_children("*", "Node3D", true, false):
		if not node is Patch or node.detail_kind not in [0,1,2,3] or (not node.painted_only and node.detail_kind not in [0,3]): continue
		if not node.validation_errors().is_empty():
			var path := str(map.get_path_to(node))
			map.free(); fail("Invalid foliage patch " + path); return
		if node.painted_only and node.density_cells.is_empty(): empty_masks += 1; continue
		var world: Transform3D = node.transform
		var parent: Node = node.get_parent()
		while parent is Node3D:
			world = parent.transform * world
			parent = parent.get_parent()
		var sector := Vector2i((Vector2(world.origin.x,world.origin.z) / (12.0 * map.imported_tile_size)).floor())
		if not groups.has(sector): groups[sector] = []
		groups[sector].append(node)
	store.directory = output.path_join("details")
	store.magic = "EDSCATR1"
	store.max_bytes = 4 * 1024 * 1024
	Preparation.cache_root = "user://ember-grass-bake-work"
	var projection: EmberTerrainPilotProjection
	if not groups.is_empty():
		map.world_look = 0
		root.add_child(map)
		var native_deadline:=Time.get_ticks_msec()+120000
		while map.native_terrain!=null and map.native_terrain_node()==null and map.native_terrain_error.is_empty() and Time.get_ticks_msec()<native_deadline:await process_frame
		if map.native_terrain!=null and map.native_terrain_node()==null:
			map.free();fail("Native terrain is not ready: "+map.native_terrain_error);return
		projection = map._visual_surface_projection
		if not is_instance_valid(projection) or projection.document == null:
			map.free(); fail("Map has no terrain projection."); return
		var context = Preparation.for_projection(projection)
		context.disk.packaged_for_directory = Preparation.cache_root
		context.disk.packaged_directory = store.directory
	for group: Array in groups.values():
		var first: Node3D = group[0]
		projection.set_runtime_start_anchor(first.global_position)
		for look in 3:
			var pending := []
			for patch:Patch in group:
				if look>0 and patch.painted_only:continue # One painted record has all three looks.
				patch.set_world_look(look)
				pending.append(patch)
			var deadline := Time.get_ticks_msec() + 90000
			while not pending.is_empty():
				await process_frame
				for i in range(pending.size()-1,-1,-1):
					var patch: Patch = pending[i]
					if patch._dirty or patch._rebuilding or patch.prepared_placement_key.is_empty(): continue
					if not record(map, patch):
						map.free(); fail("Cannot publish a validated placement record."); return
					pending.remove_at(i)
				if Time.get_ticks_msec() >= deadline and not pending.is_empty():
					var path := str(map.get_path_to(pending[0]))
					map.free(); fail("Timed out preparing " + path); return
	var native_result := {}
	if native_source != null and NativeFoliage.enabled():
		native_result = NativeFoliage.save_dataset(NativeFoliage.build_dataset(map,source,{"patches":entries},store.directory),output)
	map.free()
	if native_source!=null and native_source.region_stamp()!=native_stamp:
		fail("Native terrain changed during preparation. Run again.");return
	if FileAccess.get_sha256(source)!=source_hash or (not terrain_path.is_empty() and FileAccess.get_sha256(terrain_path)!=terrain_hash):
		fail("Map or terrain changed during preparation. Run again."); return
	var result := Bundle.write(output, inputs, {"kind":"painted-details", "source":source,
		"source_sha256":source_hash, "terrain":terrain_path, "terrain_sha256":terrain_hash,
		"patches":entries, "empty_masks":empty_masks, "godot_hex":Engine.get_version_info().hex,
		"native_instancer":native_result})
	if result.error != "": fail(result.error); return
	var report := {"state":"ready","error":"","patches":entries.size(),"empty_masks":empty_masks,
		"files":result.files.size(),"reused":reused,"runtime_generations":generated,"bytes":result.manifest.total_bytes,"output":output}
	write_report(report)
	print("GRASS_BUNDLE_READY ",JSON.stringify(report))
	quit()

func record(map: EmberMapLoader, patch: Patch) -> bool:
	var key := patch.prepared_placement_key
	var looks := patch._detail_transform_cache
	if looks.is_empty() or not looks.has(patch._look): return false
	var id:=patch.get_instance_id()
	generated+=patch.detail_generations-int(generation_counts.get(id,0))
	generation_counts[id]=patch.detail_generations
	var existing:=store.read(key)
	if not existing.is_empty() and existing.get("looks") != looks:
		printerr("Placement changed under the same content key: ",key)
		return false
	var profile := GrassProfile.buffer_profile(GrassProfile.settings()) if patch.detail_kind==0 else GrassProfile.UNSCALED
	var current := not existing.is_empty()
	for look in looks:
		if GrassProfile.saved_buffer(existing,look,looks[look].size(),profile)==null:current=false;break
	if current:
		reused += 1
	else:
		var prepared:=GrassProfile.prepared_record(looks,profile,store.max_bytes)
		store.write(key,prepared,func():return false)
		var verified:Dictionary=store.read(key)
		if verified.get("looks") != looks or verified.get("buffers") != prepared.get("buffers"):return false
	inputs["details/"+key+store.extension] = store.path(key)
	var path:=str(map.get_path_to(patch))
	if patch.painted_only:entries[path]=key
	else:
		if not entries.has(path):entries[path]={}
		entries[path][str(patch._look)]=key
	write_report({"state":"working","error":"","patches":entries.size(),"runtime_generations":generated,"reused":reused})
	return true

func write_report(report: Dictionary) -> void:
	if not report_path.is_empty():
		Bundle._write_atomic(report_path, JSON.stringify(report).to_utf8_buffer())

func fail(message: String) -> void:
	write_report({"state":"failed","error":message})
	printerr("GRASS_BUNDLE_ERROR ",message)
	quit(1)
