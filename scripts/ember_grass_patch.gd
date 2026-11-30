@tool
extends Node3D
## Scene-owned editable scatter of the accepted painted tuft. Only parameters
## are saved; meshes/instances follow the existing map surface and material bank.
const Styles = preload("res://scripts/ember_material_look_bake.gd")
const DiagnosticEvents=preload("res://scripts/ember_world_diagnostic_events.gd")
const Fixture = preload("res://scripts/prototypes/ember_painted_light_fixture.gd")
const Materials = preload("res://scripts/ember_voxel_surface_materials.gd")
const Detail = preload("res://scripts/ember_detail_scatter.gd")
const PatternBake = preload("res://scripts/ember_detail_pattern_bake.gd")
const FlowerCover = preload("res://scripts/ember_flowered_grass.gd")
const FoliageVolume = preload("res://scripts/ember_foliage_volume.gd")
const LeafCover = preload("res://scripts/ember_ground_leaf_cover.gd")
const SurfaceCover := preload("res://scripts/ember_surface_cover.gd")
const CrystalGrowth := preload("res://scripts/ember_crystal_growth.gd")
const Moss = preload("res://scripts/ember_object_moss.gd")
const Storage = preload("res://scripts/prototypes/ember_derived_data_cache.gd")
const GrassProfile = preload("res://scripts/ember_grass_profile.gd")
const GRASS_CARD_ATLAS = preload("res://content/terrain_materials/textures/grass-cards-runtime.png")
const GRASS_CARD_MESH = preload("res://prefabs/voxels/meshes/grass_card_contour.res")
static var _native_grass_mesh: ArrayMesh

static func grass_render_mesh() -> ArrayMesh:
	if _native_grass_mesh==null:
		_native_grass_mesh=GrassProfile.native_card_mesh(GRASS_CARD_MESH)
	return _native_grass_mesh

const Preparation = preload("res://scripts/ember_detail_preparation.gd")
@export_storage var detail_kind := 0:
	set(value):
		detail_kind = clampi(value, 0, SurfaceCover.SNOW); _coloured_meshes.clear(); _dirty = true
		if is_inside_tree(): _sync_cover_tile()
@export_storage var cover_pattern: EmberCompactTerrainPattern:
	set(value):
		if cover_pattern != null and cover_pattern.changed.is_connected(_cover_changed): cover_pattern.changed.disconnect(_cover_changed)
		cover_pattern = value
		if cover_pattern != null: cover_pattern.changed.connect(_cover_changed)
		_cover_changed()
var _cover_preview: EmberCompactTerrainPattern
@export_storage var detail_preset: Resource:
	set(value):
		if detail_preset is PatternBake.Preset and detail_preset.geometry != null:
			if detail_preset.changed.is_connected(_pattern_changed): detail_preset.changed.disconnect(_pattern_changed)
			if detail_preset.geometry.geometry_changed.is_connected(_pattern_changed): detail_preset.geometry.geometry_changed.disconnect(_pattern_changed)
			if detail_preset.generator_recipe != null and detail_preset.generator_recipe.changed.is_connected(_pattern_changed): detail_preset.generator_recipe.changed.disconnect(_pattern_changed)
		detail_preset = value
		if detail_preset != null and PatternBake.validation_errors(detail_preset).is_empty():
			detail_preset.changed.connect(_pattern_changed)
			detail_preset.geometry.geometry_changed.connect(_pattern_changed)
			if detail_preset.generator_recipe != null: detail_preset.generator_recipe.changed.connect(_pattern_changed)
		_pattern_changed()
@export_storage var detail_variant := 0
@export_storage var detail_mixed := true
@export_storage var flower_growth := 0:
	set(value):
		flower_growth = value
		_dirty = true
		_wake_preparation()
@export_storage var planting_mound_height := 0.14:
	set(value):
		planting_mound_height = value
		_dirty = true
		_wake_preparation()
var _mound_visual: Node3D
var _mound_signature: Array = []
## Local soil rectangle in metres. Empty keeps sampling the map/object surface.
@export_storage var planting_bounds := Rect2():
	set(value):
		planting_bounds = value
		_dirty = true
		_area_valid = false
		if is_inside_tree(): _wake_preparation()
var _pattern_data: Dictionary = {}
@export_storage var painted_only := false:
	set(value):
		painted_only=value
		if is_inside_tree():
			_sync_cover_tile()
			Preparation.moved_sleeping_patch(self)
var _density_decode_error:=""
var _density_bad_blob:=PackedByteArray()
var _density_storage_valid:=true
var _encoded_density: PackedByteArray
var density_cells: Dictionary = {}:
	set(value):
		# Brush/history already replace complete snapshots. Keep the stored one
		# immutable so property-list refreshes can reuse validation safely, with
		# no hash collisions, stale aliases or another full mask copy in RAM.
		density_cells = value.duplicate()
		density_cells.make_read_only()
		_encoded_density.clear()
		_density_storage_valid=Detail.validation_errors(density_cells).is_empty()
		_dirty = true
		_wake_preparation()
		_invalidate_moss_neighbors()
		_density_decode_error="";_density_bad_blob=PackedByteArray()
var density_mask:PackedByteArray=PackedByteArray():
	get:return _density_bad_blob if not _density_decode_error.is_empty() else _saved_density_mask()
	set(value):
		var decoded:=Detail.decode_mask(value)
		if not decoded.error.is_empty():
			_density_decode_error=decoded.error;_density_bad_blob=value;_dirty=true
		else:density_cells=decoded.cells
@export_range(0.0, 1.0, 0.05) var detail_jitter := 0.8:
	set(value): detail_jitter = value; _dirty = true
@export_range(0.0, 0.75, 0.05) var detail_variation := 0.25:
	set(value): detail_variation = value; _dirty = true
@export_range(0.0, 180.0, 5.0) var detail_yaw := 180.0:
	set(value): detail_yaw = value; _dirty = true
var _detail_preview: Dictionary = {}:
	set(value):
		_detail_preview = value
		_wake_preparation() # Existing brush drafts respond immediately, even on a sleeping patch.
		_invalidate_moss_neighbors()
var _detail_transform_cache: Dictionary = {}
var _detail_cache_key := 0
## Content address of the painted transforms, used by the offline map packer.
var prepared_placement_key := ""
var native_foliage_owner: WeakRef

func native_foliage_query() -> Dictionary:
	var consumer: Node = native_foliage_owner.get_ref() if native_foliage_owner != null else null
	return consumer.query_patch(self) if consumer != null else {"claimed":false,"active":false,"instances":0,"group_id":-1}

func set_native_foliage_owner(consumer: Node) -> void:
	native_foliage_owner = weakref(consumer) if consumer != null else null
	Preparation.cancel_patch(self)
	_dirty = true; _rebuilding = false; _detail_resident = false
	_detail_transform_cache.clear()
	if is_instance_valid(_visual):
		_visual.multimesh = null; _visual.material_override = null; _visual.hide()
	set_process(consumer == null)
	if consumer == null and is_inside_tree(): _register_detail_poll()

func native_foliage_material(map: EmberMapLoader, projection: Node3D) -> ShaderMaterial:
	var material := Materials.compact_flower_material()
	var source = projection.document
	var slot: int = source.palette_surface_roles.find("grass")
	Materials.set_compact_terrain_roles(material,source.palette_surface_roles,source.palette_material_ids,source.palette)
	material.set_shader_parameter("smooth_surface_enabled",true)
	material.set_shader_parameter("painterly_blades",true)
	if detail_kind == 3: FlowerCover.bind(material,cover_pattern,slot)
	else: _bind_grass_cards(material,slot)
	material.set_shader_parameter("ember_texture_world_unit",map.imported_tile_size)
	material.set_shader_parameter("material_light_mode",map.compact_material_light_mode)
	material.set_shader_parameter("material_gray_preview",map.compact_material_gray_preview)
	map.bind_voxel_light(material,0,map.imported_tile_size)
	return material

var detail_generations := 0
var detail_disk_hits := 0
static var _pebble_meshes: Dictionary = {}
@export var size_blocks := Vector2(5, 4):
	set(value):
		size_blocks = value.max(Vector2(0.1, 0.1))
		_dirty = true
		if is_inside_tree():Preparation.moved_sleeping_patch(self)
@export_range(0.0, 200.0, 1.0) var tufts_per_block := 100.0:
	set(value):
		tufts_per_block = value
		_dirty = true
@export_range(0.2, 4.0, 0.05) var tuft_size := 1.0:
	set(value):
		tuft_size = value
		_dirty = true
		if is_inside_tree():Preparation.moved_sleeping_patch(self)
@export var scatter_seed := 7:
	set(value):
		scatter_seed = value
		_dirty = true
var _dirty := true
var _rebuilding := false:
	set(value):
		if value and not _rebuilding:
			_diagnostic_generation+=1
			if DiagnosticEvents.active:_trace_cover("calculating", "PREPARE_SCATTER")
		elif not value and _rebuilding and _dirty:
			if DiagnosticEvents.active:_trace_cover("cancelled", "OBSOLETE_SCATTER")
		_rebuilding=value
		if not value:
			if _detail_context!=null:
				var context:RefCounted=_detail_context.get_ref()
				if is_instance_valid(context):context.resume_inflight_patch(self)
			_pending_material=null;_material_role_binding=false;_material_role_refreshes.clear()
var _pending_material:ShaderMaterial
var _diagnostic_generation:=0
var _trace_cover_wait := ""
var _trace_cover_session := 0

func _trace_cover(stage: String, reason: String, extra: Dictionary = {}) -> void:
	if not is_inside_tree() or not is_instance_valid(_map()): return
	var area := _world_area()
	extra.merge({"generation":_diagnostic_generation,"kind":detail_kind,"reason":reason,
		"bounds":AABB(Vector3(area.position.x,global_position.y,area.position.y),Vector3(area.size.x,0,area.size.y)),
		"render_node":(str(_visual.get_path()) as Variant) if is_instance_valid(_visual) else null})
	DiagnosticEvents.record(self, "cover", stage, extra)

func _trace_cover_blocked(reason: String) -> void:
	if not DiagnosticEvents.active or (_trace_cover_wait == reason and _trace_cover_session == DiagnosticEvents.session): return
	_trace_cover_wait = reason
	_trace_cover_session = DiagnosticEvents.session
	_trace_cover("queued", reason, {"generation":_diagnostic_generation+1,"representation":"scatter","request_reason":"ENTERED_PREPARE_RADIUS"})
var _material_role_binding:=false
var _material_role_refreshes:Dictionary={} # Latest profile commands only while role IO awaits.
var _detail_resident := false
var _detail_render_override := false
var _detail_native_visible := false

func set_detail_render_override(value:bool)->void:
	# Opt-in presentation consumer;placement,preparation and saves stay here.
	_detail_render_override=value
	if is_instance_valid(_visual):_visual.visible=_detail_native_visible and not value

