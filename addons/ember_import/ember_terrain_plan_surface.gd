@tool
extends Node
## Disposable authoring decoration on existing rendered surfaces, never terrain data.
const Plan = preload("res://scripts/ember_terrain_plan_resource.gd")
const SurfaceShader = preload("res://shaders/ember_editor_plan_surface.gdshader")
const DATA_WIDTH := 256
var _projection: Node3D
var _signature := 0
var _configured := false
var _pages := {}
var _supports := {}
var _bindings := {}
var _materials := {}
var _water_masks := {}
var rebuilds := 0
var _cursor := Vector2.ZERO
var _fine_grid := false

func _enter_tree() -> void:
	RenderingServer.frame_pre_draw.connect(refresh)

func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(refresh): RenderingServer.frame_pre_draw.disconnect(refresh)
	clear()

func clear() -> void:
	for record: Dictionary in _bindings.values(): _restore(record)
	_bindings.clear(); _materials.clear(); _pages.clear(); _supports.clear()
	_water_masks.clear(); _projection = null; _configured = false

func _restore(record: Dictionary) -> void:
	var mesh: MeshInstance3D = record.node.get_ref()
	if not is_instance_valid(mesh): return
	if mesh.material_overlay == record.installed:
		mesh.material_overlay = record.previous
		return
	# Another temporary effect may have stacked above us since installation.
	# Remove only our pass; retain the newer owner's head and the older brush.
	var pass_material: Material = mesh.material_overlay
	var seen := {}
	while pass_material != null and not seen.has(pass_material.get_instance_id()):
		seen[pass_material.get_instance_id()] = true
		if pass_material.next_pass == record.installed:
			pass_material.next_pass = record.previous
			return
		pass_material = pass_material.next_pass

func configure(projection: Node3D, regions: Array, selected: String, extra: PackedVector2Array, supports: Dictionary) -> void:
	var signature := hash([projection.get_instance_id(), regions, selected, extra, supports.keys()])
	if _configured and signature == _signature: return
	var masks := _water_masks.duplicate() if _projection == projection else {}
	clear(); _water_masks = masks; _projection = projection; _signature = signature; _configured = true
	for id: String in supports: _supports[id] = weakref(supports[id])
	var groups := {}
	for region: Dictionary in regions:
		var path := Plan.Influence.plan_is_path(region)
		var receiver: String = region.get("support_placement_id", "") if path else ""
		if not groups.has(receiver): groups[receiver] = {"segments": [], "quad": PackedVector2Array(), "grid": true, "frame": Transform2D.IDENTITY}
		var points: PackedVector2Array = Plan.Influence.path_curve(region.points_m).get_baked_points() if path else Plan.Influence.plan_controls(region)
		var colour: Color = region.get("_editor_colour", Color(1, .75, .3, .95) if region.id == selected else Color(.4, .75, .9, .42))
		if not path and region.id == selected:
			groups[receiver].quad = points
			groups[receiver].grid = region.get("_editor_grid", true)
			groups[receiver].frame = Plan.Influence.plot_frame(region).affine_inverse()
		_append_edges(groups[receiver].segments, points, colour, not path)
	if extra.size() == 4:
		if not groups.has(""): groups[""] = {"segments": [], "quad": PackedVector2Array(), "grid": true, "frame": Transform2D.IDENTITY}
		groups[""].quad = extra
		groups[""].grid = true
		groups[""].frame = Transform2D.IDENTITY
		_append_edges(groups[""].segments, extra, Color(.3, .8, 1, .95), true)
	for id: String in groups:
		if not groups[id].segments.is_empty(): _pages[id] = _pack(groups[id])
	rebuilds += 1
	refresh()

static func _append_edges(target: Array, points: PackedVector2Array, colour: Color, closed: bool) -> void:
	for i in points.size() if closed else maxi(0, points.size() - 1):
		var a := points[i]; var b := points[(i + 1) % points.size()]
		if a.distance_squared_to(b) > .000001: target.append({"a": a, "b": b, "colour": colour})

