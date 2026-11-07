extends Node3D
## A temporary overlay on the existing physical world's rendered meshes.
## No new ground mesh, collision, or authored data is created.
const GridShader := preload("res://shaders/ember_combat_surface_grid.gdshader")

var surface_root: Node3D
var arena_transform := Transform3D.IDENTITY
var grid_origin := Vector2.ZERO
var grid_size := Vector2.ZERO
var cell_size := 1.2
var material: ShaderMaterial
var _terrain: Node3D
var _bounds := Rect2()
var _props := {}
var _cell_image: Image
var _cell_texture: ImageTexture


func _ready() -> void:
	if not is_instance_valid(surface_root): return
	material = ShaderMaterial.new()
	material.shader = GridShader
	material.render_priority = 6
	material.set_shader_parameter("world_to_arena", arena_transform.affine_inverse())
	material.set_shader_parameter("grid_origin", grid_origin)
	material.set_shader_parameter("grid_size", grid_size)
	material.set_shader_parameter("cell_size", cell_size)
	_cell_image = Image.create(maxi(1, roundi(grid_size.x / cell_size)), maxi(1, roundi(grid_size.y / cell_size)), false, Image.FORMAT_RGBA8)
	_cell_image.fill(Color.TRANSPARENT)
	_cell_texture = ImageTexture.create_from_image(_cell_image)
	material.set_shader_parameter("cell_colors", _cell_texture)
	var corners: Array[Vector2] = []
	for offset in [Vector2.ZERO, Vector2(grid_size.x, 0), grid_size, Vector2(0, grid_size.y)]:
		var p := arena_transform * Vector3(grid_origin.x + offset.x, 0, grid_origin.y + offset.y)
		corners.append(Vector2(p.x, p.z))
	_bounds = Rect2(corners[0], Vector2.ZERO)
	for p in corners: _bounds = _bounds.expand(p)
	_terrain = surface_root.get("_visual_surface_projection") as Node3D
	if is_instance_valid(_terrain) and _terrain.has_method("set_battle_grid_overlay"):
		_terrain.set_battle_grid_overlay(material, _bounds)
	for prop in get_tree().get_nodes_in_group(&"ember_solid_surface"):
		_track_prop(prop)
	get_tree().node_added.connect(_node_added)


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
	var visual := prop.get_node_or_null("Mesh") as MeshInstance3D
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