func _notify_detail_scatter()->void:
	var map:=_map()
	if map!=null:map.detail_scatter_changed.emit(self)
var _detail_poll_projection_id := 0
var _detail_priority_pending := false
var _detail_fade_state:Array=[]
var _detail_poll_epoch:=-1
var _detail_poll_area:=Rect2()
var _detail_context:WeakRef
var _detail_context_projection_id:=0
var _map_owner:EmberMapLoader

func _wake_preparation() -> void:
	if native_foliage_owner != null and native_foliage_owner.get_ref() != null:
		native_foliage_owner.get_ref().release("Authored patch changed")
	set_process(true)
	if not is_inside_tree():return
	_detail_priority_pending=true
	var map:=_map()
	if map==null:return
	var projection := _detail_surface(map)
	if projection!=null:Preparation.for_projection(projection).prioritize(self)

func detail_preparation_pending() -> bool:
	return _detail_resident and (_dirty or _rebuilding)
var _look := 0
var _visual: MultiMeshInstance3D
var _leaf_decal: Decal
var _ice_decal_source: Texture2D
var _moss_preview := Vector3.ZERO
var _leaf_density_preview := -1.0
var _leaf_layer_stamp: Array = []
var _cover_tile_group: StringName
var _cover_tile_address := Vector2i.ZERO
var _cover_tile_kind := -1
var _folded_leaves: MeshInstance3D
static var _meshes: Dictionary = {}
static var _coloured_meshes: Dictionary = {}
var _transform := Transform3D.IDENTITY
var _revision := -1
var _surface_stamp:Array=[]
var _material_layout: Array = []
var _area_valid:=false
var _area_bounds:=Rect2()
var _area_map_id:=0
var _area_unit:=0.0
var _area_transform:=Transform3D.IDENTITY
var _area_painted:=false
var _area_size:=Vector2.ZERO
var _area_tuft_size:=0.0

func _init()->void:
	# The default dictionary also needs the snapshot contract before any caller
	# can access it; member initializers do not invoke their own setters.
	density_cells={}

func _get_property_list()->Array[Dictionary]:
	# Only these two properties have dynamic storage. _validate_property would
	# enter GDScript for every inherited Node3D property on every scene-tree
	# refresh, even for distant patches. Keep the saved names/types unchanged.
	return [{"name":"density_cells","type":TYPE_DICTIONARY,"usage":PROPERTY_USAGE_NONE if _density_storage_valid else PROPERTY_USAGE_STORAGE},
		{"name":"density_mask","type":TYPE_PACKED_BYTE_ARRAY,"usage":PROPERTY_USAGE_STORAGE if _density_storage_valid else PROPERTY_USAGE_NONE}]

func _ready() -> void:
	# Establish the empty derived host during scene entry. Streaming later only
	# swaps disposable buffers/materials; adding a child for each newly prepared
	# patch repeatedly invalidates the editor's entire large scene tree.
	_ensure_visual()
	add_to_group(&"ember_grass_patches")
	if painted_only and _map() != null: _look = maxi(0, _map().world_look)
	_register_detail_poll.call_deferred()

func _is_ground_cover() -> bool:
	return detail_kind == LeafCover.KIND or detail_kind >= Moss.GROUND_KIND


func _enter_tree() -> void:
	if _is_ground_cover():
		_sync_cover_tile()


func _moss_group(address: Vector2i) -> StringName:
	return Detail.ground_cover_group(_map().get_instance_id(), _cover_tile_kind, address)


func _sync_cover_tile() -> void:
	var map := _map()
	var group := &""
	var address := Vector2i.ZERO
	if _is_ground_cover() and painted_only and map != null:
		set_notify_transform(true)
		var origin := map.to_local(global_position) / (map.imported_tile_size * Detail.PATCH_M)
		address = Vector2i(roundi(origin.x), roundi(origin.z))
		group = Detail.ground_cover_group(map.get_instance_id(), detail_kind, address)
	if group == _cover_tile_group: return
	_unregister_cover_tile()
	_cover_tile_group = group
	_cover_tile_address = address
	_cover_tile_kind = detail_kind
	if group != &"":
		add_to_group(group)
		_invalidate_moss_neighbors()


func _unregister_cover_tile() -> void:
	if _cover_tile_group == &"": return
	remove_from_group(_cover_tile_group)
	_invalidate_moss_neighbors()
	_cover_tile_group = &""


func _moss_neighbors() -> Dictionary:
	var result := {}
	if _cover_tile_kind < Moss.GROUND_KIND or _cover_tile_group == &"" or not is_inside_tree() or _map() == null: return result
	for z in range(-1, 2):
		for x in range(-1, 2):
			var offset := Vector2i(x, z)
			if offset == Vector2i.ZERO: continue
			var patch := get_tree().get_first_node_in_group(_moss_group(_cover_tile_address + offset))
			if patch != null: result[offset] = patch
	return result


func _invalidate_moss_neighbors() -> void:
	for patch in _moss_neighbors().values():
		if patch._dirty: continue
		patch._dirty = true
		patch._wake_preparation()


func _moss_halo(projection: Node3D, span: float) -> Dictionary:
	var neighbors := _moss_neighbors()
	var masks := {}
	for offset in neighbors:
		var patch: Node = neighbors[offset]
		masks[offset] = patch._detail_preview.get("cells", patch.density_cells)
	var halo := {}
	for y in range(-Moss.GROUND_HALO, Detail.CELLS + Moss.GROUND_HALO):
		for x in range(-Moss.GROUND_HALO, Detail.CELLS + Moss.GROUND_HALO):
			var cell := Vector2i(x, y)
			var offset := Vector2i(floori(float(x) / Detail.CELLS), floori(float(y) / Detail.CELLS))
			if not masks.has(offset): continue
			var weight := int(masks[offset].get(cell - offset * Detail.CELLS, 0))
			if weight <= 0: continue
			var point := to_global(Vector3(x + 0.5, 0.0, y + 0.5) * span)
			var floor_hit: Dictionary = projection.floor_surface_sample(point)
			if not floor_hit.get("solid", false): continue
			var water: Dictionary = projection.water_surface_sample(point)
			if water.get("wet", false) and water.position.y > floor_hit.position.y: continue
			halo[cell] = weight
	return halo

func _ensure_visual()->void:
	if is_instance_valid(_visual):return
	_visual=MultiMeshInstance3D.new()
	_visual.name="DerivedGrass"
	_visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.hide()
	add_child(_visual,false,Node.INTERNAL_MODE_BACK)

func _register_detail_poll() -> void:
	if native_foliage_owner != null and native_foliage_owner.get_ref() != null: return
	if not is_inside_tree() or (Engine.is_editor_hint() and owner == null) or not _detail_preview.is_empty(): return
	var map := _map()
	if map == null: return
	var projection := _detail_surface(map)
	if projection != null and (projection == map._native_cover_surface or projection.ground_style == 1):
		Preparation.for_projection(projection).sleep_patch(self)


func _detail_surface(map: EmberMapLoader) -> Node3D:
	if painted_only and _is_ground_cover() and is_instance_valid(map.authored_terrain3d):
		return map.native_cover_surface()
	var compact := map.get_node_or_null("DerivedCompactWorldTerrain") as Node3D
	return compact if compact != null and compact.document != null else null

func _notification(what:int)->void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and _is_ground_cover() and is_inside_tree():
		_sync_cover_tile()
	if what==NOTIFICATION_TRANSFORM_CHANGED and _detail_poll_projection_id!=0 and is_inside_tree():
		Preparation.moved_sleeping_patch(self)

func _exit_tree() -> void:
	_unregister_cover_tile()
	_detail_resident=false;_detail_native_visible=false
	set_detail_render_override(false)
	_notify_detail_scatter()
	# Undo/Redo can reattach this exact node without another _ready().
	_watch_object_surface(_map(),false)
	Preparation.cancel_patch(self)
	_detail_poll_projection_id = 0
	_detail_context=null;_detail_context_projection_id=0;_detail_poll_epoch=-1
	_map_owner=null
	_area_valid=false
	_dirty=true
	set_process(true)

func _world_area()->Rect2:
	var map:=_map()
	var unit:float=map.imported_tile_size
	var map_id:=map.get_instance_id()
	var current_transform:=global_transform
	if _area_valid and _area_map_id==map_id and _area_unit==unit and _area_transform==current_transform and _area_painted==painted_only and _area_size==size_blocks and _area_tuft_size==tuft_size:
		return _area_bounds
	var area:=Rect2(Vector2.ZERO,Vector2.ONE*Detail.PATCH_M) if painted_only else Rect2(-size_blocks*0.5,size_blocks)
	if planting_bounds.has_area(): area = planting_bounds
	var low:=Vector2.INF;var high:=-low
	for p in [area.position,Vector2(area.end.x,area.position.y),area.end,Vector2(area.position.x,area.end.y)]:
		var world:=to_global(Vector3(p.x*unit,0,p.y*unit));var q:=Vector2(world.x,world.z)
		low=low.min(q);high=high.max(q)
	_area_bounds=Rect2(low,high-low).grow(0.35*unit*tuft_size)
	_area_map_id=map_id;_area_unit=unit;_area_transform=current_transform
	_area_painted=painted_only;_area_size=size_blocks;_area_tuft_size=tuft_size;_area_valid=true
	return _area_bounds

func _watch_object_surface(map:EmberMapLoader,active:bool)->void:
	if map==null:return
	var connected:=map.surface_object_changed.is_connected(_object_surface_changed)
	if active:
		if not connected:map.surface_object_changed.connect(_object_surface_changed)
	elif connected:map.surface_object_changed.disconnect(_object_surface_changed)

func _object_surface_changed(bounds:AABB)->void:
	# Unloaded patches hold no placement buffers. Placement inputs are rebuilt
	# on return; do not scan the entire distant meadow per object. Unpainted
	# scatter also snapshots object obstruction bounds before awaiting cache IO.
	if not _detail_resident:_dirty=true;return
	if not is_inside_tree() or _map()==null:return
	if _world_area().intersects(Rect2(Vector2(bounds.position.x,bounds.position.z),Vector2(bounds.size.x,bounds.size.z)),true):_dirty=true


func apply_voxel_light_settings(map: EmberMapLoader) -> void:
	for material in _material_targets():map.bind_voxel_light(material, _look, map.imported_tile_size)

func _material_targets()->Array[ShaderMaterial]:
	# A cache await can hold a candidate while the old buffer remains visible.
	# Preview/light edits must reach both, without regenerating placement.
	var targets:Array[ShaderMaterial]=[]
	if is_instance_valid(_visual) and _visual.material_override is ShaderMaterial:targets.append(_visual.material_override)
	if _pending_material!=null and not _material_role_binding and _pending_material not in targets:targets.append(_pending_material)
	return targets


func set_material_light(mode: int, gray: bool) -> void:
	for material in _material_targets():
		material.set_shader_parameter("material_light_mode", mode)
		material.set_shader_parameter("material_gray_preview", gray)
		Materials.refresh_existing_terrain_features(material)