static func _pack(group: Dictionary) -> Dictionary:
	# Spatial bins keep fragment work local, including plans with many regions.
	var bins := {}
	var low := Vector2i(2147483647, 2147483647); var high := -low
	for index in group.segments.size():
		var segment: Dictionary = group.segments[index]
		var steps := maxi(1, ceili(segment.a.distance_to(segment.b) / 8.0))
		for step in steps + 1:
			var cell := Vector2i((segment.a.lerp(segment.b, float(step) / steps) / 16.0).floor())
			for z in range(cell.y - 1, cell.y + 2):
				for x in range(cell.x - 1, cell.x + 2):
					var key := Vector2i(x, z)
					if not bins.has(key): bins[key] = {}
					bins[key][index] = true; low = low.min(key); high = high.max(key)
	var size := high - low + Vector2i.ONE
	var header := Image.create(size.x, size.y, false, Image.FORMAT_RGBAF)
	var entries: Array = []
	for cell: Vector2i in bins:
		header.set_pixelv(cell - low, Color(entries.size(), bins[cell].size(), 0, 0))
		for index: int in bins[cell]: entries.append(group.segments[index])
	var image := Image.create(DATA_WIDTH, maxi(1, ceili(float(entries.size() * 2) / DATA_WIDTH)), false, Image.FORMAT_RGBAF)
	for i in entries.size():
		var edge: Dictionary = entries[i]
		image.set_pixel((i * 2) % DATA_WIDTH, (i * 2) / DATA_WIDTH, Color(edge.a.x, edge.a.y, edge.b.x, edge.b.y))
		image.set_pixel((i * 2 + 1) % DATA_WIDTH, (i * 2 + 1) / DATA_WIDTH, edge.colour)
	return {"index": ImageTexture.create_from_image(header), "segments": ImageTexture.create_from_image(image),
		"origin": Vector2(low), "size": size, "quad": group.quad, "grid": group.grid, "frame": group.frame,
		"bounds": Rect2(Vector2(low) * 16.0, Vector2(size) * 16.0)}

func _material(receiver: String, previous: Material, mask: Dictionary) -> ShaderMaterial:
	var key := receiver + ":" + str(previous.get_instance_id() if previous != null else 0) + ":" + str(mask.texture.get_instance_id() if not mask.is_empty() else 0)
	if not _materials.has(key):
		var material := ShaderMaterial.new(); material.shader = SurfaceShader; material.render_priority = 8
		var page: Dictionary = _pages[receiver]
		material.set_shader_parameter("index_map", page.index)
		material.set_shader_parameter("segment_map", page.segments)
		material.set_shader_parameter("page_origin", page.origin)
		material.set_shader_parameter("page_size", page.size)
		material.set_shader_parameter("data_width", DATA_WIDTH)
		material.set_shader_parameter("selected_fill", page.quad.size() == 4)
		material.set_shader_parameter("selected_grid", page.grid)
		var frame: Transform2D = page.frame
		material.set_shader_parameter("grid_axes", Vector4(frame.x.x, frame.x.y, frame.y.x, frame.y.y))
		material.set_shader_parameter("grid_offset", frame.origin)
		material.set_shader_parameter("detail_grid_enabled", _fine_grid)
		material.set_shader_parameter("detail_grid_center", _cursor)
		if page.quad.size() == 4: material.set_shader_parameter("selected_corners", page.quad)
		if not mask.is_empty():
			material.set_shader_parameter("water_cut_enabled", true)
			material.set_shader_parameter("water_cut", mask.texture)
			material.set_shader_parameter("water_cut_origin", mask.bounds.position)
			material.set_shader_parameter("water_cut_size", mask.bounds.size)
		material.next_pass = previous
		_materials[key] = material
	return _materials[key]

func set_cursor(point: Vector2, enabled: bool) -> void:
	if enabled == _fine_grid and (not enabled or point == _cursor): return
	_cursor = point if point.is_finite() else Vector2.ZERO
	_fine_grid = enabled
	for material: ShaderMaterial in _materials.values():
		material.set_shader_parameter("detail_grid_center", _cursor)
		material.set_shader_parameter("detail_grid_enabled", _fine_grid)

