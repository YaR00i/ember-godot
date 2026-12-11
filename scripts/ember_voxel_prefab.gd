class_name EmberVoxelPrefab
extends RefCounted
## Builds PackedScene per voxel model: mesh, optional shadow body, Omni slot, collider.

const PREFAB_DIR := "res://prefabs/voxels"
const MESH_DIR := "res://prefabs/voxels/meshes"
const MAT_PATH := "res://materials/ember_voxel_toon.tres"
const TRANSPARENT_MAT_PATH := "res://materials/ember_voxel_transparent.tres"
const SOURCE_SIGNATURE_META := "ember_source_signature"
const BUILD_CONTRACT := "normalized-block-v2-bottom-winding"

static var _json_cache: Dictionary = {}


static func prefab_path(model_id: String) -> String:
	return "%s/%s.tscn" % [PREFAB_DIR, model_id]


static func mesh_path(model_id: String, shadow := false) -> String:
	var suffix := "_block_shadow" if shadow else "_block"
	return "%s/%s%s.res" % [MESH_DIR, model_id, suffix]


static func source_paths(model_id: String) -> Dictionary:
	var native_path := EmberVoxelCatalog.native_path(model_id)
	if ResourceLoader.exists(native_path):
		return {"source": native_path, "json": native_path, "vox": "", "owner": "godot"}
	var binary_path := EmberVoxelCatalog.NATIVE_DIR.path_join(model_id.strip_edges() + ".res")
	if ResourceLoader.exists(binary_path):
		return {"source": binary_path, "json": binary_path, "vox": "", "owner": "godot"}
	return {"source": "", "json": "", "vox": "", "owner": ""}


static func source_signature(model_id: String, source_definition: Dictionary = {}) -> String:
	var paths := source_paths(model_id)
	var json_path := str(paths["json"])
	if not FileAccess.file_exists(json_path):
		return ""
	var vox_path := str(paths["vox"])
	var vox_hash := FileAccess.get_sha256(vox_path) if not vox_path.is_empty() else "json-only"
	var contract := BUILD_CONTRACT
	if str(paths.get("owner", "")) == "godot":
		contract = source_render_contract(model_of(source_definition if not source_definition.is_empty() else load_json(model_id)))
	return (contract + ":" + FileAccess.get_sha256(json_path) + ":" + vox_hash).sha256_text()

static func source_render_contract(model: Dictionary) -> String:
	var contract:=BUILD_CONTRACT
	if not model.get("externalSurface",{}).is_empty():contract+=":"+load("res://scripts/ember_external_mesh_surface.gd").CONTRACT
	if model.get("material",{}).has("object_surface"):contract+=":"+preload("res://scripts/ember_voxel_material_profiles.gd").RENDER_CONTRACT
	if preload("res://scripts/ember_voxel_material_profiles.gd").optics_parameters(model.get("material",{})).enabled:contract+=":"+preload("res://scripts/ember_voxel_material_profiles.gd").OPTICS_RENDER_CONTRACT
	if PackedByteArray(model.get("surfaceFillMaterials",[])).has(EmberVoxelSurfaceMesher.SURFACE_FILL_WATER):contract+=":column-water-v1"
	if not model.get("treeSurface",{}).is_empty():contract+=":"+str(load("res://scripts/ember_tree_surface.gd").render_contract(model))
	if not model.get("solidSurface",{}).is_empty():contract+=":"+load("res://scripts/ember_voxel_solid_surface.gd").CONTRACT
	if not model.get("solidSurface",{}).is_empty():
		var solid=load("res://scripts/ember_voxel_solid_surface.gd")
		if solid.uses_volume(model) and solid.active(model):contract+=":"+solid.VOLUME_CONTRACT
		if model.solidSurface.has("convex_facade"):contract+=":"+solid.FACADE_CONTRACT
	# Single-colour authored rocks keep their existing valid derived signature.
	# Multicolour convex parts must rebuild the corrected owner-based palette.
	if not model.get("solidSurface",{}).is_empty() and model.get("palette",[]).size()>2:
		contract+=":"+load("res://scripts/ember_voxel_solid_surface.gd").PART_PALETTE_CONTRACT
	return contract