func refresh_shared_material(pattern: EmberCompactTerrainPattern = null, id := "") -> void:
	if detail_kind == 2: return # This source keeps its own palette, independent of terrain artwork.
	if detail_kind == Moss.GROUND_KIND:
		if pattern == null or id == "moss":
			_dirty = true
			_wake_preparation()
		return
	var map := _map()
	if map == null: return
	var projection = map._visual_surface_projection
	if not is_instance_valid(projection) or projection.document == null: return
	var source = projection.document
	if _material_role_binding:
		if pattern==null:
			_material_role_refreshes.clear();_material_role_refreshes[""]=[pattern,id]
		else:
			for slot in source.palette_surface_roles.size():
				if source.material_id_for_palette(slot)==id:
					_material_role_refreshes[id]=[pattern,id];break
	for material in _material_targets():
		if detail_kind == 1:
			Materials.set_compact_terrain_roles(material, PackedStringArray(["stone"]), PackedStringArray(["cartoon_stone"]), PackedColorArray(), {id: pattern} if pattern != null else {})
			continue
		if pattern == null:
			Materials.set_compact_terrain_roles(material, source.palette_surface_roles, source.palette_material_ids, source.palette)
			if detail_kind == 0 and _look == 0:
				_bind_grass_cards(material, source.palette_surface_roles.find("grass"))
			if detail_kind == 3:
				FlowerCover.bind(material,_cover_preview if _cover_preview != null else cover_pattern,source.palette_surface_roles.find("grass"))
		else:
			for slot in source.palette_surface_roles.size():
				if source.material_id_for_palette(slot) != id: continue
				Materials.update_grass_light_profile(material, slot, pattern)
				Materials.update_style_rim_profile(material, slot, pattern)


func set_world_look(value: int) -> void:
	_look = maxi(0, value)
	_dirty = true
	_notify_detail_scatter()


func refresh_grass_profile() -> void:
	if detail_kind != 0:
		return
	_dirty = true
	_wake_preparation()
	_notify_detail_scatter()


func is_detail_stone() -> bool:
	return painted_only and (detail_kind == 1 or (detail_kind == 2 and detail_preset is PatternBake.Preset and detail_preset.kind == PatternBake.Preset.KIND_GENERATED_VOLUME and detail_preset.generator_recipe != null and detail_preset.generator_recipe.generator_id == "rock"))


func prepared_look_mesh(look: int) -> ArrayMesh:
	if detail_kind == 3: return FlowerCover.mesh(_cover_preview if _cover_preview != null else cover_pattern, flower_growth)
	# Small ground stones keep their faceted shape; the voxel world omits this decoration.
	if is_detail_stone(): look = 1
	if detail_kind == 2: return _pattern_data.variants[detail_variant].meshes[look] if not _pattern_data.is_empty() else ArrayMesh.new()
	if detail_kind == 1: return _pebble_look_mesh(look)
	if not _meshes.has(look):
		if look == 0:
			_meshes[look] = grass_render_mesh()
		else:
			# Preserve the accepted voxel silhouette independently of the new detailed blades.
			var original: ArrayMesh = load("res://prefabs/voxels/meshes/environment_review_grass.res").mesh
			_meshes[look] = Styles.grass_mesh(original, look, Fixture.grass_tuft_outline(), {"pixel_m": 0.0625, "coverage": true})
	return _meshes[look]


func prepared_coloured_look_mesh(look: int, slot: int) -> ArrayMesh:
	if detail_kind == 3 or (detail_kind == 0 and look == 0): return prepared_look_mesh(look) # Cards keep local atlas UVs; the material owns their palette slot.
	if detail_kind == 2: return prepared_look_mesh(look)
	if detail_kind == 1: slot = 0
	var key := Vector3i(detail_kind,look,slot)
	if _coloured_meshes.has(key): return _coloured_meshes[key]
	var mesh := prepared_look_mesh(look)
	var arrays := mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	for i in colors.size():
		colors[i] = Color(1,0,0,float(slot)/255.0)
		uv[i] = Vector2(slot,slot)/255.0
		uv2[i] = Vector2(float(slot)/255.0,0)
	arrays[Mesh.ARRAY_COLOR] = colors; arrays[Mesh.ARRAY_TEX_UV] = uv; arrays[Mesh.ARRAY_TEX_UV2] = uv2
	if detail_kind == 1:
		for channel in range(Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM3 + 1): arrays[channel] = null
	var colored := ArrayMesh.new(); colored.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_coloured_meshes[key] = colored
	return colored


func _process(_delta: float) -> void:
	if native_foliage_owner != null and native_foliage_owner.get_ref() != null: return
	var began:=Time.get_ticks_usec()
	var map := _map()
	if map == null: return
	var projection := _detail_surface(map)
	if projection == null: return
	var context:RefCounted=_detail_context.get_ref() if _detail_context!=null else null
	if context==null or context._released or _detail_context_projection_id!=projection.get_instance_id():
		context=Preparation.for_projection(projection)
		_detail_context=weakref(context);_detail_context_projection_id=projection.get_instance_id();_detail_poll_epoch=-1
	var epoch:int=context.detail_poll_epoch() if not Engine.is_editor_hint() else -1
	# Size edits mark dirty; paint mode, transforms and map scale are checked here.
	# Thus unchanged residents need no bounds query, including its map lookup.
	if epoch>=0 and epoch==_detail_poll_epoch and _detail_resident and not _dirty and _revision==projection.column_revision() and global_transform==_transform and _area_valid and painted_only==_area_painted and map.imported_tile_size==_area_unit:
		# A queued rebuild already owns admission for this unchanged epoch.
		# Repeating bounds/residency checks for every cold patch can consume the
		# entire shared budget before any queued rebuild receives a turn.
		if _rebuilding:
			context.finish_detail(began)
			return
		if _is_ground_cover():
			context.finish_detail(began)
			return
		if is_instance_valid(_visual) and _visual.material_override is ShaderMaterial and _detail_fade_state.size()==6:
			var material:=_visual.material_override as ShaderMaterial
			if material.get_instance_id()==_detail_fade_state[0] and material.shader.get_instance_id()==_detail_fade_state[1] and (material.get_shader_parameter("ember_anomaly_prepared")==true)==_detail_fade_state[5]:
				_move_detail_fade_anchor(projection.detail_fade_world_anchor(), material)
				context.finish_detail(began)
				return
	var area:=_world_area()
	_update_detail_patch(map,projection)
	_detail_poll_epoch=epoch;_detail_poll_area=area
	context.finish_detail(began)

func _update_detail_patch(map:EmberMapLoader,projection:Node3D)->void:
	var resident:bool=projection.detail_area_resident(_world_area(),_detail_resident)
	if not resident:
		_watch_object_surface(map,false)
		if _detail_resident:
			_detail_resident=false
			if DiagnosticEvents.active:_trace_cover("released", "OUTSIDE_RETAIN_RADIUS", {"generation":_diagnostic_generation+int(not _trace_cover_wait.is_empty())})
			Preparation.cancel_patch(self)
			_dirty=true
			_detail_transform_cache.clear()
			_surface_stamp.clear()
			if is_instance_valid(_visual):
				_visual.multimesh=null
				_visual.material_override=null
				_visual.hide()
			_clear_leaf_cover()
			_release_planting_mound()
			_detail_fade_state.clear()
			_detail_native_visible=false
			_notify_detail_scatter()
		if (not Engine.is_editor_hint() or owner != null) and _detail_preview.is_empty():
			Preparation.for_projection(projection).sleep_patch(self)
		return
	if not _detail_resident: _trace_cover_wait = ""
	_detail_resident=true
	_watch_object_surface(map, not _is_ground_cover())
	_update_detail_fade(projection,map)
	if _rebuilding:return
	if projection.get("_live_brush_active") == true: return
	if _surface_stamp.is_empty() and not _dirty and is_instance_valid(_visual):_surface_stamp=_surface_signature(projection)
	if global_transform != _transform:_dirty=true
	if projection.column_revision()!=_revision:
		if not _dirty and _surface_signature(projection)!=_surface_stamp:_dirty=true
		_revision=projection.column_revision()
	if not _dirty: return
	# Residency/fade and all invalidators still run for a clean resident. Only a
	# rebuild needs ready terrain: do not rescan its tiles every rendered frame.
	if projection.editor_detail_active():
		if not projection.detail_area_ready(_world_area()):
			_trace_cover_blocked("WAITING_GROUND")
			return
	elif projection.pending_tile_count()>0:
		_trace_cover_blocked("WAITING_GROUND")
		return
	if Engine.is_editor_hint() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): return
	if not Engine.is_editor_hint() and not Preparation.for_projection(projection).available():
		_trace_cover_blocked("WAITING_FRAME_BUDGET")
		return
	_trace_cover_blocked("PREREQUISITES_READY")
	_trace_cover_wait = ""
	_dirty = false
	_transform = global_transform
	_revision = projection.column_revision()
	_rebuilding = true
	# Cold plants have no visible fade to update while awaiting their buffer.
	# The map checks their spatial validity when its streaming window moves.
	if OS.has_feature("template") and painted_only and detail_kind in [0,3] and projection.editor_detail_active() and _visual.multimesh==null:
		Preparation.for_projection(projection).suspend_inflight_patch(self)
	_rebuild.call_deferred(map, projection)


func _scatter_current(map: EmberMapLoader, projection: Node3D) -> bool:
	if native_foliage_owner != null and native_foliage_owner.get_ref() != null: return false
	if not _detail_resident:return false
	if not is_inside_tree() or not is_instance_valid(map) or not is_instance_valid(projection) or _detail_surface(map)!=projection or projection.get("_live_brush_active")==true or global_transform!=_transform or _dirty:return false
	if projection.column_revision()!=_revision:
		if _surface_signature(projection)!=_surface_stamp:return false
		_revision=projection.column_revision()
	return true


func _update_detail_fade(projection:Node3D,map:EmberMapLoader)->void:
	if not is_instance_valid(_visual) or not _visual.material_override is ShaderMaterial:return
	var material:=_visual.material_override as ShaderMaterial
	var active:bool=projection.editor_detail_active()
	var anchor:Vector3=projection.detail_fade_world_anchor()
	var fade:=Vector2(projection.detail_policy.detail_fade_begin_m,projection.detail_policy.detail_fade_end_m)*map.imported_tile_size
	var anomaly_active:bool=material.get_shader_parameter("ember_anomaly_prepared")==true
	var state:Array=[material.get_instance_id(),material.shader.get_instance_id(),active,anchor,fade,anomaly_active]
	if state==_detail_fade_state:return
	material.set_shader_parameter("world_detail_fade_enabled",active)
	material.set_shader_parameter("world_detail_fade_range",fade)
	_detail_fade_state=state
	_move_detail_fade_anchor(anchor,material,true)


