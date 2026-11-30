@tool
extends Node
## Binds ACT strand data at avatar creation. Hair geometry remains native and skinned.

const HairShader = preload("res://shaders/ember_act_hair.gdshader")
const PARAMETERS = [
	"center_mm", "width_front_mm", "width_rear_mm", "min_mm", "max_mm", "move_mm",
	"strength", "lower_width", "braid_width", "lower_start_mm", "lower_strength",
	"tip_length", "tip_width", "tip_up", "tip_down", "taper_pct", "tip_variation_pct",
	"gap", "tilt_pct", "dark_thickness", "dark_shift_up", "dark_shift_down",
	"tilt_enabled", "dark_enabled", "fringe_relief",
]

static var _variants: Dictionary = {}
static var _bundles: Dictionary = {}
static var _visibility_frame := -1
static var _visibility_camera := 0
static var _visibility_planes: Array[Plane] = []
var camera_visibility_enabled := false
var _camera_bounds := AABB()
var _meshes: Array[MeshInstance3D] = []
var _face_meshes: Array[MeshInstance3D] = []
var _default_meshes: Array[MeshInstance3D] = []
var _style_anchor: BoneAttachment3D
var _outline_passes: Dictionary
var _hair_with_outline: ShaderMaterial
var _default_materials: Array[ShaderMaterial] = []
var _style_materials: Array[ShaderMaterial] = []
var _glint_strength := 1.0
var _lamp_band_strength := 1.0
var _original_visibility: Dictionary = {}
var _rig: Skeleton3D
var preview_sun: DirectionalLight3D
var _head := -1
var _last_frame: Array[Vector4] = []


static func attach(avatar: Node3D, rig: Skeleton3D, source_path: String, outlines: Dictionary, toon: Array[ShaderMaterial], faces: Array[MeshInstance3D]) -> Node:
	var path := source_path.get_basename() + ".hair.res"
	if not source_path.is_empty() and not _bundles.has(path):
		var bundle := load(path) as Resource if ResourceLoader.exists(path) else null
		_bundles[path] = bundle if bundle != null and bundle.get_meta("source_hash", "") == FileAccess.get_sha256(source_path) else null
	var resource := _bundles.get(path) as Resource
	if resource == null and faces.is_empty():
		return null
	var controller := new()
	controller.name = "ActHairHighlights"
	controller._rig = rig
	controller._outline_passes = outlines
	controller._head = rig.find_bone(&"J_Bip_C_Head")
	controller._face_meshes.assign(faces)
	var parts: Array = resource.get_meta("parts", []) if resource != null else []
	for part: Dictionary in parts:
		var mesh := avatar.get_node_or_null(part.path) as MeshInstance3D
		if mesh == null or not is_instance_valid(part.mesh):
			continue
		mesh.mesh = part.mesh
		for index: int in part.surfaces:
			var original := mesh.get_active_material(index)
			var surface: Dictionary = part.surfaces[index]
			var material := _make_material(surface, original)
			mesh.set_surface_override_material(index, material)
			controller._default_materials.append(material)
			var old_index := toon.find(original)
			if old_index >= 0:
				toon[old_index] = material
			if original is ShaderMaterial and outlines.has(original):
				var outline: ShaderMaterial = outlines[original]
				_match_hair_outline(outline, material, surface.material)
				outlines[material] = outline
				outlines.erase(original)
				if controller._hair_with_outline == null:
					controller._hair_with_outline = material
		controller._meshes.append(mesh)
	if controller._meshes.is_empty() and controller._face_meshes.is_empty():
		controller.free()
		return null
	controller._default_meshes.assign(controller._meshes)
	# Refresh after the camera and the character have moved this frame.
	controller.process_priority = 10
	avatar.add_child(controller)
	controller._update_camera_bounds()
	controller.refresh_light()
	return controller


