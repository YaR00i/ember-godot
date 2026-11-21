@tool
extends EditorExportPlugin
const NativeFoliage = preload("res://scripts/ember_terrain3d_foliage.gd")
const Bundle = preload("res://scripts/prototypes/ember_terrain_prepared_bundle.gd")
const SavedPreparation = preload("res://addons/ember_import/ember_saved_map_preparation.gd")
const Content = preload("res://scripts/ember_interaction_content.gd")
const Plan = preload("res://scripts/ember_terrain_plan_resource.gd")
const TreeSurface = preload("res://scripts/ember_tree_surface.gd")
const NativeMap=preload("res://scripts/ember_terrain3d_map_resource.gd")
const MaterialBank = preload("res://scripts/ember_voxel_surface_materials.gd")
const HEIGHT_BUILD_CACHE := Bundle.ROOT + "/build-cache/height"

func _get_name() -> String: return "EmberPreparedTerrain"

func _begin_customize_scenes(_platform: EditorExportPlatform, _features: PackedStringArray) -> bool: return true

func _get_customization_configuration_hash() -> int:
	# Embedded texture arrays read their layers from the rendering backend.
	# A headless pack must not supply cached scene bytes to a graphical export.
	return 6 if DisplayServer.get_name() == "headless" else 7

func _customize_scene(scene: Node, _path: String) -> Node:
	var changed := strip_authoring_plan(scene)
	changed = strip_derived_material_overrides(scene) or changed
	return scene if changed else null

static func strip_derived_material_overrides(node: Node) -> bool:
	var changed := false
	if node is MeshInstance3D and node.material_override!=null and node.material_override.get_meta("ember_derived_solid_material",false):
		# Prop.refresh_solid_material rebuilds this disposable override before
		# play. Serializing its GPU lookup banks loses Image layers on export.
		node.material_override=null
		changed=true
	if node is MeshInstance3D and node.mesh is ArrayMesh and node.mesh.has_meta("solid_surface_material_ids"):
		var copy:ArrayMesh
		for surface in node.mesh.get_surface_count():
			var material:Material=node.mesh.surface_get_material(surface)
			if material!=null and material.get_meta("ember_derived_solid_material",false):
				if copy==null:copy=node.mesh.duplicate() as ArrayMesh
				copy.surface_set_material(surface,null)
		if copy!=null:node.mesh=copy;changed=true
	for child in node.get_children():changed=strip_derived_material_overrides(child) or changed
	return changed

static func strip_authoring_plan(node: Node) -> bool:
	var changed := node.has_meta(Plan.META)
	if changed: node.remove_meta(Plan.META)
	for key in [Plan.GROVE_MEMBER_META,Plan.GROVE_GROUP_META]:
		if node.has_meta(key): node.remove_meta(key); changed = true
	for child in node.get_children(): changed = strip_authoring_plan(child) or changed
	return changed

var _published:Dictionary={}
var _prepared_bytes:=0
var _artwork_published:=false
var _map_sources: Dictionary = {}