func _move_detail_fade_anchor(anchor: Vector3, material: ShaderMaterial, force := false) -> void:
	if not force and (not _detail_fade_state[2] or _detail_fade_state[3]==anchor):return
	_detail_fade_state[3]=anchor
	var fully_faded:=false
	if _detail_fade_state[2] and not _detail_fade_state[5]:
		var area:=_area_bounds
		var focus:=Vector2(anchor.x,anchor.z)
		var end:float=_detail_fade_state[4].y
		# An entire patch outside the radial shader fade can skip its draw.
		fully_faded=focus.distance_squared_to(focus.clamp(area.position,area.end))>=end*end
	var local_visible:=not fully_faded and not (is_detail_stone() and _look==2)
	if force or local_visible!=_detail_native_visible:
		_detail_native_visible=local_visible
		_visual.visible=local_visible and not _detail_render_override
	if force or local_visible:
		if not material.has_meta("ember_shared_plant_material") or material.get_meta("ember_shared_fade_anchor",Vector3.INF)!=anchor:
			material.set_shader_parameter("world_detail_anchor",anchor)
			if material.has_meta("ember_shared_plant_material"):material.set_meta("ember_shared_fade_anchor",anchor)

func _surface_signature(projection:Node3D)->Array:
	if projection.has_method("paint_signature"): return projection.paint_signature(_world_area())
	var source=projection.document
	var map:=_map()
	var unit:float=map.imported_tile_size
	if planting_bounds.has_area():
		return [projection.get_instance_id(), "local-soil-v6", planting_bounds, flower_growth, planting_mound_height, global_transform,
			source.palette_surface_roles.duplicate(), source.palette_material_ids.duplicate(), source.palette.duplicate()]
	var area:=Rect2(Vector2.ZERO,Vector2.ONE*Detail.PATCH_M) if painted_only else Rect2(-size_blocks*0.5,size_blocks)
	var radius:=0.25 if painted_only else 0.128*1.18*tuft_size+0.035
	if painted_only and detail_kind==2:
		if not _pattern_data.is_empty() and _pattern_data.has("variants") and detail_variant<_pattern_data.variants.size():
			radius=0.0
			for mesh:ArrayMesh in _pattern_data.variants[detail_variant].meshes:
				var box:=mesh.get_aabb();radius=maxf(radius,maxf(box.size.x,box.size.z)*0.45*tuft_size*(1.0+detail_variation))
		else:radius=2.0
	var low:=Vector2.INF;var high:=-Vector2.INF
	for point in [area.position,Vector2(area.end.x,area.position.y),area.end,Vector2(area.position.x,area.end.y)]:
		var world:=to_global(Vector3(point.x*unit,0,point.y*unit))
		for offset in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,-1),Vector2(1,1)]:
			var local:=projection.to_local(world+Vector3(offset.x,0,offset.y)*radius*unit)
			var cell:=Vector2(local.x,local.z);low=low.min(cell);high=high.max(cell)
	# Four raw columns beyond the sampled footprint cover material blending too.
	low=(low-Vector2.ONE*4).max(Vector2.ZERO);high=(high+Vector2.ONE*4).min(Vector2(source.width-1,source.depth-1))
	var result:Array=[projection.get_instance_id(),projection.global_transform,projection.ground_style,source.width,source.depth,source.origin_y,source.palette_surface_roles.duplicate(),source.palette_material_ids.duplicate(),source.palette.duplicate()]
	if painted_only and not _is_ground_cover():
		var objects:Array=[];var world_area:=_world_area()
		var bounds:=AABB(Vector3(world_area.position.x,0,world_area.position.y),Vector3(world_area.size.x,0,world_area.size.y))
		for prop in map._solid_floor_candidates(bounds):
			objects.append(prop.detail_surface_signature())
		result[1]=[projection.global_transform,objects,"object-roots-v1"]
	for y in range(floori(low.y/64),floori(high.y/64)+1):
		for x in range(floori(low.x/64),floori(high.x/64)+1):result.append([Vector2i(x,y),projection.surface_tile_revision(Vector2i(x,y))])
	return result


func _map() -> EmberMapLoader:
	# Clean resident callbacks and their bounds queries use the same owner.
	# Cache only while attached: reparent/Undo exits the tree and clears this
	# node reference, while detached authoring queries still resolve ancestry.
	# Nodes are freed explicitly; this reference does not keep a deleted map alive.
	if is_instance_valid(_map_owner):return _map_owner
	var ancestor := get_parent()
	while ancestor != null:
		if ancestor is EmberMapLoader:
			if is_inside_tree():_map_owner=ancestor
			return ancestor
		ancestor = ancestor.get_parent()
	return null


func _bind_grass_cards(material: ShaderMaterial, slot: int) -> void:
	material.set_shader_parameter("flower_atlas", GRASS_CARD_ATLAS)
	material.set_shader_parameter("flower_palette_slot", float(slot))
	material.set_shader_parameter("flower_tint", Color.WHITE)


func _rebuild(map: EmberMapLoader, projection: Node3D) -> void:
	if not await _wait_preparation(map,projection): return
	if _is_ground_cover():
		await _rebuild_ground_cover(map, projection)
		return
	if is_instance_valid(_leaf_decal) or is_instance_valid(_folded_leaves): _clear_leaf_cover()
	if not painted_only and detail_kind in [0,3]:
		if not await Preparation.prepare_shader(detail_kind == 3 or _look == 0,self,func():return not _scatter_current(map,projection)):
			_rebuilding=false;_dirty=true;return
		if not await _wait_preparation(map,projection):return
	_ensure_visual() # Also supports a live script refresh of an older patch.
	if painted_only:
		await _rebuild_painted(map, projection)
		return
	# Admission only queues work. Surface scans belong to the shared budget;
	# painted patches establish their own stamp in _rebuild_painted below.
	_surface_stamp=_surface_signature(projection)
	var document = projection.document
	var slot: int = document.palette_surface_roles.find("grass")
	if slot < 0:
		_visual.hide()
		_rebuilding = false
		return
	_visual.show()
	# Both ordinary and local looks use the same palette/blend layout.
	var colored := prepared_coloured_look_mesh(_look,slot)
	var material := _visual.material_override as ShaderMaterial
	var layout := [document.palette_surface_roles.duplicate(),document.palette_material_ids.duplicate(),document.palette.duplicate(),_look == 0]
	if material == null or layout != _material_layout:
		material = Materials.compact_flower_material() if _look == 0 else Materials.compact_grass_material()
		Materials.set_compact_terrain_roles(material, document.palette_surface_roles, document.palette_material_ids, document.palette)
		_material_layout = layout
	if _look == 0: _bind_grass_cards(material, slot)
	material.set_shader_parameter("smooth_surface_enabled", true)
	material.set_shader_parameter("painterly_blades", true)
	material.set_shader_parameter("ember_texture_world_unit", map.imported_tile_size)
	material.set_shader_parameter("material_light_mode", map.compact_material_light_mode)
	material.set_shader_parameter("material_gray_preview", map.compact_material_gray_preview)
	# Port of the accepted grass-field scatter: 10 cm jittered grid, joined
	# noise patches, short broad silhouettes, no random pigment or tiny shadows.
	var rng := RandomNumberGenerator.new()
	rng.seed = scatter_seed
	var patches := FastNoiseLite.new()
	patches.seed = 7153 + scatter_seed - 7
	patches.frequency = 0.72
	patches.fractal_octaves = 2
	var transforms: Array[Transform3D] = []
	var unit := map.imported_tile_size
	var spacing := 1.0/sqrt(maxf(tufts_per_block, 0.01))
	var weights_cache := {}
	var blocked: Array[Rect2] = []
	for prop in get_tree().get_nodes_in_group(&"ember_solid_surface"):
		if not map.is_ancestor_of(prop): continue
		var visual := prop.get_node_or_null("Mesh") as MeshInstance3D
		if visual == null or visual.mesh == null: continue
		var bounds: AABB = prop.surface_floor_bounds() if prop.has_method("surface_floor_bounds") else visual.global_transform*visual.mesh.get_aabb()
		blocked.append(Rect2(Vector2(bounds.position.x,bounds.position.z),Vector2(bounds.size.x,bounds.size.z)))
	var preparation = Preparation.for_projection(projection)
	_pending_material=material
	var disk_key: String = await preparation.content_key(projection,_surface_stamp,[false,_look,size_blocks,tufts_per_block,tuft_size,scatter_seed,global_transform,unit,blocked],self,func():return not _scatter_current(map,projection))
	if not _scatter_current(map,projection): _rebuilding=false; _dirty=true; return
	var stored: Dictionary = await preparation.read_async(disk_key,self,func():return not _scatter_current(map,projection))
	if not await _wait_preparation(map,projection):return
	if stored.has(_look):
		_detail_transform_cache=stored;prepared_placement_key=disk_key
		transforms.assign(stored[_look]); detail_disk_hits+=1
		await _publish_scatter(transforms,colored,material,map,projection); return
	var smooth = preload("res://scripts/prototypes/ember_terrain_smooth_surface.gd")
	for z in floori(size_blocks.y/spacing):
		for x in floori(size_blocks.x/spacing):
			if x%16 == 0 and not preparation.available() and not await _wait_preparation(map,projection): return
			if tufts_per_block <= 0 or transforms.size() >= 20000: continue
			var p := -size_blocks*0.5+Vector2(x+0.5,z+0.5)*spacing+Vector2(rng.randf_range(-0.4,0.4),rng.randf_range(-0.4,0.4))*spacing
			var point := to_global(Vector3(p.x*unit, 0, p.y*unit))
			var obstruction := false
			for bounds in blocked:
				if bounds.has_point(Vector2(point.x,point.z)): obstruction = true; break
			if obstruction: continue
			var floor_hit: Dictionary = projection.floor_surface_sample(point)
			if not floor_hit.get("solid", false) or floor_hit.get("material_role") != "grass": continue
			var cell: Vector2i = floor_hit.cell
			var index: int = document.column_index(cell.x, cell.y)
			var water_level:int=document.column_value("water_levels",index)
			var ground_height:float=float(floor_hit.height_voxel)+1.0 if projection.height_source!=null else document.column_value("heights",index)
			if water_level>0 and water_level>ground_height:continue
			var weights: Dictionary = projection.height_source.material_weights(cell,weights_cache) if projection.height_source!=null and not projection.height_source.palette_ids.is_empty() else smooth.material_weights(document, cell, weights_cache)
			var grass: float = weights.get(slot, 0.0)
			if grass < 0.60: continue
			var patch := smoothstep(-0.35,0.32,patches.get_noise_2dv(p))
			var density := lerpf(0.78,1.0,patch)*lerpf(0.60,1.0,smoothstep(0.60,0.95,grass))
			if rng.randf() > density: continue
			var width := rng.randf_range(0.92,1.18)*tuft_size
			var height := lerpf(1.40,2.10,patch)*rng.randf_range(0.94,1.06)*tuft_size
			point = floor_hit.position
			if not _footprint_clear(point, (0.128*width+0.035)*unit, projection, unit): continue
			if _look > 0:
				var local := projection.to_local(point)
				var q := Vector2(local.x, local.z)
				local.y = float(document.origin_y + document.column_value("heights", index)) if _look == 2 else float(projection.LookBake.plane(projection._smooth_field(Vector2i(int(float(cell.x)/64), int(float(cell.y)/64))), q).height)
				point = projection.to_global(local)
			var local_basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(width,height,width)*unit)
			transforms.append(global_transform.affine_inverse()*Transform3D(local_basis, point))
	if not await _wait_preparation(map,projection): return
	_detail_transform_cache={_look:transforms};prepared_placement_key=disk_key;detail_generations+=1
	preparation.write(disk_key,_detail_transform_cache,func():return not _scatter_current(map,projection))
	await _publish_scatter(transforms, colored, material, map, projection)


