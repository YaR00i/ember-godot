@tool
extends RefCounted
## Filter newly appended Terrain3D instances inside the active native stroke.

const ROAD := &"_ember_construction_road"
const SURFACE_ROAD := &"_ember_surface_road"
const LEVEL := &"_ember_construction_level"
const MAX_STEP_ABOVE_GROUND := 0.60
const FACE_CELL := 4.0

var _terrain: Terrain3D
var _surfaces: Array[Dictionary] = []


static func props_for(terrain: Terrain3D) -> Node3D:
	if not is_instance_valid(terrain): return null
	var map := terrain.get_parent()
	return map.get_node_or_null("Props") as Node3D if map != null else null


func _init(terrain: Terrain3D) -> void:
	_terrain = terrain
	var props := props_for(terrain)
	if props == null: return
	for node in props.get_children():
		if node.has_meta(ROAD) or node.has_meta(SURFACE_ROAD): _add_surface(node)
		if node.has_meta(LEVEL): _add_surface(node.get_node_or_null("Мощение"))
		if node.get_meta(&"ember_native_floor_cover", false) == true:
			_add_surface(node.get_node_or_null("Mesh"))
		_add_surface(node.get_node_or_null("Подход/Дорожка"))
		_add_surface(node.get_node_or_null("Берега/КаменнаяКладка/Променад"))
		var apron := node.get_node_or_null("КаменнаяОтмостка")
		if apron != null:
			for slab in apron.get_children(): _add_surface(slab.get_node_or_null("Surface"))


func _add_surface(node: Node) -> void:
	var mesh := node as MeshInstance3D
	if mesh == null or mesh.mesh == null or not mesh.is_visible_in_tree(): return
	var pose := mesh.global_transform
	var bounds := pose * mesh.get_aabb()
	var area := Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))
	if area.has_area(): _surfaces.append({"mesh": mesh.mesh, "pose": pose, "area": area})


## Mesh and texture roles are authored in the terrain's existing asset library.
static func meadow_filters(terrain: Terrain3D, mesh_ids: Array) -> Dictionary:
	var result := {}
	if terrain.assets == null:
		return result
	var meadow := PackedInt32Array()
	for texture: Terrain3DTextureAsset in terrain.assets.get_texture_list():
		if texture != null and texture.get_meta(&"ember_meadow_texture", false):
			meadow.append(texture.get_id())
	for id: int in mesh_ids:
		var asset := terrain.assets.get_mesh_asset(id)
		if asset != null and asset.get_meta(&"ember_requires_meadow", false):
			result[id] = meadow
	return result


