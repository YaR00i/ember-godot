extends Node
## The secondary view supplies the outdoor world and applies presentation effects
## before compositing it behind the room.

const Plot := preload("res://addons/ember_import/ember_plot_construction.gd")
const ViewBlend := preload("res://scripts/ember_interior_view_blend.gd")
const MaskShader := preload("res://world_look/interior_exterior_visibility.gdshader")
const BackgroundShader := preload("res://world_look/interior_exterior_background.gdshader")
const BlurShader := preload("res://world_look/interior_exterior_blur.gdshader")
const MAX_OPENINGS := 8
const DEFAULT_REACH_M := 6.5
const EYE_REACH_M := 4.3
const WORLD_LAYER := 1

var _source: Camera3D
var _outdoor_environment: Environment
var _outside_mask: int
var _interior_layer: int
var _view: SubViewport
var _outside: Camera3D
var _material: ShaderMaterial
var _mask: MeshInstance3D
var _blur_overlay: ColorRect
var _blur_material: ShaderMaterial
var _background: MeshInstance3D
var _blur := 0.0
var _openings: Array[Dictionary] = []


func setup(camera: Camera3D, outdoors: Environment, outside_mask: int,
		interior_layer: int, basement_layer: int, walls: Array[Node3D], house: Node3D) -> void:
	_source = camera
	_outdoor_environment = outdoors
	_outside_mask = (outside_mask & ~(interior_layer | basement_layer)) | WORLD_LAYER
	_interior_layer = interior_layer
	for wall in walls:
		if not Plot.is_exterior_wall(wall, house): continue
		var kind := Plot.placed_opening_kind(wall)
		if kind == Plot.WALL_WINDOW or wall.has_node(^"НаружнаяДверь/SwingLeaf"):
			_openings.append({"wall": wall, "door": wall.get_node_or_null(^"НаружнаяДверь") as EmberInteract})


func update_view(player: EmberPlayer, house: Node3D, floor_y: float, reach_m: float,
		blur_percent: float, darkness_percent: float) -> void:
	var darkness := clampf(darkness_percent / 100.0, 0.0, 1.0)
	if darkness >= 1.0:
		stop()
		return
	var unit := player.tile_size
	var eye := player.global_position + Vector3.UP * player.view_height() * 0.88
	var centers := PackedVector4Array()
	var normals := PackedVector4Array()
	var sides := PackedVector4Array()
	for entry in _openings:
		var wall := entry.wall as Node3D
		if not is_instance_valid(wall) or absf(house.to_local(wall.global_position).y - floor_y) > 0.24 * unit:
			continue
		var opening := Plot.placed_opening_options(wall, unit)
		var x := float(opening.center)
		var width := float(opening.width) - 2.0 * Plot.OPENING_BORDER
		var height := float(opening.height) - Plot.OPENING_BORDER
		var bottom := float(opening.bottom)
		var door := entry.door as EmberInteract
		if door != null:
			var leaf := door.swing_leaf()
			if leaf == null: continue
			var clear_fraction := 1.0 - cos(minf(absf(leaf.rotation.y), PI * 0.5))
			var hinge := wall.to_local(leaf.global_position).x / unit
			x -= signf(hinge - x) * width * (1.0 - clear_fraction) * 0.5
			width *= clear_fraction
		else:
			if int(opening.get("shutters", 0)) == 2: continue
			bottom += Plot.OPENING_BORDER
			height -= Plot.OPENING_BORDER
		if width < 0.08 or height < 0.08: continue
		var center := wall.to_global(Vector3(x, bottom + height * 0.5, 0.0) * unit)
		var distance := eye.distance_to(center)
		var strength := 1.0 - smoothstep(EYE_REACH_M * 0.68, EYE_REACH_M, distance / unit)
		if strength <= 0.0: continue
		var normal := wall.global_basis.z.normalized()
		# Facade winding varies between the outline and rectangular assemblers.
		var eye_side := normal.dot(eye - center)
		if absf(eye_side) < 0.04 * unit: continue
		normal *= -signf(eye_side)
		var body := wall.get_node(^"Wall") as StaticBody3D
		var probe := PhysicsRayQueryParameters3D.create(eye, center, 1, [body.get_rid()])
		if not _source.get_world_3d().direct_space_state.intersect_ray(probe).is_empty(): continue
		centers.append(Vector4(center.x, center.y, center.z, height * unit * 0.5))
		normals.append(Vector4(normal.x, normal.y, normal.z, strength))
		var side := wall.global_basis.x.normalized()
		sides.append(Vector4(side.x, side.y, side.z, width * unit * 0.5))
		if centers.size() >= MAX_OPENINGS: break
	var count := centers.size()
	if _view == null: _create_view()
	centers.resize(MAX_OPENINGS)
	normals.resize(MAX_OPENINGS)
	sides.resize(MAX_OPENINGS)
	_blur = clampf(blur_percent / 100.0, 0.0, 1.0)
	_blur_overlay.visible = _blur > 0.0
	_mask.visible = darkness > 0.0
	_material.set_shader_parameter("darkness", darkness)
	_material.set_shader_parameter("eye", eye)
	_material.set_shader_parameter("reach", reach_m * unit)
	_material.set_shader_parameter("opening_count", count)
	_material.set_shader_parameter("centers", centers)
	_material.set_shader_parameter("normals", normals)
	_material.set_shader_parameter("sides", sides)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_background.show()