func preview_moss_details(detail: Vector3) -> void:
	if detail_kind < Moss.GROUND_KIND: return
	_moss_preview = detail
	_dirty = true
	_wake_preparation()


func preview_leaf_details(detail: Vector3) -> void:
	if detail_kind != LeafCover.KIND: return
	_leaf_density_preview = detail.z if detail.x > 0.0 else -1.0
	_dirty = true
	_wake_preparation()


func _rebuild_ground_cover(map: EmberMapLoader, projection: Node3D) -> void:
	var moss := detail_kind == Moss.GROUND_KIND
	var elemental := SurfaceCover.is_elemental(detail_kind)
	var fire := detail_kind == SurfaceCover.FIRE
	var crystal := detail_kind == SurfaceCover.CRYSTAL
	var smolder := SurfaceCover.is_smolder(detail_kind)
	var snow := detail_kind == SurfaceCover.SNOW
	if snow: add_to_group(SurfaceCover.SNOW_GROUP)
	var projected_surface := fire or crystal or smolder or snow
	if fire: add_to_group(SurfaceCover.FIRE_PATCHES)
	if detail_kind == SurfaceCover.ICE: add_to_group(SurfaceCover.ICE_PATCHES)
	var tiled := moss or elemental
	if not elemental: add_to_group(Moss.PAINTED_GROUP if moss else LeafCover.PAINTED_GROUP)
	var cells: Dictionary = _detail_preview.get("cells", density_cells)
	_visual.hide()
	if not painted_only or not Detail.validation_errors(cells).is_empty() or not validation_errors().is_empty():
		_clear_leaf_cover()
		_rebuilding = false
		return
	_surface_stamp = _surface_signature(projection)
	var dry_cells := {}
	var moss_hits := {}
	var lower := INF
	var upper := -INF
	var unit := map.imported_tile_size
	var span := Detail.CELL_M * unit
	var preparation := Preparation.for_projection(projection)
	for cell: Vector2i in cells:
		if not preparation.available() and not await _wait_preparation(map, projection):
			return
		var point := to_global(Vector3(cell.x + 0.5, 0.0, cell.y + 0.5) * span)
		var floor_hit: Dictionary = projection.floor_surface_sample(point)
		if not floor_hit.get("solid", false):
			continue
		var water: Dictionary = projection.water_surface_sample(point)
		if water.get("wet", false) and water.position.y > floor_hit.position.y:
			continue
		var height := to_local(floor_hit.position).y
		lower = minf(lower, height)
		upper = maxf(upper, height)
		dry_cells[cell] = cells[cell]
		if moss:
			var east: Dictionary = projection.floor_surface_sample(point + Vector3.RIGHT * span * 0.5)
			var south: Dictionary = projection.floor_surface_sample(point + Vector3.BACK * span * 0.5)
			if east.get("solid", false) and south.get("solid", false):
				var east_slope: Vector3 = east.position - floor_hit.position
				var south_slope: Vector3 = south.position - floor_hit.position
				floor_hit.normal = south_slope.cross(east_slope).normalized()
			moss_hits[cell] = floor_hit
	if not _scatter_current(map, projection):
		_rebuilding = false
		_dirty = true
		return
	if dry_cells.is_empty():
		_clear_leaf_cover()
	else:
		# The authored tile name stays stable when the map grows north or west.
		var tile_seed := hash([_detail_preview.get("seed", scatter_seed), name])
		var leaf_size: float = _detail_preview.get("size", tuft_size)
		var texture: Texture2D
		if tiled:
			_leaf_layer_stamp.clear()
			texture = Moss.ground_texture(dry_cells, _moss_halo(projection, span), detail_kind, _cover_tile_address)
		else:
			var stamp := [dry_cells, tile_seed, leaf_size]
			if stamp == _leaf_layer_stamp and is_instance_valid(_leaf_decal):
				texture = _leaf_decal.texture_albedo
			if texture == null:
				texture = LeafCover.paint_texture(dry_cells, tile_seed, leaf_size)
			_leaf_layer_stamp = stamp
		if not await _wait_preparation(map, projection): return
		var moss_detail := _moss_preview if _moss_preview.x > 0.0 else Moss.saved_detail()
		var details: ArrayMesh
		if moss:
			details = Moss.ground_tuft_mesh(moss_hits, dry_cells, global_transform, unit, tile_seed, moss_detail)
		elif not elemental:
			var density := _leaf_density_preview if _leaf_density_preview >= 0.0 else LeafCover.preset.detail_density
			details = LeafCover.folded_mesh(dry_cells, global_transform, projection.floor_surface_sample, unit, tile_seed, leaf_size, density)
		var film_material: ShaderMaterial
		if detail_kind == SurfaceCover.WET or projected_surface:
			var patch_width := Detail.PATCH_M * unit
			var apron := float(Moss.GROUND_APRON) / Moss.GROUND_TEXTURE_SIZE
			if snow:
				details=await SurfaceCover.projected_film_budgeted(self,projection,global_transform,patch_width,
					texture,apron,64,preparation,_wait_preparation.bind(map,projection),_scatter_current.bind(map,projection))
				if not _scatter_current(map,projection):_rebuilding=false;_dirty=true;return
			else:
				details = SurfaceCover.projected_film(projection, global_transform, patch_width, texture, apron, projected_surface)
			film_material = ShaderMaterial.new()
			film_material.shader = preload("res://shaders/ember_ground_wet_film.gdshader") if detail_kind == SurfaceCover.WET else preload("res://shaders/ember_battle_surface_cover.gdshader")
			if snow: film_material.shader=SurfaceCover.snow_shader()
			film_material.set_shader_parameter("coverage_map", texture)
			if projected_surface:
				film_material.set_shader_parameter("fire", fire)
				film_material.set_shader_parameter("crystal", crystal)
				film_material.set_shader_parameter("smolder", smolder)
				film_material.set_shader_parameter("pattern_unit", unit)
				film_material.set_shader_parameter("snow", snow)
				if snow:
					SurfaceCover.bind_snow(film_material, unit)
					film_material.set_shader_parameter("snow_patch_extent", Vector2.ONE * patch_width * (1.0 + apron * 2.0))
				if smolder: SurfaceCover.bind_smolder(film_material, detail_kind)
			if crystal and details != null:
				details.surface_set_material(0, film_material)
				var tile := Rect2(Vector2.ZERO, Vector2.ONE * patch_width)
				details = CrystalGrowth.project(global_transform, tile, tile.grow(patch_width * apron), texture,
					projection.floor_surface_sample, unit, 24, details)
				film_material = null
		if not is_instance_valid(_leaf_decal):
			_leaf_decal = Decal.new()
			_leaf_decal.name = "DerivedGroundCover"
			_leaf_decal.cull_mask = LeafCover.GROUND_LAYER
			_leaf_decal.normal_fade = 0.4
			add_child(_leaf_decal, false, Node.INTERNAL_MODE_BACK)
		_leaf_decal.modulate = Color.WHITE if tiled else Color(0.78, 0.67, 0.57, 0.9)
		_leaf_decal.distance_fade_enabled = not tiled
		_leaf_decal.distance_fade_begin = 20.0 * unit
		_leaf_decal.distance_fade_length = 10.0 * unit
		_leaf_decal.upper_fade = 0.0 if tiled else 0.3
		_leaf_decal.lower_fade = 0.0 if tiled else 0.3
		var width := Detail.PATCH_M * unit
		_leaf_decal.position = Vector3(width * 0.5, (lower + upper) * 0.5, width * 0.5)
		var projected_width := width * (1.0 + 2.0 * Moss.GROUND_APRON / Moss.GROUND_TEXTURE_SIZE) if tiled else width
		_leaf_decal.size = Vector3(projected_width, upper - lower + unit, projected_width)
		_leaf_decal.texture_albedo = texture
		_ice_decal_source = texture if detail_kind == SurfaceCover.ICE else null
		_leaf_decal.albedo_mix = 0.28 if detail_kind == SurfaceCover.WET else 1.0
		_leaf_decal.texture_orm = SurfaceCover.ground_roughness(texture, detail_kind) if elemental and not projected_surface else null
		_leaf_decal.visible = not projected_surface
		if _ice_decal_source != null: refresh_battle_ice()
		if details != null and not is_instance_valid(_folded_leaves):
			_folded_leaves = MeshInstance3D.new()
			_folded_leaves.name = "DerivedGroundDetails"
			_folded_leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_folded_leaves.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			add_child(_folded_leaves, false, Node.INTERNAL_MODE_BACK)
		if is_instance_valid(_folded_leaves):
			var leaf_material: Material = null
			if elemental:
				leaf_material = film_material
			elif not moss:
				leaf_material = LeafCover.folded_material()
			_folded_leaves.material_override = leaf_material
			_folded_leaves.visibility_range_end = (12.0 if moss else 15.0) * unit
			_folded_leaves.visibility_range_end_margin = 3.0 * unit
			_folded_leaves.mesh = details
			_folded_leaves.visible = details != null
			if snow and details != null and not Engine.is_editor_hint():
				load("res://scripts/ember_snow_runtime.gd").ensure(map).register_patch(self, film_material, float(Moss.GROUND_APRON)/Moss.GROUND_TEXTURE_SIZE)
		if fire: refresh_fire_battle_area()
	_rebuilding = false
	if DiagnosticEvents.active:_trace_cover("published", "PROJECTED_COVER_ASSIGNED", {"representation":"projected-cover","empty":dry_cells.is_empty()})


func refresh_snow_settings() -> void:
	if detail_kind != SurfaceCover.SNOW or not is_instance_valid(_folded_leaves): return
	var material := _folded_leaves.material_override as ShaderMaterial
	if material != null: SurfaceCover.bind_snow(material, _map().imported_tile_size)


func refresh_fire_battle_area() -> void:
	if not is_instance_valid(_folded_leaves) or _folded_leaves.material_override == null: return
	var map := _map()
	if map == null: return
	var area: Rect2 = map.get_meta(SurfaceCover.FIRE_BATTLE_AREA, Rect2())
	_folded_leaves.material_override.set_shader_parameter("suppression", Vector4(area.position.x, area.position.y, area.end.x, area.end.y))


