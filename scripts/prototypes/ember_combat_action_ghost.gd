extends Node3D
## Render-only snapshot. Meshes, materials and skins stay shared and read-only.
## Skeleton pose and transforms belong to this projection alone.

const GHOST_MATERIAL := preload("res://scripts/prototypes/ember_combat_action_ghost.gdshader")

var _parts: Array[MeshInstance3D] = []
var _motion: Tween
var _fade: Tween
var _opacity := 0.0
var _destination := Vector3.ZERO
var _heading := 0.0
var _showing := false


func snapshot(source: Node3D, anchor: Transform3D) -> void:
	var skeletons := {}
	var materials := {}
	var meshes := source.find_children("*", "MeshInstance3D", true, false)
	if source is MeshInstance3D:
		meshes.push_front(source)
	var from_world := anchor.affine_inverse()
	for mesh: MeshInstance3D in meshes:
		if mesh.mesh == null or not mesh.is_visible_in_tree() or mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var part := MeshInstance3D.new()
		part.mesh = mesh.mesh
		part.transform = from_world * mesh.global_transform
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface)
			if not materials.has(material):
				materials[material] = _ghost_material(material)
			part.set_surface_override_material(surface, materials[material])
		add_child(part)
		var skeleton := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
		if skeleton != null and mesh.skin != null:
			if not skeletons.has(skeleton):
				skeletons[skeleton] = _copy_pose(skeleton, from_world)
			part.skin = mesh.skin
			part.skeleton = part.get_path_to(skeletons[skeleton])
		for shape in mesh.get_blend_shape_count():
			part.set_blend_shape_value(shape, mesh.get_blend_shape_value(shape))
		_parts.append(part)
	_set_opacity(0.0)


func _ghost_material(source: Material) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GHOST_MATERIAL
	if source is BaseMaterial3D:
		material.set_shader_parameter("base_texture", source.albedo_texture)
		material.set_shader_parameter("base_factor", source.albedo_color)
	elif source is ShaderMaterial:
		var texture: Variant = source.get_shader_parameter("base_texture")
		var factor: Variant = source.get_shader_parameter("base_factor")
		if texture is Texture2D:
			material.set_shader_parameter("base_texture", texture)
		if factor is Vector4:
			material.set_shader_parameter("base_factor", Color(factor.x, factor.y, factor.z, factor.w))
		elif factor is Color:
			material.set_shader_parameter("base_factor", factor)
	return material


func _copy_pose(source: Skeleton3D, from_world: Transform3D) -> Skeleton3D:
	var pose := Skeleton3D.new()
	pose.transform = from_world * source.global_transform
	for bone in source.get_bone_count():
		pose.add_bone(source.get_bone_name(bone))
	for bone in source.get_bone_count():
		pose.set_bone_parent(bone, source.get_bone_parent(bone))
		pose.set_bone_rest(bone, source.get_bone_rest(bone))
		pose.set_bone_pose_position(bone, source.get_bone_pose_position(bone))
		pose.set_bone_pose_rotation(bone, source.get_bone_pose_rotation(bone))
		pose.set_bone_pose_scale(bone, source.get_bone_pose_scale(bone))
	add_child(pose)
	return pose


func show_intent(destination: Vector3, heading: float) -> void:
	if not _showing:
		_showing = true
		if not visible:
			position = destination
			rotation.y = heading
		show()
		_fade_to(1.0)
	if _destination.is_equal_approx(destination) and is_equal_approx(_heading, heading):
		return
	_destination = destination
	_heading = heading
	if _motion != null:
		_motion.kill()
	_motion = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_motion.tween_property(self, "position", destination, 0.15)
	_motion.tween_property(self, "rotation:y", rotation.y + angle_difference(rotation.y, heading), 0.15)


func dismiss(immediately: bool) -> void:
	if not _showing and (not immediately or not visible):
		return
	_showing = false
	if immediately:
		if _fade != null:
			_fade.kill()
		if _motion != null:
			_motion.kill()
		_set_opacity(0.0)
		hide()
	else:
		_fade_to(0.0)
		_fade.tween_callback(hide)


func _fade_to(opacity: float) -> void:
	if _fade != null:
		_fade.kill()
	_fade = create_tween().set_trans(Tween.TRANS_SINE)
	_fade.tween_method(_set_opacity, _opacity, opacity, 0.14)


func _set_opacity(value: float) -> void:
	_opacity = value
	for part in _parts:
		part.set_instance_shader_parameter("strength", value)
