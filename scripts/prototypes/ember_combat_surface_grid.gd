extends Node3D
## A temporary overlay on the existing physical world's rendered meshes.
## No new ground mesh, collision, or authored data is created.
const GridShader := preload("res://shaders/ember_combat_surface_grid.gdshader")
const SubmergedGridShader := preload("res://shaders/ember_combat_submerged_grid.gdshader")
const Terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")
const SURFACE_MESH_GROUP := &"ember_battle_grid_surface"

var surface_root: Node3D
var arena_transform := Transform3D.IDENTITY
var grid_origin := Vector2.ZERO
var grid_size := Vector2.ZERO
var cell_size := 1.2
var material: ShaderMaterial
var entry_impact: Variant
var field_geometry: Dictionary = {}
var has_water_surface := false
var has_terrain3d := false
var _storybook_art := 0
var _terrain: Node3D
var _water_grid_material: ShaderMaterial
var _bounds := Rect2()
var _props := {}
var _cell_image: Image
var _cell_texture: ImageTexture
var _wave_origin := Vector2.ZERO


func _ready() -> void:
	if not is_instance_valid(surface_root): return
	material = ShaderMaterial.new()
	material.shader = GridShader
	material.render_priority = 6
	material.set_shader_parameter("world_to_arena", arena_transform.affine_inverse())
	material.set_shader_parameter("grid_origin", grid_origin)
	material.set_shader_parameter("grid_size", grid_size)
	material.set_shader_parameter("cell_size", cell_size)
	if entry_impact is Vector3:
		var point := arena_transform.affine_inverse() * (entry_impact as Vector3)
		_wave_origin = Vector2(point.x, point.z)
		material.set_shader_parameter("wave_origin", _wave_origin)
		material.set_shader_parameter("wave_enabled", true)
		material.set_shader_parameter("wave_radius", -cell_size)
	_cell_image = Image.create(maxi(1, roundi(grid_size.x / cell_size)), maxi(1, roundi(grid_size.y / cell_size)), false, Image.FORMAT_RGBA8)
	_cell_image.fill(Color.TRANSPARENT)
	_cell_texture = ImageTexture.create_from_image(_cell_image)
	material.set_shader_parameter("cell_colors", _cell_texture)
	_bind_obstacles()
	var corners: Array[Vector2] = []
	for offset in [Vector2.ZERO, Vector2(grid_size.x, 0), grid_size, Vector2(0, grid_size.y)]:
		var p := arena_transform * Vector3(grid_origin.x + offset.x, 0, grid_origin.y + offset.y)
		corners.append(Vector2(p.x, p.z))
	_bounds = Rect2(corners[0], Vector2.ZERO)
	for p in corners: _bounds = _bounds.expand(p)
	var native_terrain := surface_root.get("authored_terrain3d") as Terrain3D
	has_terrain3d = is_instance_valid(native_terrain)
	if has_terrain3d:
		material.set_shader_parameter("line_color", Color(0.84, 0.92, 0.91, 0.48))
		material.set_shader_parameter("cell_outline", true)
		_add_terrain_patch(native_terrain)
	else:
		_terrain = surface_root.get("_visual_surface_projection") as Node3D
		if is_instance_valid(_terrain) and _terrain.has_method("set_battle_grid_overlay"):
			_terrain.set_battle_grid_overlay(material, _bounds)
	for prop in get_tree().get_nodes_in_group(&"ember_solid_surface"):
		_track_prop(prop)
	for node in get_tree().get_nodes_in_group(SURFACE_MESH_GROUP):
		if surface_root.is_ancestor_of(node):
			_track_mesh(node as MeshInstance3D)
	get_tree().node_added.connect(_node_added)
	set_storybook_art(_storybook_art)


func _bind_obstacles() -> void:
	var blocked: Dictionary = field_geometry.get("blocked", {})
	var edges: Dictionary = field_geometry.get("edges", {})
	if blocked.is_empty() and edges.is_empty(): return
	var size := _cell_image.get_size()
	var mask := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	for y in size.y:
		for x in size.x:
			var cell := Vector2i(x, y)
			mask.set_pixelv(cell, Color(
				float(blocked.has(cell)),
				float(edges.has(Terrain.world_edge_key(cell, cell + Vector2i.RIGHT))),
				float(edges.has(Terrain.world_edge_key(cell, cell + Vector2i.DOWN)))))
	material.set_shader_parameter("obstacle_cells", ImageTexture.create_from_image(mask))
	material.set_shader_parameter("show_obstacles", true)


func _add_terrain_patch(terrain: Terrain3D) -> void:
	# Align to Terrain3D's samples. The patch is clipped to the battle area
	# in the same shader used for the solid props and the old terrain.
	var spacing := terrain.vertex_spacing
	var stride := spacing * maxf(1.0, ceilf(maxf(_bounds.size.x, _bounds.size.y) / (128.0 * spacing)))
	var min_corner := ((_bounds.position - Vector2.ONE * 0.04) / stride).floor() * stride
	var steps := Vector2i(((_bounds.end + Vector2.ONE * 0.04 - min_corner) / stride).ceil())
	var columns := steps.x + 1
	var vertices := PackedVector3Array()
	var valid := PackedByteArray()
	var to_overlay := global_transform.affine_inverse()
	for z in steps.y + 1:
		for x in columns:
			var world := Vector3(min_corner.x + x * stride, 0, min_corner.y + z * stride)
			var height: float = terrain.data.get_surface_height(world)
			valid.append(int(is_finite(height)))
			world.y = height + 0.025 if is_finite(height) else 0.0
			vertices.append(to_overlay * world)
	var indices := PackedInt32Array()
	for z in steps.y:
		for x in steps.x:
			var a := z * columns + x
			var b := a + 1
			var c := a + columns
			var d := c + 1
			if valid[a] and valid[b] and valid[d]:
				indices.append_array(PackedInt32Array([a, b, d]))
			if valid[a] and valid[d] and valid[c]:
				indices.append_array(PackedInt32Array([a, d, c]))
	if indices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var patch := MeshInstance3D.new()
	patch.name = "Terrain3DCellProjection"
	patch.mesh = mesh
	patch.material_override = material
	if has_water_surface:
		_water_grid_material = _make_water_grid_material()
		patch.material_override = _water_grid_material
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(patch)