func stop() -> void:
	if _view == null: return
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_background.hide()


func _create_view() -> void:
	_view = SubViewport.new()
	_view.world_3d = _source.get_world_3d()
	_view.use_hdr_2d = _source.get_viewport().use_hdr_2d
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_outside = Camera3D.new()
	_outside.cull_mask = _outside_mask
	_outside.environment = _outdoor_environment
	_outside.attributes = _source.attributes
	_view.add_child(_outside)
	_outside.make_current()
	_material = ShaderMaterial.new()
	_material.shader = MaskShader
	_material.render_priority = 127
	_material.set_shader_parameter("outdoor_camera_layers", _outside_mask)
	_mask = _make_screen_quad(WORLD_LAYER, _material)
	_outside.add_child(_mask)
	_blur_material = ShaderMaterial.new()
	_blur_material.shader = BlurShader
	_blur_overlay = ColorRect.new()
	_blur_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blur_overlay.material = _blur_material
	_view.add_child(_blur_overlay)
	_blur_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background_material := ShaderMaterial.new()
	background_material.shader = BackgroundShader
	background_material.render_priority = -127
	background_material.set_shader_parameter("outdoors", _view.get_texture())
	background_material.set_shader_parameter("outdoors_is_srgb", not _view.use_hdr_2d)
	_background = _make_screen_quad(_interior_layer, background_material)
	add_child(_background)
	RenderingServer.frame_pre_draw.connect(_sync_camera)


func _make_screen_quad(layers: int, material: ShaderMaterial) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	mesh.mesh = quad
	mesh.layers = layers
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.ignore_occlusion_culling = true
	mesh.extra_cull_margin = 16384.0
	mesh.material_override = material
	return mesh


func _sync_camera() -> void:
	if not is_instance_valid(_source) or not _source.is_inside_tree() or is_queued_for_deletion(): return
	if _view.render_target_update_mode == SubViewport.UPDATE_DISABLED: return
	var scale := lerpf(1.0, 0.5, smoothstep(0.0, 0.35, _blur))
	var size := Vector2i(_source.get_viewport().get_visible_rect().size * scale).max(Vector2i(2, 2))
	if _view.size != size: _view.size = size
	if _blur_overlay.visible:
		var resolution_compensation := log(maxf(0.25, float(size.y) / 360.0)) / log(2.0)
		_blur_material.set_shader_parameter("blur_level", maxf(0.0, _blur * (6.0 + resolution_compensation)))
	ViewBlend.copy_camera_pose(_source, _outside)
	_background.global_position = _source.global_position