func refresh_battle_ice() -> void:
	if _ice_decal_source == null or not is_instance_valid(_leaf_decal): return
	var map := _map()
	if map != null:
		_leaf_decal.texture_albedo = SurfaceCover.mask_ice_decal(
			_ice_decal_source, _leaf_decal, map.get_meta(SurfaceCover.THAWED_ICE, {}),
		)


func _clear_leaf_cover() -> void:
	_leaf_layer_stamp.clear()
	_ice_decal_source = null
	if is_instance_valid(_leaf_decal):
		_leaf_decal.hide()
		_leaf_decal.texture_albedo = null
		_leaf_decal.texture_orm = null
	if is_instance_valid(_folded_leaves):
		_folded_leaves.hide()
		_folded_leaves.mesh = null


func _publish_scatter(transforms: Array[Transform3D], colored: ArrayMesh, material: ShaderMaterial, map: EmberMapLoader, projection: Node3D, buffer: Variant = null, baked := false) -> void:
	if not material.has_meta("ember_shared_plant_material"):
		map.bind_voxel_light(material, _look, map.imported_tile_size)
	var preparation=Preparation.for_projection(projection)
	while true:
		var features_ready:bool=Materials.prepare_terrain_features_step(material)
		if features_ready:break
		if not await preparation.wait_for_turn(self) or not _scatter_current(map,projection):
			_rebuilding=false;_dirty=true;return
	if not await _wait_preparation(map,projection):return
	var scatter := MultiMesh.new()
	if DiagnosticEvents.active:
		var reason := "UPLOAD_BAKED_BUFFER" if baked else "UPLOAD_WORKER_BUFFER" if buffer != null else "BUILD_MULTIMESH_BUFFER"
		_trace_cover("uploading", reason, {"instances":transforms.size()})
	scatter.transform_format = MultiMesh.TRANSFORM_3D
	scatter.mesh = colored
	if buffer is PackedFloat32Array:
		scatter.instance_count = buffer.size() / GrassProfile.BUFFER_STRIDE
		if not buffer.is_empty(): scatter.buffer = buffer
	elif detail_kind == 0:
		GrassProfile.fill_native(scatter, transforms, GrassProfile.settings())
	else:
		scatter.instance_count = transforms.size()
		for i in transforms.size():
			scatter.set_instance_transform(i, transforms[i])
	if not _scatter_current(map,projection):
		_rebuilding = false; _dirty = true; return
	# Feature program is already warm before this publication budget turn.
	_visual.material_override = material
	_visual.multimesh = scatter
	if DiagnosticEvents.active:_trace_cover("published", "MULTIMESH_ASSIGNED", {"representation":"scatter","instances":scatter.instance_count})
	_detail_native_visible = not (is_detail_stone() and _look == 2)
	_visual.visible = _detail_native_visible and not _detail_render_override
	_update_detail_fade(projection,map)
	# _scatter_current already validated the stamp; no await or source edit
	# occurs during this publication, so another complete scan is redundant.
	_rebuilding = false
	_detail_priority_pending=false
	_notify_detail_scatter()


func _saved_density_mask() -> PackedByteArray:
	if _encoded_density.is_empty():
		_encoded_density=Detail.encode_mask(density_cells)
	return _encoded_density


func validation_errors() -> Array[String]:
	var errors: Array[String] = []
	if not _density_storage_valid:
		errors=Detail.validation_errors(density_cells)
	if planting_bounds != Rect2():
		if (not planting_bounds.position.is_finite() or not planting_bounds.size.is_finite()
				or not planting_bounds.has_area() or planting_bounds.position.x < 0.0 or planting_bounds.position.y < 0.0
				or planting_bounds.end.x > Detail.PATCH_M or planting_bounds.end.y > Detail.PATCH_M):
			errors.append("Посадочная поверхность должна быть внутри участка деталей 4×4 м.")
		if not painted_only or detail_kind not in [0, 3]:
			errors.append("Посадочная поверхность поддерживает траву и цветы.")
	if not _density_decode_error.is_empty():errors.append(_density_decode_error)
	if detail_kind not in [0, 1, 2, 3] and not _is_ground_cover(): errors.append("Неизвестный набор деталей.")
	if detail_kind == 3: errors.append_array(FlowerCover.validation_errors(cover_pattern))
	if flower_growth not in [0, 1]: errors.append("Неизвестная форма роста цветов.")
	if not is_finite(planting_mound_height) or planting_mound_height < 0.0 or planting_mound_height > Detail.PATCH_M:
		errors.append("Некорректная высота посадочной горки.")
	if detail_kind == 2:
		errors.append_array(PatternBake.validation_errors(detail_preset))
		if detail_variant < 0 or detail_variant >= 8: errors.append("Некорректный вариант набора.")
		elif errors.is_empty():
			var count: int = PatternBake.variant_count(detail_preset)
			if detail_variant >= int(count): errors.append("В источнике нет этого варианта.")
	if not is_finite(tuft_size) or tuft_size < 0.2 or tuft_size > 4.0: errors.append("Некорректный размер деталей.")
	if not is_finite(detail_jitter) or detail_jitter < 0 or detail_jitter > 1: errors.append("Некорректный разброс.")
	if not is_finite(detail_variation) or detail_variation < 0 or detail_variation > 0.75: errors.append("Некорректная вариация размера.")
	if not is_finite(detail_yaw) or detail_yaw < 0 or detail_yaw > 180: errors.append("Некорректный разброс поворота.")
	return errors


func _pattern_changed(_indices := PackedInt32Array()) -> void:
	_pattern_data = {}; _detail_transform_cache.clear(); _dirty = true


func preview_cover(pattern: EmberCompactTerrainPattern) -> void:
	_cover_preview = pattern; _cover_changed()


func _cover_changed() -> void:
	if detail_kind != 3 or _visual == null or _visual.material_override == null: _dirty = true; return
	var pattern := _cover_preview if _cover_preview != null else cover_pattern
	if not FlowerCover.validation_errors(pattern).is_empty(): _dirty=true; _visual.hide(); return
	if _visual.multimesh.mesh != FlowerCover.mesh(pattern, flower_growth):
		_dirty = true; return # Existing rebuild invalidates sphere geometry when the authored shape changes.
	var map := _map()
	if map == null or map._visual_surface_projection == null: return
	var slot: int = map._visual_surface_projection.document.palette_surface_roles.find("grass")
	for material in _material_targets():FlowerCover.bind(material,pattern,slot)
	_visual.show()
	map.anomaly_materials_changed.emit()


func _pebble_look_mesh(look: int) -> ArrayMesh:
	if not _pebble_meshes.has(look):
		# Reuse the existing authored stone and its three converters once per process.
		var prop: EmberVoxelProp = load("res://prefabs/voxels/vox_painted_rock_group.tscn").instantiate()
		prop.set_world_look(1)
		var bounds: AABB = prop.get_node("Mesh").mesh.get_aabb()
		var scale_value := 0.12 / maxf(bounds.size.x, bounds.size.z)
		var bottom := Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
		var transform_value := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_value), -bottom * scale_value)
		for variant in [0, 1, 2]:
			var mesh: ArrayMesh
			if variant == 0: mesh = prop._living_for(null, "")
			else:
				prop.set_world_look(variant)
				mesh = prop.get_node("Mesh").mesh
			if mesh == null: mesh = prop._hull_mesh
			var surface := SurfaceTool.new(); surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			for part in mesh.get_surface_count(): surface.append_from(mesh, part, transform_value)
			_pebble_meshes[variant] = surface.commit()
		prop.free()
	return _pebble_meshes[look]