func _make_water_grid_material() -> ShaderMaterial:
	var projected := ShaderMaterial.new()
	projected.shader = SubmergedGridShader
	projected.render_priority = material.render_priority
	for parameter in material.shader.get_shader_uniform_list():
		var value: Variant = material.get_shader_parameter(parameter.name)
		if value != null: projected.set_shader_parameter(parameter.name, value)
	return projected


func play_entry_wave() -> void:
	if not entry_impact is Vector3 or material == null:
		return
	var far_edge := maxf(absf(_wave_origin.x - grid_origin.x), absf(_wave_origin.x - grid_origin.x - grid_size.x))
	var far_end := maxf(absf(_wave_origin.y - grid_origin.y), absf(_wave_origin.y - grid_origin.y - grid_size.y))
	var radius := Vector2(far_edge, far_end).length() + cell_size
	var duration := clampf(radius / cell_size * 0.09, 0.55, 0.90)
	var tween := create_tween()
	tween.tween_method(func(value: float): _set_grid_parameter("wave_radius", value), -cell_size, radius, duration)
	tween.tween_callback(_set_grid_parameter.bind("wave_enabled", false))


func fade_field(duration: float) -> void:
	var fade := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_method(func(alpha: float): _set_grid_parameter("field_opacity", alpha), 1.0, 0.0, duration)


func _set_grid_parameter(parameter: String, value: Variant) -> void:
	material.set_shader_parameter(parameter, value)
	if _water_grid_material != null:
		_water_grid_material.set_shader_parameter(parameter, value)
	for record: Dictionary in _props.values():
		if record.installed != material:
			record.installed.set_shader_parameter(parameter, value)


func set_storybook_art(art: int) -> void:
	_storybook_art = art
	if material == null:
		return
	var line := Color(0.84, 0.92, 0.91, 0.48) if has_terrain3d else Color(0.85, 0.94, 1.0, 0.66)
	var strength := 0.0
	if _storybook_art > 0:
		line = Color(0.91, 0.90, 0.81, 0.24 if _storybook_art == 2 else 0.34)
		strength = 0.86 if _storybook_art == 2 else 1.08
	if _storybook_art == 4:
		line = Color(0.85, 0.89, 0.94, 0.21 if has_terrain3d else 0.23)
	_set_grid_parameter("line_color", line)
	_set_grid_parameter("storybook_strength", strength)
	_set_grid_parameter("storybook_polished", _storybook_art >= 3)
	_set_grid_parameter("storybook_refined", _storybook_art == 4)


func begin_cells() -> void:
	if _cell_image != null: _cell_image.fill(Color.TRANSPARENT)


func set_cell(cell: Vector2i, color: Color) -> void:
	if _cell_image != null and Rect2i(Vector2i.ZERO, _cell_image.get_size()).has_point(cell):
		_cell_image.set_pixelv(cell, color)


func commit_cells() -> void:
	if _cell_texture != null: _cell_texture.update(_cell_image)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_node_added):
		get_tree().node_added.disconnect(_node_added)
	if is_instance_valid(_terrain) and _terrain.is_inside_tree() and _terrain.get("_battle_grid_overlay") == material:
		_terrain.set_battle_grid_overlay(null, Rect2())
	for record: Dictionary in _props.values():
		var visual := record.mesh.get_ref() as MeshInstance3D
		if is_instance_valid(visual) and visual.material_overlay == record.installed:
			visual.material_overlay = record.previous
	_props.clear()


func _node_added(node: Node) -> void:
	# Group membership is assigned in the prop's _ready, after node_added.
	if node is Node3D and is_instance_valid(surface_root) and surface_root.is_ancestor_of(node):
		_track_prop.call_deferred(node)


func _track_prop(prop: Node) -> void:
	if not is_inside_tree() or not is_instance_valid(prop) or not is_instance_valid(surface_root): return
	if not prop.is_in_group(&"ember_solid_surface") or not surface_root.is_ancestor_of(prop): return
	_track_mesh(prop.get_node_or_null("Mesh") as MeshInstance3D)


func _track_mesh(visual: MeshInstance3D) -> void:
	if visual == null or visual.mesh == null or _props.has(visual.get_instance_id()): return
	var box := visual.global_transform * visual.get_aabb()
	if not _bounds.intersects(Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)), true): return
	var previous := visual.material_overlay
	var installed := material
	if previous != null:
		installed = material.duplicate() as ShaderMaterial
		installed.next_pass = previous
	_props[visual.get_instance_id()] = {"mesh": weakref(visual), "previous": previous, "installed": installed}
	visual.material_overlay = installed