static func validate_packed(model_id: String, packed: PackedScene, source_definition: Dictionary = {}, prepared_signature := "") -> Dictionary:
	var errors: Array[String] = []
	var checks: Array[String] = []
	if packed == null:
		return {"ok": false, "errors": ["PackedScene не загружен"], "checks": checks}
	var prefab := source_definition if not source_definition.is_empty() else load_json(model_id)
	var model := model_of(prefab)
	if prefab.is_empty():
		errors.append("Native voxel Resource не загружен")
	var root := packed.instantiate(PackedScene.GEN_EDIT_STATE_DISABLED)
	if not root is EmberVoxelProp:
		if root:
			root.free()
		return {"ok": false, "errors": ["корень prefab не EmberVoxelProp"], "checks": checks}
	var prop := root as EmberVoxelProp
	if prop.model_id != model_id:
		errors.append("model_id prefab не совпадает")
	var expected_density := VoxMesher.voxels_per_block(model)
	if prop.voxels_per_block != expected_density:
		errors.append("плотность prefab не совпадает с metadata")
	elif not is_equal_approx(prop.block_world_size, 16.0):
		errors.append("prefab не хранит canonical world adapter 16")
	else:
		checks.append("%d vox/block" % expected_density)
	var expected_signature := prepared_signature if not prepared_signature.is_empty() else source_signature(model_id, source_definition)
	if expected_signature.is_empty() or str(prop.get_meta(SOURCE_SIGNATURE_META, "")) != expected_signature:
		errors.append("prefab собран не из текущих исходников")

	var visual := prop.get_node_or_null("Mesh") as MeshInstance3D
	if visual == null or visual.mesh == null:
		errors.append("нет Mesh")
	else:
		checks.append("Mesh")

	var collision := prop.get_node_or_null("Collision/Shape") as CollisionShape3D
	if bool(model.get("physical", false)):
		if visual != null and visual.mesh != null and visual.mesh.get_surface_count() == 0:
			if collision != null and collision.shape != null and not collision.disabled:
				errors.append("пустая модель содержит активную коллизию")
		elif collision == null or collision.shape == null:
			errors.append("physical-модель без Collision/Shape")
		else:
			checks.append("Collision")
	elif collision != null:
		errors.append("Collision создан для non-physical модели")

	var casts := bool(model.get("emissiveCastsLight", false))
	var omni := prop.get_node_or_null("Omni") as OmniLight3D
	if casts:
		if omni == null:
			errors.append("emissiveCastsLight без Omni")
		elif omni.shadow_enabled != bool(model.get("emissiveLightShadows", false)):
			errors.append("Omni shadow_enabled не совпадает с metadata")
		else:
			checks.append("Omni")
	else:
		if omni != null:
			errors.append("Omni создан для неэмиссивной модели")

	if casts and not bool(model.get("emissiveSuppressHostShadow", false)):
		var shadow_body := prop.get_node_or_null("ShadowBody") as MeshInstance3D
		var host_shadow_ok := shadow_body != null and shadow_body.mesh != null
		host_shadow_ok = host_shadow_ok or (visual != null and visual.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		if not host_shadow_ok:
			errors.append("источник света не имеет host shadow")
		else:
			checks.append("ShadowBody")
	prop.free()
	return {"ok": errors.is_empty(), "errors": errors, "checks": checks}


static func ensure_dirs() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MESH_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://materials"))


static func _save_with_stable_uid(resource: Resource, path: String) -> Error:
	var textures := prepare_texture_storage(resource, path)
	if textures.error != OK: return textures.error
	var uid := resource_uid_from_header(path)
	if uid == ResourceUID.INVALID_ID:
		uid = ResourceLoader.get_resource_uid(path)
	if uid == ResourceUID.INVALID_ID:
		uid = ResourceUID.create_id()
	var err := ResourceSaver.save(resource, path, ResourceSaver.FLAG_COMPRESS if path.get_extension() in ["res", "scn"] else 0)
	if err == OK:
		var uid_err := ResourceSaver.set_uid(path, uid)
		if uid_err != OK:
			push_error("ember prefab: cannot preserve uid %s (%s)" % [path, uid_err])
			return uid_err
	return err


static func prepare_texture_storage(resource: Resource, path: String) -> Dictionary:
	return preload("res://scripts/ember_shared_texture_storage.gd").prepare(resource, path,
		preload("res://scripts/ember_tree_bark_surface.gd").STATIC_SAMPLERS)


static func resource_uid_from_header(path: String) -> int:
	if not FileAccess.file_exists(path):
		return ResourceUID.INVALID_ID
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ResourceUID.INVALID_ID
	var line := file.get_line()
	var marker := "uid=\""
	var start := line.find(marker)
	if start < 0:
		return ResourceUID.INVALID_ID
	start += marker.length()
	var finish := line.find("\"", start)
	if finish < 0:
		return ResourceUID.INVALID_ID
	return ResourceUID.text_to_id(line.substr(start, finish - start))


static func voxel_material() -> ShaderMaterial:
	if ResourceLoader.exists(MAT_PATH):
		return load(MAT_PATH) as ShaderMaterial
	ensure_dirs()
	var mat := EmberLights.voxel_material()
	ResourceSaver.save(mat, MAT_PATH)
	return load(MAT_PATH) as ShaderMaterial


static func voxel_transparent_material() -> ShaderMaterial:
	if ResourceLoader.exists(TRANSPARENT_MAT_PATH):
		return load(TRANSPARENT_MAT_PATH) as ShaderMaterial
	ensure_dirs()
	var mat := EmberLights.voxel_transparent_material()
	ResourceSaver.save(mat, TRANSPARENT_MAT_PATH)
	return load(TRANSPARENT_MAT_PATH) as ShaderMaterial


static func load_json(model_id: String) -> Dictionary:
	if _json_cache.has(model_id):
		return _json_cache[model_id]
	var prefab := EmberVoxelCatalog.definition(model_id)
	_json_cache[model_id] = prefab
	return prefab


static func model_of(prefab: Dictionary) -> Dictionary:
	var raw: Variant = prefab.get("model", {})
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


static var _saved_this_pass: Dictionary = {}


static func begin_import() -> void:
	_saved_this_pass.clear()
	_json_cache.clear()


static func ensure_saved(
	model_id: String,
	tile_size: float,
	stats: Dictionary,
	force_rebuild := false,
) -> PackedScene:
	ensure_dirs()
	if not force_rebuild and _saved_this_pass.has(model_id):
		return _saved_this_pass[model_id]
	if not force_rebuild:
		var ready := _load_ready_prefab(model_id)
		if ready != null:
			_saved_this_pass[model_id] = ready
			return ready
	var packed := _write_prefab(model_id, tile_size, stats)
	_saved_this_pass[model_id] = packed
	return packed


static func _load_ready_prefab(model_id: String) -> PackedScene:
	var path := prefab_path(model_id)
	if not ResourceLoader.exists(path):
		return null
	var packed := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE) as PackedScene
	if packed == null:
		return null
	var report := validate_packed(model_id, packed)
	return packed if bool(report.get("ok", false)) else null