func refresh() -> void:
	if not is_instance_valid(_projection):
		if _configured: clear()
		return
	var candidates := {}
	if _pages.has(""):
		for tile: Node3D in _projection._tiles.values(): _collect_tile(candidates, tile)
		for overview: Dictionary in _projection._overviews.values(): _collect_tile(candidates, overview.node)
	for id: String in _supports:
		if not _pages.has(id): continue
		var prop: Node3D = _supports[id].get_ref()
		var mesh := prop.get_node_or_null("Mesh") as MeshInstance3D if is_instance_valid(prop) else null
		if mesh != null: candidates[mesh.get_instance_id()] = {"node": mesh, "receiver": id}
	var retained := {}; var used := {}
	var inverse := _projection.global_transform.affine_inverse()
	for id: int in candidates:
		var mesh: MeshInstance3D = candidates[id].node
		if mesh.mesh == null: continue
		var receiver: String = candidates[id].receiver
		var box: AABB = inverse * (mesh.global_transform * mesh.get_aabb())
		if not _pages[receiver].bounds.intersects(Rect2(Vector2(box.position.x, box.position.z) / 16.0, Vector2(box.size.x, box.size.z) / 16.0), true): continue
		var record: Dictionary = _bindings.get(id, {})
		if not record.is_empty() and mesh.material_overlay != record.installed: _restore(record)
		var previous: Material = record.previous if not record.is_empty() and mesh.material_overlay == record.installed else mesh.material_overlay
		var mask := _water_mask(mesh, candidates[id].get("water"), box) if receiver.is_empty() else {}
		var material := _material(receiver, previous, mask)
		if not used.has(material.get_instance_id()) and material.get_shader_parameter("world_to_plan") != inverse:
			material.set_shader_parameter("world_to_plan", inverse)
		retained[id] = {"node": weakref(mesh), "previous": previous, "installed": material}
		if mesh.material_overlay != material: mesh.material_overlay = material
		used[material.get_instance_id()] = true
	for id: int in _bindings:
		if not retained.has(id): _restore(_bindings[id])
	_bindings = retained
	for key: String in _materials.keys():
		if not used.has(_materials[key].get_instance_id()): _materials.erase(key)
	for id: int in _water_masks.keys():
		if not retained.has(id): _water_masks.erase(id)

func _water_mask(ground: MeshInstance3D, water: MeshInstance3D, box: AABB) -> Dictionary:
	# The transparent water does not write depth. Remove the ground decoration
	# below it, so the same shore guide is not drawn twice at different heights.
	var source: Resource = _projection.get("document")
	if source == null or not is_instance_valid(water) or water.mesh == null or water.mesh.get_surface_count() == 0: return {}
	var id := ground.get_instance_id()
	var bounds := Rect2i(Vector2i(floori(box.position.x), floori(box.position.z)), Vector2i(ceili(box.size.x) + 1, ceili(box.size.z) + 1))
	bounds = bounds.intersection(Rect2i(0, 0, source.width, source.depth))
	if not bounds.has_area(): return {}
	var revision := 0
	var revisions: Variant = _projection.get("_surface_tile_revisions")
	if revisions is PackedInt32Array and not revisions.is_empty():
		var columns := ceili(float(source.width) / 64.0)
		for z in range(bounds.position.y / 64, (bounds.end.y - 1) / 64 + 1):
			for x in range(bounds.position.x / 64, (bounds.end.x - 1) / 64 + 1):
				var index := x + z * columns
				if index >= 0 and index < revisions.size(): revision = maxi(revision, revisions[index])
	elif _projection.has_method("column_revision"): revision = _projection.column_revision()
	var signature := [ground.mesh.get_instance_id(), water.mesh.get_instance_id(), source.get_instance_id(), revision]
	if _water_masks.has(id) and _water_masks[id].signature == signature: return _water_masks[id]
	var data: Resource = source.dense_window(bounds)
	var mask := PackedByteArray(); mask.resize(bounds.get_area())
	for i in mask.size(): mask[i] = 255 if data.water_levels[i] > data.heights[i] else 0
	var image := Image.create_from_data(bounds.size.x, bounds.size.y, false, Image.FORMAT_R8, mask)
	var entry := {"signature": signature, "bounds": bounds, "texture": ImageTexture.create_from_image(image)}
	_water_masks[id] = entry
	return entry

func _collect_tile(target: Dictionary, tile: Node3D) -> void:
	if not is_instance_valid(tile): return
	for key in ["Ground", "Water", "ResidencyEdge"]:
		var mesh := tile.get_node_or_null(key) as MeshInstance3D
		if mesh != null: target[mesh.get_instance_id()] = {"node": mesh, "receiver": "", "water": tile.get_node_or_null("Water") if key == "Ground" else null}
