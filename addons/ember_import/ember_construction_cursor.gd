@tool
extends RefCounted
## Draws the current editor cursor into the viewport world without entering the authored scene.

const GRID_SHADER := preload("res://shaders/ember_construction_surface_grid.gdshader")
const GRID_COLOR := Color("ffc768")
const FREE_COLOR := Color("6ce6fb")
const LINK_COLOR := Color("87ffae")
const INVALID_COLOR := Color("ff8c73")

var _mesh: BoxMesh
var _ground_mesh: PlaneMesh
var _terrain_receiver := false
var _terrain_heights := RID()
var _terrain_regions := PackedInt32Array()
var _material: ShaderMaterial
var _instance := RID()
var _scenario := RID()
var _last := {}


func show_on(scenario: RID, cursor: Dictionary, distance: float, terrain: Terrain3D = null) -> void:
	if not scenario.is_valid() or not cursor.has("surface_position"):
		hide()
		return
	var ground: bool = is_instance_valid(terrain) and cursor.get("kind", "") == "Грунт"
	var heights := terrain.data.get_height_maps_rid() if ground else RID()
	var radius_scale := clampf(snappedf(distance * 0.042, 0.1), 0.0, 4.8)
	if _scenario == scenario and _last.get("cursor") == cursor and _last.get("scale") == radius_scale and _terrain_heights == heights:
		return
	_last = {"cursor": cursor.duplicate(), "scale": radius_scale}
	_ensure_instance()
	if _scenario != scenario:
		_scenario = scenario
		RenderingServer.instance_set_scenario(_instance, _scenario)

	var point: Vector3 = cursor.surface_position
	var kind: String = cursor.get("kind", "")
	var free_mesh := kind == "Объект"
	var raw_normal: Vector3 = cursor.get("normal", Vector3.UP)
	var normal := raw_normal.normalized() if raw_normal.is_finite() and not raw_normal.is_zero_approx() else Vector3.UP
	# The map grid is horizontal and the depth texture bends the drawn grid onto the terrain.
	var right := Vector3.RIGHT
	var forward := Vector3.BACK
	if free_mesh:
		var reference := Vector3.UP if absf(normal.y) < 0.97 else Vector3.BACK
		right = reference.cross(normal).normalized()
		forward = right.cross(normal).normalized()
	var step: float = cursor.get("step", 0.0)
	var spacing := step if step > 0.0 else 0.5
	var radius := maxf(2.7 * spacing, radius_scale)
	var thickness := 0.68 if kind == "Грунт" else 0.18
	var normal_up := normal if free_mesh else Vector3.UP
	var tint := color_for(cursor)
	_material.set_shader_parameter("surface_point", point)
	_material.set_shader_parameter("surface_normal", normal)
	_material.set_shader_parameter("grid_right", right)
	_material.set_shader_parameter("grid_forward", forward)
	_material.set_shader_parameter("grid_offset", cursor.get("grid_offset", Vector2.ZERO))
	_material.set_shader_parameter("spacing", spacing)
	_material.set_shader_parameter("radius", radius)
	_material.set_shader_parameter("thickness", thickness)
	_material.set_shader_parameter("ring_size", clampf(radius * 0.19, 0.23, 0.56))
	_material.set_shader_parameter("tint", tint)
	_material.set_shader_parameter("transparent_plane", kind == "Вода")
	_set_terrain_receiver(terrain, heights)
	var extent := thickness if free_mesh else maxf(thickness, radius * 0.9)
	var proxy_basis := Basis(right * radius, normal_up * extent, forward * radius)
	RenderingServer.instance_set_transform(_instance, Transform3D(proxy_basis, point))
	RenderingServer.instance_set_visible(_instance, true)


static func color_for(cursor: Dictionary) -> Color:
	if cursor.has("error"): return INVALID_COLOR
	if cursor.get("linked", false): return LINK_COLOR
	return GRID_COLOR if cursor.get("step", 0.0) > 0.0 else FREE_COLOR


func hide() -> void:
	_last.clear()
	if _instance.is_valid(): RenderingServer.instance_set_visible(_instance, false)


func _set_terrain_receiver(terrain: Terrain3D, heights: RID) -> void:
	var enabled := heights.is_valid()
	if _terrain_receiver != enabled:
		_terrain_receiver = enabled
		_material.set_shader_parameter("terrain_receiver", enabled)
		var proxy: Mesh = _ground_mesh if enabled else _mesh
		RenderingServer.instance_set_base(_instance, proxy.get_rid())
		var bounds := AABB(Vector3(-1.0, -2.5, -1.0), Vector3(2.0, 5.0, 2.0)) if enabled else AABB()
		RenderingServer.instance_set_custom_aabb(_instance, bounds)
	if enabled:
		var regions := terrain.data.get_region_map()
		if regions != _terrain_regions or _terrain_heights != heights:
			_terrain_regions = regions
			_material.set_shader_parameter("terrain_regions", _terrain_regions)
			_material.set_shader_parameter("terrain_region_size", float(terrain.region_size))
			_material.set_shader_parameter("terrain_vertex_spacing", terrain.vertex_spacing)
			RenderingServer.material_set_param(_material.get_rid(), &"terrain_heights", heights)
	_terrain_heights = heights


func _ensure_instance() -> void:
	if _instance.is_valid(): return
	_material = ShaderMaterial.new()
	_material.shader = GRID_SHADER
	_material.render_priority = 75
	_mesh = BoxMesh.new()
	_mesh.size = Vector3(2, 2, 2)
	_mesh.material = _material
	_ground_mesh = PlaneMesh.new()
	_ground_mesh.size = Vector2(2.0, 2.0)
	_ground_mesh.subdivide_width = 23
	_ground_mesh.subdivide_depth = 23
	_ground_mesh.flip_faces = true
	_ground_mesh.material = _material
	_instance = RenderingServer.instance_create()
	RenderingServer.instance_set_base(_instance, _mesh.get_rid())
	RenderingServer.instance_geometry_set_cast_shadows_setting(_instance, RenderingServer.SHADOW_CASTING_SETTING_OFF)
	RenderingServer.instance_geometry_set_flag(_instance, RenderingServer.INSTANCE_FLAG_IGNORE_OCCLUSION_CULLING, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _instance.is_valid():
		RenderingServer.free_rid(_instance)