static func instantiate(model_id: String, tile_size: float, stats: Dictionary) -> EmberVoxelProp:
	var packed := ensure_saved(model_id, tile_size, stats)
	if packed == null:
		return null
	var edit := PackedScene.GEN_EDIT_STATE_DISABLED
	if Engine.is_editor_hint():
		edit = PackedScene.GEN_EDIT_STATE_INSTANCE
	var node := packed.instantiate(edit) as EmberVoxelProp
	if node == null:
		return null
	node.model_id = model_id
	node.configure_voxel_scale(node.voxels_per_block, tile_size)
	return node


static func make_preview_instance(model_id: String, tile_size := 16.0) -> EmberVoxelProp:
	# Uses the exact importer/mesher/material/tree contract without installing
	# mesh resources or writing a PackedScene. The caller owns the transient node.
	var prefab := load_json(model_id)
	if prefab.is_empty():
		return null
	var model := model_of(prefab)
	var vw := VoxMesher.normalized_voxel_size(model)
	var visual := _build_visual_mesh(model_id, prefab, vw, {})
	if visual == null:
		return null
	_apply_visual_materials(visual, model.get("material", {}))
	if not model.get("solidSurface",{}).is_empty():load("res://scripts/ember_voxel_solid_surface.gd").apply_materials(visual,model)
	var size := _ember_size(model_id, prefab, visual)
	return _make_tree(model_id, model, size, vw, tile_size, visual, null, _collision_mesh(model, vw))


static func preview_source_revision(model_id: String) -> String:
	var paths := source_paths(model_id)
	var json_path := str(paths.get("json", ""))
	var vox_path := str(paths.get("vox", ""))
	return "%d:%d" % [
		FileAccess.get_modified_time(json_path) if FileAccess.file_exists(json_path) else 0,
		FileAccess.get_modified_time(vox_path) if FileAccess.file_exists(vox_path) else 0,
	]