func _export_begin(_features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
	_published.clear();_prepared_bytes=0;_artwork_published=false
	_map_sources.clear()
	_export_main_object_meshes()
	if FileAccess.file_exists(Bundle.ROOT.path_join("manifest.json")): _export_bundle(Bundle.ROOT)

func _export_file(path:String,type:String,_features:PackedStringArray)->void:
	# Follow the export's actual scene selection; obsolete map build folders
	# must not pull all historical placements into every game package.
	if type=="PackedScene" and Content.has_map_source(path, _map_sources, []):
		if _export_map_foliage(path):
			_export_map_geometry(path)
	elif type == "Resource" and path.get_base_dir() == MaterialBank.TERRAIN_PATTERN_DIR:
		_export_material_height(path)
	elif type=="Resource" and path.ends_with("/map.tres"):
		var resource=ResourceLoader.load(path)
		if resource is NativeMap:
			# A directory string is not a Godot Resource dependency. Ship native
			# region records at their original res:// addresses for Data.load_directory.
			for name:String in DirAccess.get_files_at(resource.data_directory):
				if not name.begins_with("terrain3d") or not name.ends_with(".res"):continue
				var file:String=resource.data_directory.path_join(name)
				if file.begins_with("res://") and not _published.has(file):
					var bytes:=FileAccess.get_file_as_bytes(file)
					add_file(file,bytes,false);_published[file]=true;_prepared_bytes+=bytes.size()

func _export_material_height(path: String) -> void:
	var id := path.get_file().get_basename()
	if MaterialBank.variant_path(id) != path: return
	var ids := PackedStringArray([id])
	for size in [256, 1024]:
		var prepared := MaterialBank.depth_preparation(ids, ids, size, HEIGHT_BUILD_CACHE)
		var job := prepared.job as MaterialBank.DepthPreparationJob
		job.run()
		for result in job.height_results:
			var filename: String = result.key + ".edc"
			var target := Bundle.Storage.PACKAGED_ROOT.path_join("height").path_join(filename)
			if _published.has(target): continue
			var bytes := FileAccess.get_file_as_bytes(HEIGHT_BUILD_CACHE.path_join(filename))
			if bytes.is_empty():
				push_warning("Cannot pack material height for " + path)
				continue
			add_file(target, bytes, false)
			_published[target] = true
			_prepared_bytes += bytes.size()


func _export_map_foliage(path: String) -> bool:
	# Even a byte-identical scene can require new keys after an engine or
	# dependency change. The worker reuses records by their placement keys.
	print("FOLIAGE_EXPORT_PREPARING ", path)
	var report := SavedPreparation.prepare_for_export(path)
	var error := str(report.get("error", "Missing foliage worker result"))
	if not error.is_empty():
		push_warning("Foliage preparation failed for %s. %s. Log %s" % [path, error, report.get("log", "")])
		return true
	if report.state == "skipped":
		print("FOLIAGE_EXPORT_SKIPPED ", path)
		return false
	var prepared := Bundle.inspect(Bundle.map_root(path))
	if (not prepared.error.is_empty()
			or prepared.manifest.get("source") != path
			or prepared.manifest.get("source_sha256") != FileAccess.get_sha256(path)
			or int(prepared.manifest.get("godot_hex", 0)) != Engine.get_version_info().hex):
		push_warning("Foliage preparation changed or is invalid for " + path)
		return true
	_publish_bundle(prepared)
	var native_path := Bundle.map_root(path).path_join(NativeFoliage.FILE)
	if prepared.manifest.get("native_instancer",{}).get("error","missing") == "" and FileAccess.file_exists(native_path):
		var target := NativeFoliage.packaged_path(path)
		var bytes := FileAccess.get_file_as_bytes(native_path)
		add_file(target,bytes,false); _published[target] = true; _prepared_bytes += bytes.size()
	print("FOLIAGE_EXPORT_READY ", path, " patches=", report.patches, " records=", report.files,
		" reused=", report.reused, " generated=", report.runtime_generations)
	return true


func _export_map_geometry(path: String) -> void:
	print("GEOMETRY_EXPORT_PREPARING ", path)
	var output: Array = []
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tools/prepare_terrain_geometry_cache.gd", "--", "--source=" + path,
		"--for-export", "--ember-library-check=geometry-preparation"])
	if OS.execute(OS.get_executable_path(), args, output, true) != 0:
		push_warning("Geometry preparation failed for %s: %s" % [path, output])
		return
	var prepared := Bundle.inspect(Bundle.geometry_map_root(path))
	if (not prepared.error.is_empty()
			or prepared.manifest.get("kind") != "terrain-geometry"
			or prepared.manifest.get("source") != path
			or prepared.manifest.get("source_sha256") != FileAccess.get_sha256(path)
			or int(prepared.manifest.get("godot_hex", 0)) != Engine.get_version_info().hex):
		push_warning("Geometry preparation changed or is invalid for " + path)
		return
	_publish_bundle(prepared)
	print("GEOMETRY_EXPORT_READY ", path, " records=", prepared.files.size())


func _export_bundle(directory:String)->void:
	var prepared:=Bundle.inspect(directory)
	if not prepared.error.is_empty():
		push_warning("Prepared terrain was skipped; ordinary runtime build remains available: "+prepared.error)
		return
	_publish_bundle(prepared)

func _publish_bundle(prepared: Dictionary) -> void:
	for file:Dictionary in prepared.files:
		if _published.has(file.target):continue
		var bytes:=FileAccess.get_file_as_bytes(file.source)
		add_file(file.target,bytes,false)
		_published[file.target]=true;_prepared_bytes+=bytes.size()
		if file.target.begins_with(Bundle.Storage.PACKAGED_ROOT+"/trees/") and not _artwork_published:
			# Tree keys include artwork bytes; imported .ctex alone cannot hash PNG.
			_artwork_published=true
			var artwork:Dictionary={}
			for path in TreeSurface.Species.LEAF_ART + TreeSurface.Species.BARK_ART + TreeSurface.LEAF_ATLASES:
				if not path.is_empty():
					artwork[path] = true
			for path in artwork:
				if FileAccess.file_exists(path):add_file(path,FileAccess.get_file_as_bytes(path),false)

func _export_end()->void:
	if not _published.is_empty():print("TERRAIN_EXPORT_READY files=",_published.size()," bytes=",_prepared_bytes)

func _export_main_object_meshes() -> void:
	var source_path := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if source_path.is_empty(): return
	var source := ResourceLoader.load(source_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	if source == null: return
	var scene := source.instantiate()
	var map := scene.get_node_or_null("Map") as EmberMapLoader
	if map != null:
		var catalog := {}
		var published := {}
		var temp := "user://ember-export-mesh-%s-%s.res" % [OS.get_process_id(), Time.get_ticks_usec()]
		for node in map.find_children("*", "Node3D", true, false):
			var prop := node as EmberVoxelProp
			if prop == null: continue
			var mesh := prop.bake_packed_detail_mesh()
			if mesh == null: continue
			if ResourceSaver.save(mesh, temp, ResourceSaver.FLAG_BUNDLE_RESOURCES) != OK:
				push_warning("Cannot pack detailed mesh for " + str(map.get_path_to(prop)))
				continue
			var bytes := FileAccess.get_file_as_bytes(temp)
			var key := Bundle.Storage.checksum(bytes).hex_encode()
			var path := "res://ember-prepared/objects/" + key + ".res"
			if not published.has(path):
				add_file(path, bytes, false)
				published[path] = bytes.size()
			catalog[str(map.get_path_to(prop))] = [prop.model_id, path]
		if FileAccess.file_exists(temp): DirAccess.remove_absolute(temp)
		add_file(EmberMapLoader.PACKED_OBJECT_INDEX, JSON.stringify({"scene":source.resource_path,"props":catalog}).to_utf8_buffer(), false)
		print("OBJECT_MESH_EXPORT_READY instances=", catalog.size(), " meshes=", published.size())
	scene.free()