func operate(editor: Terrain3DEditor, at: Vector3, direction: float, brush: Dictionary,
		textures: Variant, avoid_construction: bool, meadow: Dictionary = {}) -> void:
	if textures != null and textures.is_empty(): return
	var ids: Array = brush.get("mesh_asset_ids", [])
	var radius := clampf(float(brush.get("size", 10.0)), 0.1, 4096.0) * 0.5
	var displacement := absf(clampf(brush.get("height_offset", 0.0), -100.0, 100.0)) \
		+ clampf(brush.get("random_height", 0.0), 0.0, 100.0)
	var asset_offset := 0.0
	for id: int in ids:
		var asset := _terrain.assets.get_mesh_asset(id)
		if asset != null: asset_offset = maxf(asset_offset, absf(asset.height_offset))
	var scale := clampf((brush.get("fixed_scale", 100.0) + brush.get("random_scale", 0.0)) * 0.01, 0.01, 10.0)
	radius += (displacement + asset_offset) * scale
	var brush_area := Rect2(Vector2(at.x, at.z) - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
	var targets := _surfaces.filter(func(item: Dictionary) -> bool: return brush_area.intersects(item.area)) if avoid_construction else []
	var before := _snapshot(ids, brush_area, targets, textures != null or not meadow.is_empty())
	editor.operate(at, direction)
	var filtered := false
	for item: Dictionary in before:
		if _filter_region(item, targets, textures, meadow):
			filtered = true
	if filtered:
		_terrain.instancer.update_mmis()


func _snapshot(ids: Array, area: Rect2, targets: Array, filter_textures: bool) -> Array[Dictionary]:
	if targets.is_empty() and not filter_textures: return []
	var snapshots: Array[Dictionary] = []
	for location: Vector2i in _terrain.data.get_region_locations():
		var region := _terrain.data.get_region(location)
		if region == null: continue
		var span := float(region.region_size) * _terrain.vertex_spacing
		var origin := Vector2(location) * span
		var touched := Rect2(origin, Vector2.ONE * span).intersection(area)
		if not touched.has_area(): continue
		if not filter_textures and not targets.any(func(target: Dictionary) -> bool: return touched.intersects(target.area)): continue
		var counts := {}
		var instances: Dictionary = region.instances
		for id: int in ids:
			var sizes := {}
			var cells: Dictionary = instances.get(id, {})
			for cell in cells: sizes[cell] = cells[cell][0].size()
			counts[id] = sizes
		snapshots.append({"region": region, "origin": origin, "counts": counts})
	return snapshots


func _filter_region(item: Dictionary, targets: Array, textures: Variant, meadow: Dictionary) -> bool:
	var region: Terrain3DRegion = item.region
	var instances: Dictionary = region.instances
	var offset := Vector3(item.origin.x, 0.0, item.origin.y)
	var filtered := false
	for id: int in item.counts:
		var required: Variant = meadow.get(id)
		var counts: Dictionary = item.counts[id]
		var cells: Dictionary = instances.get(id, {})
		for cell in cells.keys():
			var triple: Array = cells[cell]
			var transforms: Array = triple[0]
			var colors: PackedColorArray = triple[1]
			var start: int = counts.get(cell, 0)
			if transforms.size() <= start: continue
			var keep := start
			for i in range(start, transforms.size()):
				var at: Vector3 = transforms[i].origin + offset
				if (textures != null or required != null) and not _matches_textures(at, textures, required): continue
				if _blocked(at, targets): continue
				transforms[keep] = transforms[i]
				colors[keep] = colors[i]
				keep += 1
			if keep == transforms.size(): continue
			filtered = true
			if keep == 0:
				# Keep the empty dirty cell until Terrain3D clears its existing MultiMesh.
				cells[cell] = [[], PackedColorArray(), true]
			else:
				transforms.resize(keep)
				colors.resize(keep)
				cells[cell] = [transforms, colors, true]
	return filtered


func _matches_textures(at: Vector3, textures: Variant, required: Variant) -> bool:
	var layers := _terrain.data.get_texture_id(at)
	if not layers.is_finite(): return false
	var dominant := int(layers.y if layers.z >= 0.5 else layers.x)
	return (textures == null or textures.has(dominant)) and (required == null or required.has(dominant))


func blocks_surface(at: Vector3) -> bool:
	return _blocked(at, _surfaces)


func _blocked(at: Vector3, targets: Array) -> bool:
	var point := Vector2(at.x, at.z)
	for item: Dictionary in targets:
		if not item.area.has_point(point): continue
		if not item.has("faces"): _index_faces(item)
		var ground := _terrain.data.get_height(at)
		if not is_finite(ground): continue
		var faces: PackedVector3Array = item.faces
		var cell := Vector2i((point / FACE_CELL).floor())
		for i: int in item.cells.get(cell, []):
			var a := faces[i]
			var b := faces[i + 1]
			var c := faces[i + 2]
			if minf(a.y, minf(b.y, c.y)) > ground + MAX_STEP_ABOVE_GROUND: continue
			var start := Vector2(a.x, a.z)
			var u := Vector2(b.x, b.z) - start
			var v := Vector2(c.x, c.z) - start
			var area := u.cross(v)
			if absf(area) < 0.000001: continue
			var relative := point - start
			var x := relative.cross(v) / area
			var y := u.cross(relative) / area
			if x < -0.00001 or y < -0.00001 or x + y > 1.00001: continue
			var height := a.y + x * (b.y - a.y) + y * (c.y - a.y)
			if height >= ground - 0.20 and height <= ground + MAX_STEP_ABOVE_GROUND: return true
	return false


func _index_faces(item: Dictionary) -> void:
	var faces: PackedVector3Array = item.mesh.get_faces()
	var pose: Transform3D = item.pose
	for i in faces.size(): faces[i] = pose * faces[i]
	var cells := {}
	for i in range(0, faces.size(), 3):
		var area := Rect2(Vector2(faces[i].x, faces[i].z), Vector2.ZERO)
		area = area.expand(Vector2(faces[i + 1].x, faces[i + 1].z)).expand(Vector2(faces[i + 2].x, faces[i + 2].z))
		if not area.has_area(): continue
		var low := Vector2i((area.position / FACE_CELL).floor())
		var high := Vector2i((area.end / FACE_CELL).floor())
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				var cell := Vector2i(x,y)
				if not cells.has(cell): cells[cell] = []
				cells[cell].append(i)
	item.faces = faces
	item.cells = cells