static func preview_from_looks(resource:EmberVoxelModelResource,meshes:Array[ArrayMesh],world_size:float,shadow:ArrayMesh=null)->EmberVoxelProp:
	var model:=model_of(resource.to_definition())
	var prop:=_make_tree(resource.model_id,model,resource.grid_size(),1.0/resource.normalized_density(),world_size,meshes[1],shadow,meshes[1])
	# Existing authored lamps keep their scene overrides; the draft must not duplicate them.
	for light in prop.find_children("*","Light3D",true,false):light.free()
	prop.authoring_source=resource
	prop.install_prepared_looks(meshes)
	# Projection already supplies the Source corner frame; cancel the prefab's centred adapter.
	prop.transform=prop.get_node("Mesh").transform.affine_inverse()
	return prop

static func prepare_resource(resource: EmberVoxelModelResource, projection_cache: RefCounted = null) -> PackedScene:
	## Same builder as ordinary prefabs, but no files/cache/live meshes are changed.
	if resource == null or not resource.validation_errors().is_empty():
		return null
	var definition := resource.to_definition()
	var model := model_of(definition)
	var vw := 1.0 / float(resource.normalized_density())
	var tree_surface=load("res://scripts/ember_tree_surface.gd")
	var visual: ArrayMesh = projection_cache.build(model, vw) if projection_cache != null and not tree_surface.active(model) and model.get("solidSurface",{}).is_empty() else _build_visual_mesh(resource.model_id, definition, vw, {})
	if visual == null:
		return null
	_append_surface_fill_overlay(model, visual, vw)
	_apply_visual_materials(visual, model.get("material", {}))
	if not resource.solid_surface.is_empty():load("res://scripts/ember_voxel_solid_surface.gd").apply_materials(visual,model)
	var size := resource.grid_size()
	var body := _body_mesh(resource.model_id, definition, model, vw, size)
	var instance := _make_tree(
		resource.model_id, model, size, vw, 16.0, visual, body, _collision_mesh(model, vw)
	)
	if resource.tags.has("native_floor_cover"):
		instance.set_meta(&"ember_native_floor_cover", true)
		instance.get_node("Mesh").material_override = load("res://pieces/materials/island_bedrock.tres")
	_set_pack_owner(instance, instance)
	var packed := PackedScene.new()
	var result := packed.pack(instance)
	instance.free()
	return packed if result == OK else null


static func _write_prefab(model_id: String, _tile_size: float, stats: Dictionary) -> PackedScene:
	var prefab := load_json(model_id)
	var model := model_of(prefab)
	var density := VoxMesher.voxels_per_block(model)
	var vw := 1.0 / float(density)
	var visual := _build_visual_mesh(model_id, prefab, vw, stats)
	if visual == null:
		return null
	_apply_visual_materials(visual, model.get("material", {}))
	if not model.get("solidSurface",{}).is_empty():load("res://scripts/ember_voxel_solid_surface.gd").apply_materials(visual,model)
	var size := _ember_size(model_id, prefab, visual)
	visual = _install_mesh_resource(visual, mesh_path(model_id, false))
	if visual == null:
		return null
	var body := _body_mesh(model_id, prefab, model, vw, size)
	if body != null:
		body = _install_mesh_resource(body, mesh_path(model_id, true))
		if body == null:
			return null
	# PackedScene stays context-free at the legacy/world adapter. Every caller
	# can apply its own block size without rebuilding the normalized mesh.
	var root := _make_tree(
		model_id, model, size, vw, 16.0, visual, body, _collision_mesh(model, vw)
	)
	root.set_meta(SOURCE_SIGNATURE_META, source_signature(model_id))
	_set_pack_owner(root, root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	root.free()
	if err != OK:
		push_error("ember prefab: pack failed %s (%s)" % [model_id, err])
		return null
	var path := prefab_path(model_id)
	var save_err := _save_with_stable_uid(packed, path)
	if save_err != OK:
		push_error("ember prefab: save failed %s (%s)" % [model_id, save_err])
		return null
	var from_disk := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
	if from_disk != null and Engine.is_editor_hint():
		var editor_instance := from_disk.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		editor_instance.free()
	return from_disk if from_disk else packed


static func _install_mesh_resource(built: ArrayMesh, path: String) -> ArrayMesh:
	var live: ArrayMesh = null
	if FileAccess.file_exists(ProjectSettings.globalize_path(path)):
		live = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE) as ArrayMesh
	if live != null:
		_copy_mesh_surfaces(live, built)
		if _save_with_stable_uid(live, path) != OK:
			return null
		live.emit_changed()
		return live
	if _save_with_stable_uid(built, path) != OK:
		return null
	# On first import Godot's ResourceLoader may not know the freshly written
	# binary .res until the editor filesystem scan. Keep the built resource as
	# the live cached identity instead of immediately reopening the same path.
	built.take_over_path(path)
	return built