static func attach_exported(avatar: Node3D, rig: Skeleton3D) -> Node:
	var controller := new()
	controller.name = "ActHairHighlights"
	controller._rig = rig
	controller._head = rig.find_bone(&"J_Bip_C_Head")
	for mesh: MeshInstance3D in avatar.find_children("*", "MeshInstance3D", true, false):
		var extras: Dictionary = mesh.get_meta("extras", {})
		if not extras.has("act_hair_surfaces") or mesh.mesh == null: continue
		var profiles: Variant = JSON.parse_string(extras["act_hair_surfaces"])
		if not profiles is Dictionary: continue
		for index in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(index) as StandardMaterial3D
			if source == null or not profiles.has(source.resource_name): continue
			var format: int = mesh.mesh.surface_get_format(index)
			if not (format & Mesh.ARRAY_FORMAT_TEX_UV2) or not (format & Mesh.ARRAY_FORMAT_CUSTOM0): continue
			var material := _make_material({"material":source, "settings":profiles[source.resource_name]}, source)
			mesh.set_surface_override_material(index, material)
			controller._default_materials.append(material)
			if not controller._meshes.has(mesh): controller._meshes.append(mesh)
	if controller._meshes.is_empty() or controller._head < 0:
		controller.free()
		return null
	controller._default_meshes.assign(controller._meshes)
	controller.process_priority = 10
	avatar.add_child(controller)
	if avatar.is_inside_tree():
		controller._update_camera_bounds()
		controller.refresh_light()
	return controller


func apply_style(model: Node3D, profile: Dictionary) -> bool:
	if model == null or model.get_parent() != null or _head < 0 or profile.get("schema") != 1 or not profile.get("surfaces") is Dictionary:
		return false
	var settings := profile.get("surfaces", {}) as Dictionary
	var meshes: Array[MeshInstance3D] = []
	var bindings := []
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for index in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(index) as StandardMaterial3D
			if material == null or not settings.has(material.resource_name):
				continue
			var flags: int = mesh.mesh.surface_get_format(index)
			if not (flags & Mesh.ARRAY_FORMAT_TEX_UV2) or not (flags & Mesh.ARRAY_FORMAT_CUSTOM0):
				return false
			bindings.append([mesh, index, material])
			if not meshes.has(mesh):
				meshes.append(mesh)
	if meshes.is_empty():
		return false
	# The exported wearer rig is the root rig. Any hair-card rigs are descendants.
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	var rig := rigs[0] as Skeleton3D if not rigs.is_empty() else null
	if rig == null or rig.find_bone(&"J_Bip_C_Head") < 0:
		return false
	var rest := rig.get_bone_global_rest(rig.find_bone(&"J_Bip_C_Head"))
	var node: Node3D = rig
	while node != model:
		rest = node.transform * rest
		node = node.get_parent() as Node3D
		if node == null:
			return false
	clear_style()
	for binding: Array in bindings:
		var source := binding[2] as StandardMaterial3D
		var material := _make_material({
			"material": source, "settings": settings[source.resource_name],
		}, source)
		_style_materials.append(material)
		_apply_game_lighting(material)
		if _hair_with_outline != null:
			var outline := _outline_passes[_hair_with_outline].duplicate() as ShaderMaterial
			_match_hair_outline(outline, material, source)
			_outline_passes[material] = outline
			if _hair_with_outline.next_pass != null:
				material.next_pass = outline
		binding[0].set_surface_override_material(binding[1], material)
	for mesh in _default_meshes:
		_original_visibility[mesh] = mesh.visible
		mesh.hide()
	_style_anchor = BoneAttachment3D.new()
	_style_anchor.bone_name = _rig.get_bone_name(_head)
	_rig.add_child(_style_anchor)
	_style_anchor.add_child(model)
	model.transform = rest.affine_inverse()
	_meshes.assign(meshes)
	_last_frame.clear()
	refresh_light()
	return true


func clear_style() -> void:
	if not is_instance_valid(_style_anchor):
		return
	_style_anchor.hide()
	_style_anchor.queue_free()
	_style_anchor = null
	for material in _style_materials:
		_outline_passes.erase(material)
	_style_materials.clear()
	for mesh: MeshInstance3D in _original_visibility:
		mesh.visible = _original_visibility[mesh]
	_original_visibility.clear()
	_meshes.assign(_default_meshes)
	_last_frame.clear()
	refresh_light()


func can_edit_game_lighting() -> bool:
	return not _default_materials.is_empty() or not _style_materials.is_empty()


