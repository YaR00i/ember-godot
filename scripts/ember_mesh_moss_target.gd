@tool
extends Node3D
## Scene-owned paint for one visible mesh, including children of imported scenes.

const Moss := preload("res://scripts/ember_object_moss.gd")
const OverlayShader := preload("res://shaders/ember_mesh_moss.gdshader")
const SurfaceCover := preload("res://scripts/ember_surface_cover.gd")
const CrystalGrowth := preload("res://scripts/ember_crystal_growth.gd")

@export_storage var visual_path: NodePath
@export_storage var cover_kind := Moss.GROUND_KIND
@export_storage var moss_mask := PackedByteArray():
	set(value):
		moss_mask = value if value.size() == Moss.BYTE_COUNT and value.count(0) < value.size() else PackedByteArray()
		if is_inside_tree() and is_node_ready():
			_apply_moss()

var _overlay: ShaderMaterial
var _cover: MeshInstance3D
var _tufts: MeshInstance3D
var _detail := Vector3.ZERO
var _snow_bindings := {}
var _material_owner: Node


func _ready() -> void:
	if cover_kind == SurfaceCover.SNOW:
		add_to_group(SurfaceCover.SNOW_GROUP)
		var visual := get_node_or_null(visual_path) as MeshInstance3D
		var ancestor: Node = visual
		while ancestor != null:
			if ancestor.has_signal("surface_materials_changed"):
				_material_owner = ancestor
				ancestor.connect("surface_materials_changed", refresh_surface_materials)
				break
			ancestor = ancestor.get_parent()
	if not moss_mask.is_empty():
		_apply_moss.call_deferred()


func _exit_tree() -> void:
	if is_instance_valid(_material_owner) and _material_owner.is_connected("surface_materials_changed", refresh_surface_materials):
		_material_owner.disconnect("surface_materials_changed", refresh_surface_materials)
	_material_owner = null
	_clear_visuals()
	request_ready()


static func paint_bounds(visual: MeshInstance3D) -> AABB:
	var bounds := visual.get_aabb()
	var minimum := maxf(bounds.size.length() * 0.005, 0.001)
	var padding := (Vector3.ONE * minimum - bounds.size).max(Vector3.ZERO)
	return AABB(bounds.position - padding * 0.5, bounds.size + padding)


func preview_moss_details(detail: Vector3) -> void:
	_detail = detail
	if _overlay != null:
		_refresh_tufts()


func _apply_moss() -> void:
	if not is_inside_tree(): return
	var visual := get_node_or_null(visual_path) as MeshInstance3D
	if moss_mask.is_empty() or visual == null or visual.mesh == null:
		_clear_visuals()
		return
	var bounds := paint_bounds(visual)
	if cover_kind == SurfaceCover.SNOW and _bind_native_snow(visual, bounds):
		return
	if _overlay == null:
		_overlay = ShaderMaterial.new()
		_overlay.shader = OverlayShader
		if SurfaceCover.is_smolder(cover_kind):
			SurfaceCover.bind_smolder(_overlay, cover_kind)
		_cover = MeshInstance3D.new()
		_cover.mesh = visual.mesh
		_cover.material_override = _overlay
		_cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.add_child(_cover, false, Node.INTERNAL_MODE_BACK)
		if cover_kind in [Moss.GROUND_KIND, SurfaceCover.CRYSTAL]:
			_tufts = MeshInstance3D.new()
			_tufts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_tufts.visibility_range_end = 192.0
			_tufts.visibility_range_end_margin = 48.0
			_tufts.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			visual.add_child(_tufts, false, Node.INTERNAL_MODE_BACK)
			if cover_kind == Moss.GROUND_KIND: add_to_group(Moss.PAINTED_GROUP)
	_overlay.set_shader_parameter("cover_kind", cover_kind)
	_cover.mesh = visual.mesh
	if cover_kind == SurfaceCover.SNOW: SurfaceCover.bind_snow(_overlay, _snow_unit())
	_overlay.set_shader_parameter("object_moss_enabled", true)
	_overlay.set_shader_parameter("object_moss_mask", Moss.texture(moss_mask))
	_overlay.set_shader_parameter("object_moss_origin", bounds.position)
	_overlay.set_shader_parameter("object_moss_extent", bounds.size)
	var dark := Moss.preset.shadow_color.srgb_to_linear()
	var light := Moss.preset.light_color.srgb_to_linear()
	_overlay.set_shader_parameter("object_moss_shadow", Vector3(dark.r, dark.g, dark.b))
	_overlay.set_shader_parameter("object_moss_light", Vector3(light.r, light.g, light.b))
	_refresh_tufts()