static func _copy_mesh_surfaces(target: ArrayMesh, source: ArrayMesh) -> void:
	if target.has_meta("ember_building_entry") and not source.has_meta("ember_building_entry"):
		target.remove_meta("ember_building_entry")
	if source.has_meta("tree_surface_contract") or source.has_meta("solid_surface_contract"):
		target.set("_surfaces",source.get("_surfaces"))
		for key in source.get_meta_list():target.set_meta(key,source.get_meta(key))
		return
	target.clear_surfaces()
	for surface in source.get_surface_count():
		target.add_surface_from_arrays(
			source.surface_get_primitive_type(surface),
			source.surface_get_arrays(surface),
			[],{},source.surface_get_format(surface),
		)
		target.surface_set_material(surface, source.surface_get_material(surface))
		target.surface_set_name(surface, source.surface_get_name(surface))


static func refractive_material(material: Dictionary) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = preload("res://shaders/ember_voxel_refractive.gdshader")
	result.set_meta("optics_parameters",preload("res://scripts/ember_voxel_material_profiles.gd").optics_parameters(material))
	result.set_meta("optics_role",preload("res://scripts/ember_voxel_material_profiles.gd").palette_role(material,1))
	var optics: Dictionary = preload("res://scripts/ember_voxel_material_profiles.gd").optics_parameters(material)
	for key in optics:
		if key not in ["enabled","finish"]: result.set_shader_parameter("optics_"+key,Color(optics[key]) if key in ["cloud_light","cloud_deep"] else optics[key])
	return result


static func _apply_visual_materials(mesh: ArrayMesh, material: Dictionary = {}) -> void:
	load("res://scripts/ember_tree_surface.gd").apply_materials(mesh,material)
	var opaque := voxel_material()
	if material.get("object_surface",{}).get("style_rim",{}) != {}:
		opaque=opaque.duplicate() as ShaderMaterial
		preload("res://scripts/ember_voxel_material_profiles.gd").apply_rim(opaque,material)
	var transparent := voxel_transparent_material()
	# An explicit source opt-in selects optics; legacy alpha and ordinary roles stay unchanged.
	var refractive := refractive_material(material) if preload("res://scripts/ember_voxel_material_profiles.gd").optics_parameters(material).enabled else null
	# Resolve lazily: SurfaceMaterials already uses this builder for opaque props.
	var surface_materials = load("res://scripts/ember_voxel_surface_materials.gd")
	for surface in mesh.get_surface_count():
		var channel := mesh.surface_get_name(surface)
		if channel in ["tree_bark","tree_leaves","solid_surface"]:continue
		mesh.surface_set_material(
			surface,
			surface_materials.water_material() if channel == "water"
			else surface_materials.foam_material() if channel == "water_foam"
			else refractive if refractive != null else transparent if channel == "transparent" else opaque,
		)


static func _append_surface_fill_overlay(model: Dictionary, mesh: ArrayMesh, voxel_size: float) -> void:
	# Explicit column fills are shared Surface data, even on a placed prop.
	# Ordinary per-voxel glass/transparency keeps its original prop semantics.
	var fills := PackedByteArray(model.get("surfaceFillMaterials", []))
	if not fills.has(EmberVoxelSurfaceMesher.SURFACE_FILL_WATER):
		return
	for surface in mesh.get_surface_count():
		if mesh.surface_get_name(surface) == "water": return
	var resource := EmberVoxelModelResource.new()
	var size := VoxMesher.ember_grid_size(model)
	resource.voxels_per_block = VoxMesher.voxels_per_block(model)
	resource.size_blocks = Vector3i(int(float(size.x)/resource.voxels_per_block), int(float(size.y)/resource.voxels_per_block), int(float(size.z)/resource.voxels_per_block))
	resource.height_voxels = size.y
	resource.palette = VoxMesher._model_colors(model)
	resource.voxels = VoxMesher.model_channel(model, "voxels")
	resource.surface_fill_levels = PackedInt32Array(model.get("surfaceFillLevels", []))
	resource.surface_fill_materials = fills
	resource.surface_fill_palette = PackedByteArray(model.get("surfaceFillPalette", []))
	EmberVoxelSurfaceMesher.append_water_overlay(resource, mesh, Vector3i.ZERO, size, voxel_size)


