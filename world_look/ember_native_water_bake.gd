extends Resource
## Prepared render textures and the immutable part of the native ripple grid.

const FORMAT := 1

@export var signature := ""
@export var flow_image: Image
@export var transition_image: Image
@export var water_ownership_image: Image
@export var water_ownership_bounds: Rect2
@export var marine_contacts_image: Image
@export var marine_contacts_bounds: Rect2
@export var surf_contour_image: Image
@export var surf_contour_bounds: Rect2
@export var surf_contour_reach := 0.0
@export var swell_exposure_images: Array[Image] = []
@export var swell_exposure_bounds: Rect2
@export var grid: Dictionary

static func source_signature(scene_path: String, terrain: Terrain3D) -> String:
	var source_hash := FileAccess.get_sha256(scene_path)
	if source_hash.is_empty(): return ""
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(var_to_bytes([FORMAT, source_hash, terrain.vertex_spacing, terrain.region_size]))
	hash_terrain_regions(hash_context, terrain)
	return hash_context.finish().hex_encode()

static func hash_terrain_regions(hash_context: HashingContext, terrain: Terrain3D) -> void:
	var locations := terrain.data.get_region_locations()
	locations.sort()
	for location in locations:
		var region := terrain.data.get_region(location)
		hash_context.update(var_to_bytes(location))
		hash_context.update(region.get_map(Terrain3DRegion.TYPE_HEIGHT).get_data())
		hash_context.update(region.get_map(Terrain3DRegion.TYPE_CONTROL).get_data())

func matches(key: String) -> bool:
	if key.is_empty() or signature != key or flow_image == null or transition_image == null:
		return false
	if flow_image.is_empty() or flow_image.get_format() != Image.FORMAT_RGBAF \
			or transition_image.get_format() != Image.FORMAT_RF or flow_image.get_size() != transition_image.get_size():
		return false
	var size: Vector2i = grid.get("size", Vector2i.ZERO)
	var count := size.x * size.y
	var wet: PackedInt32Array = grid.get("wet_indices", PackedInt32Array())
	return size.x > 1 and size.y > 1 and float(grid.get("spacing", 0.0)) > 0.0 \
		and grid.has("bounds") and grid.get("depth", PackedFloat32Array()).size() == count \
		and grid.get("levels", PackedFloat32Array()).size() == count \
		and grid.get("floors", PackedFloat32Array()).size() == count \
		and grid.get("neighbors", PackedInt32Array()).size() == wet.size() * 4 \
		and grid.get("damping", PackedFloat32Array()).size() == wet.size() \
		and grid.get("advection_weights", PackedVector2Array()).size() == wet.size() \
		and grid.get("advection_neighbors", PackedInt32Array()).size() == wet.size() * 2

func write_to(path: String) -> Error:
	var pending := "%s.%d.%d.pending.res" % [path.get_basename(), OS.get_process_id(), Time.get_ticks_usec()]
	var result := ResourceSaver.save(self, pending, ResourceSaver.FLAG_COMPRESS)
	if result == OK: result = DirAccess.rename_absolute(pending, path)
	if result != OK and FileAccess.file_exists(pending): DirAccess.remove_absolute(pending)
	return result
