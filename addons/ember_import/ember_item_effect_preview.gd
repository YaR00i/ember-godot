@tool
extends SubViewportContainer
## Isolated presentation stage for a selected library model or the mechanism sphere.

const Sphere := preload("res://prefabs/items/mechanism_orb.tscn")
const Definition := preload("res://scripts/ember_item_parameter_resource.gd")
const Palette := preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")

var _view: SubViewport
var _turntable: Node3D
var _effect: Node3D
var _scene: PackedScene
var _camera: Camera3D
var _surface: StandardMaterial3D
var sample_sphere := true


func _ready() -> void:
	name = "ParameterEffectViewport"
	stretch = true
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	custom_minimum_size = Vector2(0, 248)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_view)
	var lighting := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Palette.SURFACE_LOW
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c1c9dc")
	environment.ambient_light_energy = 0.58
	lighting.environment = environment
	_view.add_child(lighting)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48, -39, 0)
	key.light_color = Color("#ffe1bd")
	key.light_energy = 1.65
	_view.add_child(key)
	_turntable = Node3D.new()
	_view.add_child(_turntable)
	if sample_sphere:
		var ball := Sphere.instantiate() as MeshInstance3D
		_surface = StandardMaterial3D.new()
		_surface.albedo_color = Color("#767c8d")
		_surface.roughness = 0.34
		_surface.metallic = 0.30
		ball.material_override = _surface
		_turntable.add_child(ball)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 1.18
	_view.add_child(_camera)
	_camera.look_at_from_position(Vector3(1.35, 0.8, 2.25), Vector3.ZERO)
	_camera.make_current()


func set_tint(color: Color) -> void:
	_surface.albedo_color = color


func show_model(model: Node3D) -> void:
	var pivot := Node3D.new()
	_turntable.add_child(pivot)
	pivot.add_child(model)
	var bounds := AABB()
	var found := false
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D: meshes.append(model)
	for mesh: MeshInstance3D in meshes:
		if mesh.mesh == null or not mesh.is_visible_in_tree(): continue
		var box := pivot.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		if box.size.length_squared() <= 0.000001: continue
		bounds = bounds.merge(box) if found else box
		found = true
	if found:
		pivot.position = -bounds.get_center()
		var size := maxf(bounds.size.y, maxf(bounds.size.x, bounds.size.z))
		pivot.scale = Vector3.ONE / maxf(0.001, size)
		pivot.position /= maxf(0.001, size)
		_camera.size = 1.46


func show_effect(scene: PackedScene) -> bool:
	if scene != null and not Definition._scene_is_3d(scene): scene = null
	if scene != _scene:
		_scene = scene
		replay()
	return _effect != null


func replay() -> void:
	if is_instance_valid(_effect): _effect.free()
	_effect = null
	if _scene == null: return
	_effect = _scene.instantiate() as Node3D
	if _effect == null: return
	_turntable.add_child(_effect)
	for player in _effect.find_children("*", "AnimationPlayer", true, false):
		if not player.autoplay.is_empty(): player.play(player.autoplay)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_turntable.rotate_y(event.relative.x * 0.012)
		accept_event()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_camera.size = maxf(_camera.size / 1.12, 0.35)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_camera.size = minf(_camera.size * 1.12, 12.0)
			accept_event()