static func _terrain_collision_mesh(mesh: ArrayMesh) -> ArrayMesh:
	# A visual water plane must never become a walkable collider on a prefab.
	var has_water := false
	for surface in mesh.get_surface_count():
		if mesh.surface_get_name(surface) in ["water", "water_foam"]:
			has_water = true
			break
	if not has_water: return mesh
	var terrain := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		if mesh.surface_get_name(surface) in ["water", "water_foam"]: continue
		terrain.add_surface_from_arrays(mesh.surface_get_primitive_type(surface), mesh.surface_get_arrays(surface))
	return terrain


static func _set_pack_owner(node: Node, scene_owner: Node) -> void:
	for child in node.get_children():
		child.owner = scene_owner
		_set_pack_owner(child, scene_owner)


static func _ember_size(_model_id: String, prefab: Dictionary, _visual: ArrayMesh) -> Vector3i:
	return VoxMesher.ember_grid_size(model_of(prefab))


static func _build_visual_mesh(
	_model_id: String,
	prefab: Dictionary,
	vw: float,
	stats: Dictionary,
) -> ArrayMesh:
	var model := model_of(prefab)
	if load("res://scripts/ember_voxel_solid_surface.gd").active(model):return load("res://scripts/ember_voxel_solid_surface.gd").build(model)
	var tree_surface=load("res://scripts/ember_tree_surface.gd")
	if tree_surface.active(model):return tree_surface.build(model)
	var from_json := _mesh_from_json(prefab, vw)
	if from_json != null:
		_append_surface_fill_overlay(model, from_json, vw)
		stats["json_mesh"] = int(stats.get("json_mesh", 0)) + 1
		return from_json
	stats["missing_mesh"] = int(stats.get("missing_mesh", 0)) + 1
	return null


static func _mesh_from_json(prefab: Dictionary, vw: float) -> ArrayMesh:
	var mesh := VoxMesher.build_from_ember_model(model_of(prefab), vw)
	if mesh.get_surface_count() == 0:
		var model := model_of(prefab)
		var size := VoxMesher.ember_grid_size(model)
		var values: Variant = model.get("voxels", [])
		if not bool(prefab.get("_nativeGodotVoxel", false)) or values.size() != size.x * size.y * size.z:
			return null
	return mesh


static func _body_mesh(
	_model_id: String,
	_prefab: Dictionary,
	model: Dictionary,
	vw: float,
	size: Vector3i,
) -> ArrayMesh:
	var skip := EmberVoxelLight.skip_mask(model, size)
	if skip.is_empty():
		return null
	var from_json := VoxMesher.build_from_ember_model(model, vw, skip)
	if from_json.get_surface_count() > 0:
		return from_json
	return null


static func _collision_mesh(model: Dictionary, vw: float) -> ArrayMesh:
	var collision := VoxMesher.model_channel(model, "collisionVoxels")
	var raw: Variant = model.get("collisionVoxels", [])
	if raw.size() == 0:
		if not model.get("treeSurface",{}).is_empty():return VoxMesher.build_from_ember_model(model,vw)
		return null
	var voxels := VoxMesher.model_channel(model, "voxels")
	var skip := PackedByteArray()
	skip.resize(voxels.size())
	for index in voxels.size():
		skip[index] = 1 if voxels[index] == 0 or collision[index] == 0 else 0
	var built := VoxMesher.build_from_ember_model(model, vw, skip)
	return built if built.get_surface_count() > 0 else ArrayMesh.new()