func _rebuild_painted(map: EmberMapLoader, projection: Node3D) -> void:
	var cells: Dictionary = _detail_preview.get("cells", density_cells)
	if (_detail_preview.has("cells") and not Detail.validation_errors(cells).is_empty()) or not validation_errors().is_empty():
		_visual.hide(); _rebuilding = false; return
	if detail_kind == 2:
		_pattern_data = await PatternBake.prepare(detail_preset,self)
		if not _scatter_current(map,projection): _rebuilding = false; _dirty = true; return
		if _pattern_data.has("error") or detail_variant >= _pattern_data.get("variants",[]).size():
			_visual.hide(); _rebuilding = false; return
	if not await _wait_preparation(map,projection): return
	var unit := map.imported_tile_size
	_sync_planting_mound(unit)
	var slot: int = projection.document.palette_surface_roles.find("grass") if detail_kind in [0,3] else 0
	if slot < 0: _visual.hide(); _rebuilding = false; return
	var flower_mound := detail_kind == 3 and flower_growth == 1 and planting_bounds.has_area() and planting_mound_height > 0.0
	if detail_kind in [0,3]:
		if not await Preparation.prepare_shader(detail_kind == 3 or _look == 0,self,func():return not _scatter_current(map,projection)):
			_rebuilding=false;_dirty=true;return
		if not await _wait_preparation(map,projection):return
	var colored := prepared_coloured_look_mesh(_look, slot)
	var source = projection.document
	var preparation = Preparation.for_projection(projection)
	var material_key := ""
	if OS.has_feature("template") and detail_kind in [0,3] and _cover_preview==null and not planting_bounds.has_area():
		# Runtime patches of the same kind share saved shading and the same
		# map-wide fade. The editor keeps private materials for live edits.
		material_key=Storage.digest([detail_kind,_look,slot,cover_pattern.get_instance_id() if detail_kind==3 else 0,
			source.palette_surface_roles,source.palette_material_ids,source.palette,map.compact_material_light_mode,map.compact_material_gray_preview,unit])
	var material:ShaderMaterial = preparation.packed_materials.get(material_key)
	if material==null:
		material = Materials.compact_flower_material() if detail_kind == 3 or (detail_kind == 0 and _look == 0) else Materials.compact_grass_material() if detail_kind == 0 else Materials.compact_terrain_material()
		if detail_kind in [0,3]:
			var layout:Array=[source.palette_surface_roles.duplicate(),source.palette_material_ids.duplicate(),source.palette.duplicate()]
			_pending_material=material;_material_role_binding=true
			if not await preparation.bind_saved_material_roles_async(material,layout[0],layout[1],layout[2],self,func():return not _scatter_current(map,projection)):
				_rebuilding=false;_dirty=true;return
			_material_role_binding=false
			if not _scatter_current(map,projection) or projection.document!=source or layout!=[source.palette_surface_roles,source.palette_material_ids,source.palette]:
				_rebuilding=false;_dirty=true;return
			var refreshes:Array=_material_role_refreshes.values();_material_role_refreshes.clear()
			for refresh:Array in refreshes:refresh_shared_material(refresh[0],refresh[1])
			if not await _wait_preparation(map,projection):return
		elif detail_kind == 1: Materials.set_compact_terrain_roles(material, PackedStringArray(["stone"]), PackedStringArray(["cartoon_stone"]))
		else:
			var palette: PackedColorArray = _pattern_data.variants[detail_variant].palette
			var roles := PackedStringArray(); roles.resize(palette.size())
			Materials.set_compact_terrain_roles(material,roles,PackedStringArray(),palette)
		material.set_shader_parameter("smooth_surface_enabled", true)
		material.set_shader_parameter("painterly_blades", detail_kind in [0,3])
		if detail_kind == 3: FlowerCover.bind(material,_cover_preview if _cover_preview != null else cover_pattern,slot)
		if detail_kind == 0 and _look == 0: _bind_grass_cards(material,slot)
		material.set_shader_parameter("ember_texture_world_unit", unit)
		material.set_shader_parameter("material_light_mode", map.compact_material_light_mode)
		material.set_shader_parameter("material_gray_preview", map.compact_material_gray_preview)
		if not material_key.is_empty():
			map.bind_voxel_light(material,_look,unit)
			if preparation.packed_materials.size()>=16:preparation.packed_materials.erase(preparation.packed_materials.keys()[0])
			material.set_meta("ember_shared_plant_material",true)
			preparation.packed_materials[material_key]=material
	var transforms: Array[Transform3D] = []
	var seed_value: int = _detail_preview.get("seed", scatter_seed)
	var size_value: float = _detail_preview.get("size", tuft_size)
	var jitter: float = _detail_preview.get("jitter", detail_jitter)
	var variation: float = _detail_preview.get("variation", detail_variation)
	var yaw_range: float = _detail_preview.get("yaw", detail_yaw)
	_surface_stamp=_surface_signature(projection)
	var active_cover:EmberCompactTerrainPattern=_cover_preview if _cover_preview!=null else cover_pattern
	var flower_roots:Array=[active_cover.flower_shape,flower_growth,planting_mound_height,FlowerCover.head_radius(active_cover)] if detail_kind==3 else []
	var cache_key := hash([cells,seed_value,size_value,jitter,variation,yaw_range,detail_kind,flower_growth,_pattern_data.get("key",""),detail_variant,detail_mixed,_surface_stamp,global_transform,unit,flower_roots])
	if cache_key == _detail_cache_key and _detail_transform_cache.has(_look):
		_visual.show(); await _publish_scatter(_detail_transform_cache[_look], colored, material, map, projection); return
	var detailed: Array[Transform3D] = []; var low_poly: Array[Transform3D] = []; var voxel: Array[Transform3D] = []
	var variants := {0:detailed,1:low_poly,2:voxel}
	var patch_origin := map.to_local(global_position) / unit
	var absolute_cell := Vector2i.ZERO if planting_bounds.has_area() else Detail.cell_address(Vector2(patch_origin.x, patch_origin.z))
	_pending_material=material
	# Tightening the render silhouette must not change placement/support samples.
	var placement_mesh: ArrayMesh = Fixture.grass_card_mesh() if detail_kind==0 else colored
	var placement_mask:=Detail.encode_mask(cells) if _detail_preview.has("cells") else _saved_density_mask()
	var placement_inputs: Array = [true,placement_mask,seed_value,size_value,jitter,variation,yaw_range,detail_kind,_pattern_data.get("key",""),detail_variant,detail_mixed,placement_mesh.get_aabb(),global_transform,unit,"object-roots-v1"]
	if detail_kind == 3:
		# Flower support probes and cushion spacing depend on shape/growth, even
		# when two meshes happen to share the same bounding box.
		var flower_key:Array=["flower-roots-v1"];flower_key.append_array(flower_roots)
		placement_inputs.append(flower_key)
	var disk_key: String = await preparation.content_key(projection,_surface_stamp,placement_inputs,self,func():return not _scatter_current(map,projection))
	if not _scatter_current(map,projection): _rebuilding=false; _dirty=true; return
	var render_profile := GrassProfile.buffer_profile(GrassProfile.settings()) if detail_kind==0 else GrassProfile.UNSCALED
	var read: Dictionary = await preparation.read_async(disk_key,self,func():return not _scatter_current(map,projection),_look,render_profile)
	if not await _wait_preparation(map,projection):return
	var stored: Dictionary = read.get("looks",{})
	if stored.has(0) and stored.has(1) and stored.has(2) and stored[0].size()==stored[1].size() and stored[0].size()==stored[2].size():
		_detail_transform_cache=stored; _detail_cache_key=cache_key; prepared_placement_key=disk_key; detail_disk_hits+=1
		transforms.assign(stored[_look]); _visual.show()
		await _publish_scatter(transforms,colored,material,map,projection,read.get("buffer"),read.get("baked",false)); return
	# Footprint roots are only consumed by a new scatter. A valid disk hit
	# must not read back and scan every look mesh for every painted patch.
	var roots:=PackedVector3Array()
	if flower_mound:
		roots.append(Vector3.ZERO)
	elif detail_kind in [0,3]:
		for variant in 3:
			var mesh:=Fixture.grass_card_mesh() if detail_kind==0 and variant==0 else prepared_coloured_look_mesh(variant,slot)
			var low_y:=mesh.get_aabb().position.y
			for vertex:Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				if vertex.y<=low_y+0.0001 and not vertex in roots:roots.append(vertex)
	# One broad phase per cold patch, using the existing physical-surface owner.
	# Include every root and edge probe even for enlarged/rotated tufts. This
	# list is local to this cancellable rebuild, never a persistent spatial cache.
	var probe_radius := 0.28 * unit * tuft_size
	for root_point in roots:
		probe_radius = maxf(probe_radius,root_point.length() * 1.6 * size_value * (1.0 + variation) * unit)
	var world_area := _world_area().grow(probe_radius)
	var candidates: Array = [] if planting_bounds.has_area() else map._solid_floor_candidates(
		AABB(Vector3(world_area.position.x,0,world_area.position.y),Vector3(world_area.size.x,0,world_area.size.y)))
	var terrain_job:RefCounted=null
	var foreground_cells:Dictionary=cells
	var worker_variants:Dictionary={};var foreground_ranges:Dictionary={}
	var terrain_cells:Dictionary=_terrain_only_cells(cells,candidates,unit,jitter) if detail_kind in [0,3] and not planting_bounds.has_area() else {}
	if not terrain_cells.is_empty():
		while not preparation.terrain_job_available():
			if not await preparation.wait_for_turn(self) or not _scatter_current(map,projection):
				_rebuilding=false;_dirty=true;return
		terrain_job=_terrain_scatter_job(projection,terrain_cells,absolute_cell,unit,seed_value,size_value,jitter,variation,yaw_range)
		if terrain_job!=null:
			terrain_job.collect_ranges=terrain_cells.size()!=cells.size()
			preparation.start_terrain_job(self,terrain_job)
			await terrain_job.ready
			if terrain_job.cancelled() or not _scatter_current(map,projection) or terrain_job.result.is_empty():
				_rebuilding=false;_dirty=true;return
			# Job completion is polled before node processing. Reacquire a budget
			# turn before foreground roots/merge, rather than doing that work on
			# top of the next full ground/scatter allowance in the same frame.
			if not await _wait_preparation(map,projection):return
			foreground_cells=cells.duplicate()
			for cell:Vector2i in terrain_cells:foreground_cells.erase(cell)
			if foreground_cells.is_empty():variants=terrain_job.result
			else:worker_variants=terrain_job.result
	if not foreground_cells.is_empty():
		var occupied: Dictionary = {}
		var head_radius := float(flower_roots[3]) if flower_mound else 0.0
		var spacing_cell := maxf(0.001, head_radius * size_value * (1.0 + variation) * 2.0 + 0.002)
		var ordered := foreground_cells.keys(); ordered.sort()
		for cell: Vector2i in ordered:
			var begin:int=variants[0].size()
			var density := float(cells[cell])
			var candidate_count := 64 if flower_mound else Detail.CANDIDATES
			var divisions := 8 if flower_mound else 4
			for candidate in candidate_count:
				if not preparation.available() and not await _wait_preparation(map,projection): return
				if detail_kind == 2 and detail_mixed and Detail.sample_variant(cell + absolute_cell,candidate,seed_value,_pattern_data.variants.size()) != detail_variant: continue
				var rng := RandomNumberGenerator.new(); rng.seed = Detail.sample_seed(cell + absolute_cell, candidate, seed_value)
				var probability := density / Detail.MAX_DENSITY if flower_mound else density * Detail.CELL_M * Detail.CELL_M / Detail.CANDIDATES
				if rng.randf() >= probability: continue
				var offset := Vector2(candidate % divisions + 0.5, floori(candidate / float(divisions)) + 0.5)
				offset += Vector2(rng.randf_range(-0.45, 0.45), rng.randf_range(-0.45, 0.45)) * jitter
				var p := Vector2(cell) * Detail.CELL_M + offset * Detail.CELL_M / float(divisions)
				var point := to_global(Vector3(p.x * unit, 0, p.y * unit))
				var hit := _detail_surface_sample(point, map, candidates)
				if not hit.get("solid", false): continue
				if hit.has("object") and detail_kind not in [0,3]:continue
				if detail_kind in [0,3] and hit.get("material_role") not in ["grass", "soil"]: continue
				if detail_kind == 1 and hit.get("material_role") != "sand": continue
				if hit.get("submerged",false):continue
				var on_object:bool=hit.has("object")
				var index:int=source.column_index(hit.cell.x,hit.cell.y) if not on_object else -1
				point = hit.position
				var size_random := rng.randf_range(1.0 - variation, 1.0 + variation) * size_value
				var yaw := rng.randf_range(-deg_to_rad(yaw_range),deg_to_rad(yaw_range))
				var footprint := maxf(colored.get_aabb().size.x,colored.get_aabb().size.z)*0.45 if detail_kind == 2 else 0.035
				if not on_object and not _footprint_clear(point, footprint * unit * size_random, projection, unit): continue
				var shape_scale := Vector3(1, 1.6, 1) if detail_kind == 0 else Vector3(1,0.35,1) if detail_kind == 1 else Vector3.ONE
				var local_basis := Basis(Vector3.UP, yaw).scaled(shape_scale * size_random * unit)
				if flower_mound:
					var local_normal: Vector3 = (global_basis.transposed() * hit.normal).normalized()
					local_basis = Basis(Quaternion(Vector3.UP, local_normal)) * local_basis
				if planting_bounds.has_area():
					local_basis = global_basis * local_basis
				if on_object and ((not flower_mound and hit.normal.y<0.55) or not _object_roots_clear(point,local_basis,roots,map,unit,candidates)):continue
				if flower_mound:
					var local_point := to_local(point) / unit
					var fitted := Detail.fit_spaced(local_point, head_radius * size_random + 0.001,
						head_radius * size_value * (1.0 - variation) + 0.001, occupied, spacing_cell)
					if fitted <= 0.0: continue
					local_basis = local_basis.scaled(Vector3.ONE * ((fitted - 0.001) / (head_radius * size_random)))
				var outward:=_edge_direction(point,map,unit,candidates) if on_object and detail_kind==0 else Vector3.ZERO
				for variant in [0,1,2]:
					var placed := point
					if variant > 0 and not on_object:
						var local := projection.to_local(point)
						local.y = float(source.origin_y + source.column_value("heights", index)) if variant == 2 else float(projection.LookBake.plane(projection._smooth_field(Vector2i(hit.cell.x/64, hit.cell.y/64)), Vector2(local.x,local.z)).height)
						placed = projection.to_global(local)
					var placed_basis:=local_basis
					# Shear along blade height: all y=0 roots stay fixed. No new
					# shader/custom-data channel, geometry variant or detached fringe.
					if variant==0:placed_basis.y+=outward*local_basis.y.length()*0.45
					variants[variant].append(global_transform.affine_inverse() * Transform3D(placed_basis, placed))
			if not worker_variants.is_empty():foreground_ranges[cell]=Vector2i(begin,variants[0].size()-begin)
	if not worker_variants.is_empty():variants=Detail.merge_cells(cells,worker_variants,terrain_job.cell_ranges,variants,foreground_ranges)
	if not _scatter_current(map,projection): _rebuilding = false; _dirty = true; return
	_detail_transform_cache = variants; _detail_cache_key = cache_key; prepared_placement_key=disk_key; detail_generations += 1
	transforms.assign(variants[_look])
	_visual.show()
	if not await _wait_preparation(map,projection): return
	preparation.write(disk_key,variants,func():return not _scatter_current(map,projection))
	await _publish_scatter(transforms, colored, material, map, projection)