func refresh_surface_materials() -> void:
	if cover_kind == SurfaceCover.SNOW and is_node_ready(): _apply_moss()


func refresh_snow_settings() -> void:
	refresh_surface_materials()


func _snow_unit() -> float:
	var ancestor := get_parent()
	while ancestor != null:
		if ancestor is EmberMapLoader: return ancestor.imported_tile_size
		ancestor = ancestor.get_parent()
	return 16.0


func _bind_native_snow(visual: MeshInstance3D, bounds: AABB) -> bool:
	# Keep the host's depth/relief and leaf alpha in the same draw. A coplanar
	# second mesh fights the stone's POM depth and reveals leaf cards.
	var slots:Array[int]=[]
	if visual.material_override!=null:slots.append(-1)
	if slots.is_empty():
		for surface in visual.mesh.get_surface_count():slots.append(surface)
	for surface in slots:
		var active := (visual.material_override if surface<0 else visual.get_active_material(surface)) as ShaderMaterial
		if active == null or active.get_shader_parameter("surface_snow_enabled") == null: return false
	_clear_snow_bindings()
	# A cold-open prop may publish its final leaf shader after the first paint
	# callback. Remove that provisional overlay when the native path takes over.
	if is_instance_valid(_cover):
		_cover.hide()
		_cover.queue_free()
	_cover = null
	_overlay = null
	var texture := Moss.texture(moss_mask)
	for surface in slots:
		var base := visual.material_override if surface<0 else visual.get_surface_override_material(surface)
		var active := (visual.material_override if surface<0 else visual.get_active_material(surface)) as ShaderMaterial
		var installed := active.duplicate() as ShaderMaterial
		installed.set_meta("ember_derived_tree_material", true)
		SurfaceCover.bind_snow(installed, _snow_unit())
		installed.set_shader_parameter("surface_snow_enabled", true)
		installed.set_shader_parameter("surface_snow_mask", texture)
		installed.set_shader_parameter("surface_snow_origin", bounds.position)
		installed.set_shader_parameter("surface_snow_extent", bounds.size)
		_snow_bindings[surface] = {"base": base, "installed": installed, "visual": weakref(visual)}
		if surface<0:visual.material_override=installed
		else:visual.set_surface_override_material(surface, installed)
	return true


func _clear_snow_bindings() -> void:
	for surface: int in _snow_bindings:
		var binding: Dictionary = _snow_bindings[surface]
		var visual := binding.visual.get_ref() as MeshInstance3D
		if is_instance_valid(visual) and visual.mesh != null and surface < visual.mesh.get_surface_count():
			if surface<0:
				if visual.material_override==binding.installed:visual.material_override=binding.base
			elif visual.get_surface_override_material(surface) == binding.installed:
				visual.set_surface_override_material(surface, binding.base)
	_snow_bindings.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_EDITOR_PRE_SAVE: _clear_snow_bindings()
	elif what == NOTIFICATION_EDITOR_POST_SAVE and cover_kind == SurfaceCover.SNOW:
		_apply_moss.call_deferred()


func _refresh_tufts() -> void:
	if _tufts == null: return
	var visual := get_node_or_null(visual_path) as MeshInstance3D
	if visual == null or visual.mesh == null:
		return
	if cover_kind == SurfaceCover.CRYSTAL:
		var bounds := paint_bounds(visual)
		var scale := visual.global_basis.get_scale().abs()
		var unit := minf(bounds.size.length() * 0.68, 16.0 / maxf(scale.x, maxf(scale.y, scale.z)))
		_tufts.mesh = CrystalGrowth.on_mesh(visual.mesh, bounds, moss_mask, Moss.SIZE, unit)
		return
	var detail := _detail if _detail.x > 0.0 else Moss.saved_detail()
	_tufts.mesh = Moss.tuft_mesh(visual.mesh, paint_bounds(visual), moss_mask, detail)


func _clear_visuals() -> void:
	_clear_snow_bindings()
	if is_instance_valid(_cover): _cover.queue_free()
	if is_instance_valid(_tufts): _tufts.queue_free()
	_cover = null
	_tufts = null
	_overlay = null
	remove_from_group(Moss.PAINTED_GROUP)