static func _make_tree(
	model_id: String,
	model: Dictionary,
	size: Vector3i,
	vw: float,
	tile_size: float,
	visual_mesh: ArrayMesh,
	shadow_mesh: ArrayMesh,
	collision_mesh: ArrayMesh = null,
) -> EmberVoxelProp:
	var w := size.x * vw
	var d := size.z * vw
	var inner_pos := Vector3(-w * 0.5, 0.0, -d * 0.5)
	inner_pos += Vector3(model.get("solidSurface", {}).get("building_offset", Vector3.ZERO)) * (vw * VoxMesher.voxels_per_block(model))
	var root := EmberVoxelProp.new()
	root.name = model_id
	root.model_id = model_id
	if not model.get("solidSurface",{}).is_empty():root.set_meta("ember_solid_source",true)
	if not model.get("externalSurface",{}).is_empty():root.set_meta("ember_external_source",true)
	root.voxels_per_block = VoxMesher.voxels_per_block(model)
	root.block_world_size = tile_size
	var visual := MeshInstance3D.new()
	visual.name = "Mesh"
	visual.mesh = visual_mesh
	var entry:Dictionary=model.get("solidSurface",{}).get("building_entry",{})
	if not entry.is_empty():visual_mesh.set_meta("ember_building_entry",{"point":entry.point*vw,"normal":entry.normal})
	# Published branch surfaces already use the centred trunk frame. The voxel
	# collider keeps the positive-grid adapter below; both meet at the same trunk.
	var visual_origin:=Vector3.ZERO if load("res://scripts/ember_tree_surface.gd").active(model) else inner_pos
	visual.position = visual_origin
	visual.set_meta("ember_block_position", visual_origin)
	var casts := bool(model.get("emissiveCastsLight", false))
	var suppress := bool(model.get("emissiveSuppressHostShadow", false))
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if casts:
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not suppress:
			var body_mi := MeshInstance3D.new()
			body_mi.name = "ShadowBody"
			body_mi.mesh = shadow_mesh if shadow_mesh != null else ArrayMesh.new()
			body_mi.position = inner_pos
			body_mi.set_meta("ember_block_position", inner_pos)
			body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			body_mi.layers = EmberLights.SHADOW_LAYER_LAMP_HOST
			root.add_child(body_mi)
		elif not suppress:
			visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(visual)
	if bool(model.get("physical", false)) and visual.mesh != null:
		var body := StaticBody3D.new()
		body.name = "Collision"
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		shape.name = "Shape"
		var physics_mesh := collision_mesh if collision_mesh != null else _terrain_collision_mesh(visual.mesh)
		if physics_mesh.get_surface_count() > 0:
			shape.shape = physics_mesh.create_trimesh_shape()
		# Keep generated slots stable for authored descendants and Undo.
		# A null shape has no physics; leave disabled as an instance override.
		shape.position = inner_pos
		shape.set_meta("ember_block_position", inner_pos)
		body.add_child(shape)
		root.add_child(body)
	if casts:
		_add_omni_slot(root, model, inner_pos, size, vw)
	root.configure_voxel_scale(root.voxels_per_block, tile_size)
	return root


static func _add_omni_slot(
	root: Node3D,
	model: Dictionary,
	inner_pos: Vector3,
	size: Vector3i,
	vw: float,
) -> void:
	var shadows := bool(model.get("emissiveLightShadows", false))
	var range_tiles := float(model.get("emissiveLightRange", 2.0))
	var strength := float(model.get("emissiveStrength", 0.75))
	var sum := EmberVoxelLight.summarize(model)
	var local := Vector3(0.0, size.y * vw * 0.72, 0.0)
	if not sum.is_empty():
		var cx := float(sum["cx"])
		var cy := float(sum["cy"])
		var cz := float(sum["cz"])
		var off_raw: Variant = model.get("emissiveLightOffset", {})
		if typeof(off_raw) == TYPE_DICTIONARY:
			var off: Dictionary = off_raw
			cx += float(off.get("x", 0))
			cy += float(off.get("y", 0))
			cz += float(off.get("z", 0))
		local = EmberVoxelLight.local_from_cell(inner_pos, cx, cy, cz, vw)
	var light := EmberLights.make_omni(
		"Omni",
		local,
		Color(1.0, 0.69, 0.34),
		range_tiles,
		strength,
		shadows,
		1.0,
	)
	light.set_meta("ember_block_position", local)
	light.set_meta("ember_range_blocks", maxf(1.0, range_tiles))
	root.add_child(light)