func _terrain_only_cells(cells:Dictionary,candidates:Array,unit:float,jitter:float)->Dictionary:
	if candidates.is_empty():return cells
	var planar:=Transform2D(Vector2(global_basis.x.x,global_basis.x.z),Vector2(global_basis.z.x,global_basis.z.z),Vector2(global_position.x,global_position.z))
	if absf(planar.determinant())<0.00001:return {}
	var inverse:=planar.affine_inverse();var bounds:Array[Rect2]=[]
	for prop in candidates:
		# Live authoring previews may extend beyond the published physical bounds.
		if prop.authoring_preview!=null and is_instance_valid(prop.authoring_preview.get_ref()):return {}
		var box:AABB=prop.surface_floor_bounds()
		if box==AABB():return {}
		var low:=Vector2.INF;var high:=-Vector2.INF
		for point:Vector2 in [Vector2(box.position.x,box.position.z),Vector2(box.end.x,box.position.z),Vector2(box.end.x,box.end.z),Vector2(box.position.x,box.end.z)]:
			var local:Vector2=(inverse*point)/unit;low=low.min(local);high=high.max(local)
		bounds.append(Rect2(low,high-low))
	var result:Dictionary={}
	var halo:=maxf(0.0,absf(jitter)-1.0)*Detail.CELL_M*0.45/4.0+0.00001
	for cell:Vector2i in cells:
		var area:=Rect2(Vector2(cell)*Detail.CELL_M,Vector2.ONE*Detail.CELL_M).grow(halo)
		var clear:=true
		for box:Rect2 in bounds:
			if area.intersects(box,true):clear=false;break
		if clear:result[cell]=cells[cell]
	return result


func _terrain_scatter_job(projection:Node3D,cells:Dictionary,absolute_cell:Vector2i,unit:float,seed_value:int,size_value:float,jitter:float,variation:float,yaw_range:float)->RefCounted:
	if projection.ground_style!=1:return null
	var local_basis:=projection.global_basis
	# Tilted/sheared terrain and object-supported tufts retain the exact scene
	# query path. Ordinary upright terrain uses only immutable CPU snapshots.
	if absf(local_basis.x.y)+absf(local_basis.z.y)+absf(local_basis.y.x)+absf(local_basis.y.z)>0.00001 or local_basis.y.y<=0:return null
	var area:=_world_area();var low:=Vector2.INF;var high:=-Vector2.INF
	for p:Vector2 in [area.position,Vector2(area.end.x,area.position.y),area.end,Vector2(area.position.x,area.end.y)]:
		var local:=projection.to_local(Vector3(p.x,projection.global_position.y,p.y))
		low=low.min(Vector2(local.x,local.z));high=high.max(Vector2(local.x,local.z))
	var source=projection.document
	var bounds:=Rect2i(Vector2i(floori(low.x)-2,floori(low.y)-2),Vector2i(ceili(high.x)-floori(low.x)+5,ceili(high.y)-floori(low.y)+5)).intersection(Rect2i(0,0,source.width,source.depth))
	if not bounds.has_area():return null
	var snapshot=source.dense_window(bounds)
	var fields:Dictionary={}
	for z in range(int(float(bounds.position.y)/64),int(float((bounds.end.y-1))/64)+1):
		for x in range(int(float(bounds.position.x)/64),int(float((bounds.end.x-1))/64)+1):
			var key:=Vector2i(x,z);var field:Dictionary=projection._smooth_field(key)
			fields[key]={"start":field.start,"size":field.size,"heights":field.heights.duplicate()}
	var job:=Detail.TerrainJob.new()
	job.input={"bounds":bounds,"extent":Vector2i(source.width,source.depth),"heights":snapshot.heights.duplicate(),"tops":snapshot.top_materials.duplicate(),"water":snapshot.water_levels.duplicate(),"origin_y":source.origin_y,"roles":source.palette_surface_roles.duplicate(),"fields":fields,"cells":cells.duplicate(true),"absolute_cell":absolute_cell,"unit":unit,"seed":seed_value,"size":size_value,"jitter":jitter,"variation":variation,"yaw":yaw_range,"kind":detail_kind,"projection":projection.global_transform,"projection_inverse":projection.global_transform.affine_inverse(),"patch":global_transform,"patch_inverse":global_transform.affine_inverse()}
	if projection.height_source!=null and not projection.height_source.palette_ids.is_empty():
		var native_inputs:Dictionary=projection.height_source.scatter_inputs(bounds)
		job.input.heights=native_inputs.heights;job.input.tops=native_inputs.tops;job.input.solid=native_inputs.solid
		job.input.voxel_heights=native_inputs.voxel_heights
	return job

func _wait_preparation(map: EmberMapLoader, projection: Node3D) -> bool:
	if not _scatter_current(map,projection):
		_rebuilding=false;_dirty=true;return false
	var preparation = Preparation.for_projection(projection)
	# Editor scatter only runs inside the budget dispatcher. Deferred starts
	# and shader/worker completions otherwise sneak work before node processing
	# or consume the allowance while the editor is doing unrelated UI work.
	while not preparation.in_budget_turn() or not preparation.available():
		if not await preparation.wait_for_turn(self):
			_rebuilding=false;_dirty=true;return false
		if not _scatter_current(map,projection):
			_rebuilding=false; _dirty=true; return false
	if not _scatter_current(map,projection):
		_rebuilding=false; _dirty=true; return false
	return true

func _detail_surface_sample(point: Vector3, map: EmberMapLoader, candidates: Variant) -> Dictionary:
	if not planting_bounds.has_area():
		return map.surface_floor_sample_with_candidates(point, candidates)
	var local := to_local(point) / map.imported_tile_size
	if not planting_bounds.has_point(Vector2(local.x, local.z)):
		return {"solid": false}
	var height := 0.0
	var normal := Vector3.UP
	if detail_kind == 3 and flower_growth == 1 and planting_mound_height > 0.0:
		height = FoliageVolume.mound_height(planting_bounds, Vector2(local.x, local.z), planting_mound_height)
		if height <= 0.0001: return {"solid": false}
		normal = FoliageVolume.mound_normal(planting_bounds, Vector2(local.x, local.z), planting_mound_height)
	return {"solid": true, "object": self, "material_role": "soil", "submerged": false,
		"position": to_global(Vector3(local.x, height, local.z) * map.imported_tile_size),
		"normal": (global_basis.inverse().transposed() * normal).normalized()}


func uses_planting_mound() -> bool:
	return detail_kind == 3 and flower_growth == 1 and planting_bounds.has_area() and planting_mound_height > 0.0


func _sync_planting_mound(unit: float) -> void:
	var active := uses_planting_mound()
	if is_instance_valid(_mound_visual): _mound_visual.visible = active
	if not active: return
	var signature := [planting_bounds, planting_mound_height, unit]
	if signature == _mound_signature and is_instance_valid(_mound_visual): return
	if not is_instance_valid(_mound_visual):
		_mound_visual = Node3D.new()
		_mound_visual.name = "LeafMound"
		_visual.add_child(_mound_visual, false, Node.INTERNAL_MODE_BACK)
		for interior in [true, false]:
			_mound_visual.add_child(FoliageVolume.new_mound_layer(interior), false, Node.INTERNAL_MODE_BACK)
	var interior := _mound_visual.get_node("Interior") as MeshInstance3D
	var margin := minf(0.008, minf(planting_bounds.size.x, planting_bounds.size.y) * 0.04)
	interior.mesh = FoliageVolume.mound_mesh(planting_bounds.grow(-margin), planting_mound_height * 0.92, unit)
	var leaves := _mound_visual.get_node("Leaves") as MeshInstance3D
	leaves.mesh = FoliageVolume.mound_mesh(planting_bounds, planting_mound_height, unit)
	_mound_signature = signature


func _release_planting_mound() -> void:
	if not is_instance_valid(_mound_visual): return
	for key in ["Interior", "Leaves"]:
		_mound_visual.get_node(key).mesh = null
	_mound_visual.hide()
	_mound_signature.clear()


func _object_roots_clear(point:Vector3,local_basis:Basis,roots:PackedVector3Array,map:EmberMapLoader,unit:float,candidates:Variant=null)->bool:
	for root_point in roots:
		var root_world:=point+local_basis*root_point
		var sample := _detail_surface_sample(root_world, map, candidates)
		if not sample.get("solid",false) or sample.get("material_role") not in ["grass","soil"] or sample.get("submerged",false) or absf(sample.position.y-root_world.y)>0.04*unit:return false
	return true

func _edge_direction(point:Vector3,map:EmberMapLoader,unit:float,candidates:Variant=null)->Vector3:
	var outward:=Vector3.ZERO
	for i in 8:
		var p:=Vector2.from_angle(i*TAU/8.0);var direction:=Vector3(p.x,0,p.y)
		var sample:=map.surface_floor_sample_with_candidates(point+direction*0.28*unit*tuft_size,candidates)
		if not sample.get("solid",false) or sample.position.y<point.y-0.10*unit:outward+=direction
	return outward.normalized() if outward.length_squared()>0.1 else Vector3.ZERO


func _footprint_clear(center: Vector3, radius: float, projection: Node3D, unit: float) -> bool:
	return projection.floor_footprint_clear(center,radius,unit)