func set_game_lighting(glint_strength: float, lamp_band_strength: float) -> void:
	_glint_strength = glint_strength
	_lamp_band_strength = lamp_band_strength
	for material in _default_materials:
		_apply_game_lighting(material)
	for material in _style_materials:
		_apply_game_lighting(material)


func _apply_game_lighting(material: ShaderMaterial) -> void:
	material.set_shader_parameter("strand_glint_strength", _glint_strength)
	material.set_shader_parameter("local_band_strength", _lamp_band_strength)


static func _match_hair_outline(outline: ShaderMaterial, material: ShaderMaterial, source: StandardMaterial3D) -> void:
	for parameter in ["base_texture", "base_factor", "base_uv_scale", "base_uv_offset"]:
		outline.set_shader_parameter(parameter, material.get_shader_parameter(parameter))
	var cutoff := source.alpha_scissor_threshold if source.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.5
	outline.set_shader_parameter("alpha_cutoff", cutoff)


static func _make_material(surface: Dictionary, original: Material) -> ShaderMaterial:
	var source := surface.material as StandardMaterial3D
	var result := ShaderMaterial.new()
	var key := Vector2i(source.cull_mode, source.transparency)
	if not _variants.has(key):
		var shader := Shader.new()
		var code := HairShader.code
		if source.cull_mode == BaseMaterial3D.CULL_DISABLED:
			code = code.replace("cull_back;", "cull_disabled;")
		elif source.cull_mode == BaseMaterial3D.CULL_FRONT:
			code = code.replace("cull_back;", "cull_front;")
		var alpha := 0
		match source.transparency:
			BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				alpha = 1
			BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS:
				alpha = 2
				# Solid texels of blended hair must also enter the shadow map.
				code = code.replace("render_mode ", "render_mode depth_prepass_alpha, ")
			BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
				alpha = 3
		shader.code = code.replace("#define ACT_ALPHA_MODE 0", "#define ACT_ALPHA_MODE %d" % alpha)
		_variants[key] = shader
	result.shader = _variants[key]
	var appearance := original as ShaderMaterial
	var texture: Texture2D = appearance.get_shader_parameter("base_texture") if appearance != null else source.albedo_texture
	var factor: Variant = appearance.get_shader_parameter("base_factor") if appearance != null else source.albedo_color
	result.next_pass = original.next_pass if original != null else null
	result.set_shader_parameter("base_texture", texture if texture != null else source.albedo_texture)
	result.set_shader_parameter("base_factor", factor)
	result.set_shader_parameter("base_uv_scale", Vector2(source.uv1_scale.x, source.uv1_scale.y))
	result.set_shader_parameter("base_uv_offset", Vector2(source.uv1_offset.x, source.uv1_offset.y))
	result.set_shader_parameter("alpha_threshold", source.alpha_hash_scale if source.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH else source.alpha_scissor_threshold)
	var settings: Dictionary = surface.settings
	if source.emission_enabled:
		result.set_shader_parameter("paint_texture", source.emission_texture)
		result.set_shader_parameter("paint_factor", source.emission)
		result.set_shader_parameter("paint_multiply", source.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY)
		result.set_shader_parameter("paint_has_texture", source.emission_texture != null)
		result.set_shader_parameter("paint_strength", clampf(float(settings.get("paint_strength", 0.0)), 0.0, 1.0) * 0.16)
	for name: String in PARAMETERS:
		if settings.has(name):
			result.set_shader_parameter(name, settings[name])
	for name in ["color", "lower_color", "dark_color"]:
		var rgb: Array = settings.get(name, [])
		if rgb.size() >= 3:
			result.set_shader_parameter(name, Color(rgb[0], rgb[1], rgb[2]))
	return result


func bind_faces(faces: Array[MeshInstance3D]) -> void:
	_face_meshes.assign(faces)
	_last_frame.clear()
	refresh_light()


func _update_camera_bounds() -> void:
	var avatar := get_parent() as Node3D
	var first := true
	for mesh: MeshInstance3D in avatar.find_children("*", "MeshInstance3D", true, false):
		var local := avatar.global_transform.affine_inverse() * mesh.global_transform
		var box := local * mesh.get_aabb()
		_camera_bounds = box if first else _camera_bounds.merge(box)
		first = false


func _in_camera(avatar: Node3D) -> bool:
	# A replacement hairstyle can extend beyond the original avatar bounds.
	if is_instance_valid(_style_anchor) or not _camera_bounds.has_volume():
		return true
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(camera) or camera.get_world_3d() != avatar.get_world_3d():
		return true
	var frame := Engine.get_process_frames()
	if _visibility_frame != frame or _visibility_camera != camera.get_instance_id():
		_visibility_frame = frame
		_visibility_camera = camera.get_instance_id()
		_visibility_planes = camera.get_frustum()
	var center := avatar.to_global(_camera_bounds.get_center())
	var scale := avatar.global_basis.get_scale().abs()
	var radius := (_camera_bounds.size.length() * 0.5 + 0.5) * maxf(scale.x, maxf(scale.y, scale.z))
	for plane in _visibility_planes:
		if plane.distance_to(center) > radius:
			return false
	return true


func _process(_delta: float) -> void:
	if camera_visibility_enabled and not Engine.is_editor_hint() and not _in_camera(get_parent() as Node3D):
		return
	refresh_light()


func refresh_light() -> void:
	var avatar := get_parent() as Node3D
	if avatar == null or not avatar.is_visible_in_tree():
		return
	var scene := get_tree().current_scene
	var sun: DirectionalLight3D = preview_sun
	var moon: DirectionalLight3D
	if sun == null and scene != null:
		var map := scene.get_node_or_null("Map") as EmberMapLoader
		if map != null:
			sun = map.world_sun_node()
		for path in ["Map/Look", "Lighting", "Look", "."]:
			var look := scene.get_node_or_null(path)
			if look == null:
				continue
			if sun == null:
				sun = look.get_node_or_null("Sun") as DirectionalLight3D
			if moon == null:
				moon = look.get_node_or_null("Moon") as DirectionalLight3D
			if sun != null and moon != null:
				break
	if moon != null and moon.is_visible_in_tree() and (sun == null or not sun.is_visible_in_tree() or moon.light_energy > sun.light_energy):
		sun = moon
	var direction := Vector3.ZERO
	if sun != null and sun.is_visible_in_tree() and sun.light_energy > 0.0:
		direction = sun.global_basis.z.normalized()
	var world_per_metre := maxf(avatar.global_basis.y.length(), 0.001)
	var axes := avatar.global_basis.orthonormalized()
	var pivot := avatar.global_position
	if _head >= 0:
		var pose := _rig.get_bone_global_pose(_head)
		var rest := _rig.get_bone_global_rest(_head)
		var rig_axes := _rig.global_basis.orthonormalized()
		axes = rig_axes * pose.basis.orthonormalized() * rest.basis.orthonormalized().inverse() * rig_axes.inverse() * axes
		pivot = _rig.to_global(pose.origin)
	var frame: Array[Vector4] = [
		Vector4(direction.x, direction.y, direction.z, 1.0 if direction != Vector3.ZERO else 0.0),
		Vector4(axes.x.x, axes.x.y, axes.x.z, world_per_metre),
		Vector4(axes.y.x, axes.y.y, axes.y.z, 0.0),
		Vector4(pivot.x, pivot.y, pivot.z, 0.0),
	]
	if _last_frame == frame:
		return
	_last_frame = frame
	for mesh in _meshes:
		mesh.set_instance_shader_parameter("hair_key_light", frame[0])
		_set_head_frame(mesh, axes, pivot, world_per_metre)
	for mesh in _face_meshes:
		_set_head_frame(mesh, axes, pivot, world_per_metre)


func _set_head_frame(mesh: MeshInstance3D, axes: Basis, pivot: Vector3, world_per_metre: float) -> void:
	mesh.set_instance_shader_parameter("hair_head_right", axes.x)
	mesh.set_instance_shader_parameter("hair_head_up", axes.y)
	mesh.set_instance_shader_parameter("hair_head_origin", pivot)
	mesh.set_instance_shader_parameter("hair_world_per_metre", world_per_metre)
