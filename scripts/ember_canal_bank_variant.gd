@tool
extends Node3D

const CutGeometry = preload("res://scripts/ember_canal_cut_geometry.gd")
const Plan = preload("res://scripts/ember_terrain_plan_resource.gd")
const RoadMath = preload("res://scripts/prototypes/ember_terrain_plan_math.gd")
const Plot = preload("res://addons/ember_import/ember_plot_construction.gd")
const RoadFinish = preload("res://scripts/ember_native_road_finish.gd")
const PavingField = preload("res://scripts/ember_canal_paving.gd")
const PAVING_REVISION := 3
const PAVING_KEY := &"_ember_canal_paving_key"
const ROAD := &"_ember_construction_road"
const START := 1
const FINISH := 2
const END_PICK_M := 2.0
const OUTSIDE_M := 3.0
const INSIDE_M := 4.75

@export_enum("Земляные откосы", "Каменная кладка") var bank_style := 1:
	set(value):
		bank_style = value
		_refresh_style()

@export var stone_material: Material:
	set(value):
		stone_material = value
		_refresh_style()

## Отделка стен и цоколя ниже верхнего борта.
@export var channel_stone: Material:
	set(value):
		channel_stone = value
		_refresh_style()

@export_range(0.0, 1.0, 0.05, "suffix:м") var stone_bridge_rise := 0.0:
	set(value):
		stone_bridge_rise = value
		_refresh_style()

@export_storage var stone_surfaces: Array[NodePath] = []
@export_storage var street_surfaces: Array[NodePath] = []
@export_storage var closed_quay_meshes: Dictionary = {}
@export_storage var bank_road_ids := PackedStringArray()
@export var street_paving := false:
	set(value):
		street_paving = value
		_refresh_style()

var _paving: StandardMaterial3D
var _coping_mortar: StandardMaterial3D
var _mapped := {}
var _paving_profile := {}
var _coping_source: Mesh
var _coping_openings: Array[Dictionary] = []

var _open_ends := 0
var _opening_width_m := 4.0

@export_storage var open_ends: int:
	get: return _open_ends
	set(value):
		if value == _open_ends: return
		if is_node_ready() and Engine.is_editor_hint():
			var linked := _linked_ends()
			if (value & linked) != linked:
				push_warning("Сначала уберите или перенесите русло, которое входит через торец.")
				return
			if not _rebuild_quay(value, _opening_width_m): return
		_open_ends = value
		if is_node_ready(): notify_property_list_changed()

@export_group("Торцы канала")
## Открытый торец даёт проход руслу. Закруглённый восстанавливает кладку и борт по дуге.
@export_enum("Закруглённый", "Открытый") var start_cap: int:
	get: return int((_open_ends & START) != 0)
	set(value): open_ends = (_open_ends & ~START) | (START if value == 1 else 0)

@export_enum("Закруглённый", "Открытый") var finish_cap: int:
	get: return int((_open_ends & FINISH) != 0)
	set(value): open_ends = (_open_ends & ~FINISH) | (FINISH if value == 1 else 0)

@export_range(2.0, 5.0, 0.1, "suffix:м") var opening_width_m: float:
	get: return _opening_width_m
	set(value):
		if is_equal_approx(value, _opening_width_m): return
		if is_node_ready() and Engine.is_editor_hint() and _open_ends != 0:
			if value < _opening_width_m and _linked_ends() != 0:
				push_warning("Сначала уберите или перенесите русло, которое входит через торец.")
				return
			if not _rebuild_quay(_open_ends, value): return
		_opening_width_m = value


func _ready() -> void:
	var masonry := get_node_or_null("КаменнаяКладка")
	if masonry != null and closed_quay_meshes.is_empty() and _open_ends == 0:
		for surface in masonry.get_children():
			if surface is MeshInstance3D and surface.mesh != null:
				closed_quay_meshes[surface.name] = surface.mesh
	_apply_style()


func _validate_property(property: Dictionary) -> void:
	if property.name in [&"start_cap", &"finish_cap"]:
		property.usage = int(property.usage) & ~PROPERTY_USAGE_STORAGE


func _refresh_style() -> void:
	if is_node_ready():
		_apply_style.call_deferred()


func _apply_style() -> void:
	var stone := get_node_or_null("КаменнаяКладка") as Node3D
	if stone == null: return
	var enabled := bank_style == 1
	stone.visible = enabled
	stone.process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	for path in stone_surfaces:
		var surface := get_node_or_null(path) as MeshInstance3D
		if surface != null:
			surface.material_override = stone_material
	for path in street_surfaces:
		var surface := get_node_or_null(path) as MeshInstance3D
		if surface != null:
			surface.material_override = stone_material if enabled else null
	if enabled and street_paving: _apply_street_paving(stone)
	else:
		for surface in _mapped:
			if is_instance_valid(surface) and surface.mesh == _mapped[surface].mesh: surface.mesh = _mapped[surface].source
		_mapped.clear()
		_coping_source = null
		var coping := stone.get_node_or_null("КаменныйБорт") as MeshInstance3D
		if coping != null: RoadFinish._add_finish(coping, &"Камни", null)
		var promenade := stone.get_node_or_null("Променад")
		if promenade != null: RoadFinish._add_finish(promenade, &"ШвыПоворотов", null)
		refresh_stone_bridge(true)
	var map := get_node_or_null("../../..")
	if map != null and map.has_method("queue_native_road_finish"): map.queue_native_road_finish()


func owns_street(id: String) -> bool:
	if bank_style != 1 or not street_paving: return false
	if not bank_road_ids.is_empty(): return bank_road_ids.has(id)
	for path in street_surfaces:
		var surface := get_node_or_null(path) as MeshInstance3D
		if surface != null and surface.get_meta(ROAD, "") == id: return true
	return false


func bridge_approaches() -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if bank_style != 1 or not street_paving: return result
	for path in street_surfaces:
		var surface := get_node_or_null(path) as MeshInstance3D
		if surface != null and surface.mesh != null and not surface.has_meta(ROAD): result.append(surface)
	return result


func outer_street_side(strip: Dictionary) -> int:
	var canal := get_parent() as Path3D
	if canal == null or canal.curve == null: return 0
	var vertices: PackedVector3Array = strip.vertices
	var middle: int = (int(float(int(strip.rows)) / 2)) * int(strip.stride)
	var last: int = strip.stride - 1
	var to_canal: Transform3D = canal.global_transform.affine_inverse() * strip.node.global_transform
	var left: Vector3 = to_canal * vertices[middle]
	var right: Vector3 = to_canal * vertices[middle + last]
	return 0 if left.distance_squared_to(canal.curve.get_closest_point(left)) > right.distance_squared_to(canal.curve.get_closest_point(right)) else last


func _finish_coping(surface: MeshInstance3D) -> void:
	if _coping_mortar == null:
		_coping_mortar = StandardMaterial3D.new()
		_coping_mortar.albedo_color = Color("60696e")
		_coping_mortar.roughness = 0.95
	surface.material_override = _coping_mortar
	var source: Mesh = closed_quay_meshes.get(surface.name, surface.mesh)
	var openings := _opening_boxes(open_ends, opening_width_m)
	if get_parent().has_meta(&"_ember_watercourse_cut"):
		openings.append_array(_bridge_openings())
	if _coping_source == surface.mesh and openings == _coping_openings and surface.has_node("Камни"): return
	_coping_source = surface.mesh
	_coping_openings = openings
	var faces := source.get_faces()
	# The baked top is a quad strip interrupted by the bridge landings.
	if faces.size() % 6 != 0: return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var profile: Dictionary = RoadFinish.CURB_PROFILES.granite
	for i in range(0, faces.size(), 6):
		if not faces[i].is_equal_approx(faces[i + 3]): return
		var corners := PackedVector3Array([faces[i], faces[i + 1], faces[i + 2], faces[i + 5]])
		if faces[i + 1].is_equal_approx(faces[i + 5]):
			corners = PackedVector3Array([faces[i], faces[i + 4], faces[i + 1], faces[i + 2]])
		RoadFinish._block(tool, corners, profile.colors[(int(float(i) / 6)) % profile.colors.size()], 0.075)
	var mesh := RoadFinish._finish_setts(tool, int(float(faces.size()) / 6))
	if mesh == null: return
	if not openings.is_empty(): mesh = CutGeometry.cut(mesh, surface.global_transform, openings)
	RoadFinish._add_finish(surface, &"Камни", mesh)


func _bridge_openings() -> Array[Dictionary]:
	var openings: Array[Dictionary] = []
	var props := get_parent().get_parent() as Node3D
	var origin: Vector2 = props.get_parent().get_meta(&"_ember_construction_origin", Vector2.ZERO)
	for bridge in props.get_children():
		if not bridge is StaticBody3D: continue
		var links: Array = bridge.get_meta(&"_ember_construction_bridge_links", [])
		if links.size() != 2 or not bank_road_ids.has(str(links[0].get("road", ""))) or not bank_road_ids.has(str(links[1].get("road", ""))): continue
		if links[0].road == links[1].road: continue
		var outline: PackedVector2Array = bridge.get_meta(&"_ember_bridge_outline", PackedVector2Array())
		var rows := int(float(outline.size()) / 2)
		for i in range(1, rows):
			var a := (outline[i - 1] + outline[-i]) * 0.5
			var b := (outline[i] + outline[-i - 1]) * 0.5
			var direction := a.direction_to(b)
			var forward := Vector3(direction.x, 0.0, direction.y)
			var width := maxf(outline[i].distance_to(outline[-i - 1]), outline[i - 1].distance_to(outline[-i]))
			openings.append({"frame": Transform3D(Basis(Vector3.UP.cross(forward), Vector3.UP, forward),
				Vector3(a.x + origin.x, 0.0, a.y + origin.y)),
				"bounds": Rect2(-width * 0.5, -0.01, width, a.distance_to(b) + 0.02)})
	return openings


func _apply_street_paving(stone: Node3D) -> void:
	if _paving == null:
		_paving = Plot._street_bridge_deck_material("paving", 1.0)
		_paving.uv1_triplanar = false
		_paving.uv1_world_triplanar = false
	var canal := get_parent() as Path3D
	var promenade := stone.get_node_or_null("Променад") as MeshInstance3D
	if promenade != null: _map_paving(promenade, canal)
	var coping := stone.get_node_or_null("КаменныйБорт") as MeshInstance3D
	if coping != null: _finish_coping(coping)
	for local_name in ["ПодпорнаяСтена", "ПодводныйЦоколь"]:
		var wall := stone.get_node_or_null(local_name) as MeshInstance3D
		if wall != null and channel_stone != null: wall.material_override = channel_stone
	for path in street_surfaces:
		var surface := get_node_or_null(path) as MeshInstance3D
		if surface != null and surface.has_meta(ROAD): surface.material_override = null
	for street in canal.get_parent().get_children():
		if street is MeshInstance3D and bank_road_ids.has(str(street.get_meta(ROAD, ""))):
			street.material_override = null
	for approach in bridge_approaches(): _map_paving(approach, canal, true)
	refresh_stone_bridge(true)


func refresh_stone_bridge(force := false) -> void:
	var canal := get_parent() as Path3D
	if canal == null: return
	var house := canal.get_node_or_null("Мосты/КаменныйМост")
	if house == null: return
	var bridge := house.get_node_or_null("Пролёт") as StaticBody3D
	var old_arch := house.get_node_or_null("КаменнаяАрка") as MeshInstance3D
	if bridge == null or old_arch == null: return
	var deck := bridge.get_node_or_null("DeckShape") as CollisionShape3D
	if deck == null or not deck.shape is BoxShape3D: return
	var derived := bridge.get_node_or_null("АрочныйНастил")
	var enabled := stone_bridge_rise > 0.0 and street_paving and bank_style == 1
	if enabled and derived != null and not force: return
	if not enabled and derived == null and not deck.disabled: return
	if derived != null: derived.free()
	var railing: String = bridge.get_meta(Plot.BRIDGE_RAIL_META, "stone")
	deck.disabled = enabled
	old_arch.visible = not enabled
	for child in bridge.get_children():
		if child is MeshInstance3D and child.has_meta(Plot.BRIDGE_STYLE_META): child.visible = not enabled
		if child is CollisionShape3D and child.name in [&"SideGuard", &"SideGuard2"]: child.disabled = enabled or railing == "none"
	if not enabled: return
	var size: Vector3 = deck.shape.size
	var frames: Array[Transform3D] = []
	var rows := maxi(8, ceili(size.z / 0.18))
	for i in range(rows + 1):
		var t := float(i) / rows
		var z := lerpf(-size.z * 0.5, size.z * 0.5, t)
		frames.append(Transform3D(Basis.IDENTITY, Vector3(0, Plot._bridge_height(0.0, 0.0, stone_bridge_rise, t), z)))
	var arch := StaticBody3D.new()
	arch.name = "АрочныйНастил"
	bridge.add_child(arch, false, Node.INTERNAL_MODE_BACK)
	Plot._add_arch_strip(arch, "Deck", frames, Rect2(-size.x * 0.5, -0.20, size.x, 0.20),
		Plot._street_bridge_deck_material("paving", 1.0))
	if railing != "none":
		Plot._add_profile_bridge_rails(arch, frames, size.z / rows, size.x, 1.0, railing, 0.16)
	var rock := channel_stone if channel_stone != null else stone_material
	var barrel := SurfaceTool.new()
	barrel.begin(Mesh.PRIMITIVE_TRIANGLES)
	barrel.set_material(rock)
	var abutment := maxf(0.6, size.z * 0.5 - 0.5)
	for i in rows:
		var a := frames[i].origin
		var b := frames[i + 1].origin
		for side in [-1.0, 1.0]:
			var x: float = size.x * 0.5 * side
			var lower_a := -1.42 + 1.34 * sqrt(maxf(0.0, 1.0 - (a.z / abutment) ** 2))
			var lower_b := -1.42 + 1.34 * sqrt(maxf(0.0, 1.0 - (b.z / abutment) ** 2))
			var p := Vector3(x, a.y - 0.04, a.z)
			var q := Vector3(x, b.y - 0.04, b.z)
			var r := Vector3(x, b.y + lower_b - 0.21, b.z)
			var s := Vector3(x, a.y + lower_a - 0.21, a.z)
			if side < 0.0: Plot.add_arc_quad(barrel, p, q, r, s)
			else: Plot.add_arc_quad(barrel, q, p, s, r)
		var left := -size.x * 0.5
		var right := -left
		var ya := a.y - 1.63 + 1.34 * sqrt(maxf(0.0, 1.0 - (a.z / abutment) ** 2))
		var yb := b.y - 1.63 + 1.34 * sqrt(maxf(0.0, 1.0 - (b.z / abutment) ** 2))
		Plot.add_arc_quad(barrel, Vector3(left, ya, a.z), Vector3(right, ya, a.z),
			Vector3(right, yb, b.z), Vector3(left, yb, b.z))
	barrel.generate_normals()
	var visual := MeshInstance3D.new()
	visual.name = "КладкаАрки"
	visual.mesh = barrel.commit()
	arch.add_child(visual)


func _map_paving(surface: MeshInstance3D, canal: Path3D, across_canal := false) -> void:
	if not surface.mesh is ArrayMesh or canal.curve == null or canal.curve.point_count < 2: return
	var previous: Dictionary = _mapped.get(surface, {})
	var profile := {} if across_canal else _bank_paving_profile()
	var pose := canal.global_transform.affine_inverse() * surface.global_transform
	var frame := _bridge_paving_frame(surface, canal) if across_canal else Transform3D.IDENTITY
	var key: Array = [frame, pose] if across_canal else [profile.key, pose]
	var was_mapped: bool = surface.mesh == previous.get("mesh")
	if was_mapped and key == previous.get("key"):
		surface.material_override = _paving
		return
	var source := surface.mesh.get_meta(RoadFinish.BANK_PAVING_SOURCE, surface.mesh) as Mesh
	if was_mapped: source = previous.source
	var mapped := surface.mesh as ArrayMesh
	if across_canal or mapped.get_meta(PAVING_KEY, []) != key:
		mapped = _map_bridge_paving(source, pose, frame) if across_canal else PavingField.map_mesh(source, pose, profile, _paving)
		if mapped == null: return
		if not across_canal:
			mapped.set_meta(RoadFinish.BANK_PAVING_SOURCE, source)
			mapped.set_meta(PAVING_KEY, key)
		surface.mesh = mapped
	_mapped[surface] = {"source": source, "mesh": mapped, "key": key}
	surface.material_override = _paving


func _map_bridge_paving(source: Mesh, pose: Transform3D, frame: Transform3D) -> ArrayMesh:
	var mapped := ArrayMesh.new()
	for i in source.get_surface_count():
		var arrays := source.surface_get_arrays(i)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv := PackedVector2Array()
		for vertex in vertices:
			var offset := pose * vertex - frame.origin
			uv.append(Vector2(offset.dot(-frame.basis.z), offset.dot(frame.basis.x)))
		arrays[Mesh.ARRAY_TEX_UV] = uv
		mapped.add_surface_from_arrays(source.surface_get_primitive_type(i), arrays)
	return mapped


func map_road_paving(road: MeshInstance3D, source: Mesh, material: StandardMaterial3D) -> void:
	var canal := get_parent() as Path3D
	if canal.curve == null or canal.curve.point_count < 2: return
	var profile := _bank_paving_profile()
	var pose := canal.global_transform.affine_inverse() * road.global_transform
	var key := [profile.key, pose]
	if road.mesh.get_meta(PAVING_KEY, []) == key: return
	var paving := material.duplicate() as StandardMaterial3D
	paving.uv1_triplanar = false
	paving.uv1_world_triplanar = false
	var mapped := PavingField.map_mesh(source, pose, profile, paving)
	if mapped == null: return
	mapped.set_meta(RoadFinish.BANK_PAVING_SOURCE, source)
	mapped.set_meta(PAVING_KEY, key)
	road.mesh = mapped


func _bank_paving_profile() -> Dictionary:
	var canal := get_parent() as Path3D
	var axis := canal.curve
	var guide := _paving_guide()
	var cuts := _paving_cuts(guide)
	var key := [PAVING_REVISION, axis.get_baked_points(), guide.get("points_m"), guide.get("corner_radii_m"),
		canal.global_transform, cuts]
	if key == _paving_profile.get("key", []): return _paving_profile
	var seams := _paving_frames(axis, guide, cuts)
	var stations := PackedFloat32Array()
	for seam in seams: stations.append(axis.get_closest_offset(seam.origin))
	var sections: Array[Dictionary] = []
	var points: PackedVector2Array = guide.get("points_m", PackedVector2Array())
	if points.size() >= 2:
		var radii := RoadMath.road_radii(guide)
		var map := canal.get_parent().get_parent()
		var origin: Vector2 = map.get_meta(&"_ember_construction_origin", Vector2.ZERO)
		for i in points.size():
			points[i] = RoadFinish._xz(canal.to_local(Vector3(points[i].x + origin.x, canal.global_position.y, points[i].y + origin.y)))
		var limits := cuts.duplicate()
		limits.append(points.size() - 1)
		var start := 0
		for i in limits:
			var path := RoadMath.road_curve({"points_m": points.slice(start, i + 1), "corner_radii_m": radii.slice(start, i + 1)})
			sections.append(PavingField.section(path))
			start = i
	if sections.size() != seams.size() + 1:
		sections.clear()
		var limits := PackedFloat32Array([0.0])
		limits.append_array(stations)
		limits.append(axis.get_baked_length())
		for i in range(1, limits.size()):
			var path := Curve2D.new()
			var first := limits[i - 1]
			var last := limits[i]
			var span := last - first
			var start_trim := minf(2.0, span * 0.15) if i > 1 else 0.0
			var end_trim := minf(2.0, span * 0.15) if i < limits.size() - 1 else 0.0
			var count := maxi(1, ceili(span - start_trim - end_trim))
			for j in count + 1:
				var at := lerpf(first + start_trim, last - end_trim, float(j) / count)
				path.add_point(RoadFinish._xz(axis.sample_baked(at)))
			sections.append(PavingField.section(path))
	_paving_profile = {"key": key, "axis": axis, "seams": seams, "stations": stations, "sections": sections}
	return _paving_profile


func _bridge_paving_frame(surface: MeshInstance3D, canal: Path3D) -> Transform3D:
	var center := canal.to_local(surface.to_global(surface.get_aabb().get_center()))
	center.y = 0.0
	return canal.curve.sample_baked_with_rotation(canal.curve.get_closest_offset(center))


func _paving_guide() -> Dictionary:
	var canal := get_parent() as Path3D
	var plan: Resource = Plan.read(canal.get_parent().get_parent())
	var guide_id: String = canal.get_meta(&"ember_bank_guide_road", "")
	var index: int = plan.index_of(guide_id) if plan != null else -1
	return plan.regions[index].get("bank_guide", {}) if index >= 0 else {}


func _paving_cuts(guide: Dictionary) -> PackedInt32Array:
	var cuts := PackedInt32Array()
	var points: PackedVector2Array = guide.get("points_m", PackedVector2Array())
	if points.size() < 3: return cuts
	var canal := get_parent() as Path3D
	var plan: Resource = Plan.read(canal.get_parent().get_parent())
	var roads: Array[Dictionary] = []
	for id in bank_road_ids:
		var index: int = plan.index_of(id)
		if index >= 0: roads.append(plan.regions[index])
	var radii := RoadMath.road_radii(guide)
	var gaps: PackedFloat32Array = guide.get("gap_profile_m", PackedFloat32Array())
	var default_gap: float = guide.get("gap_m", 0.0)
	for i in range(1, points.size() - 1):
		if RoadFinish.paving_turn(points[i - 1], points[i], points[i + 1]):
			cuts.append(i)
			continue
		if roads.is_empty() or default_gap <= 0.0: continue
		var gap := gaps[i] if i < gaps.size() and gaps[i] > 0.0 else default_gap
		var width := 0.0
		for road in roads: width = maxf(width, RoadMath.road_point_width(road, i))
		var angle := points[i - 1].direction_to(points[i]).angle_to(points[i].direction_to(points[i + 1]))
		if PavingField.needs_scale_joint(angle, radii[i], gap * 0.5 + width): cuts.append(i)
	return cuts


func _paving_frames(curve: Curve3D, guide: Dictionary, cuts: PackedInt32Array) -> Array[Transform3D]:
	var frames: Array[Transform3D] = []
	var points: PackedVector2Array = guide.get("points_m", PackedVector2Array())
	if points.size() >= 2:
		var canal := get_parent() as Path3D
		var map := canal.get_parent().get_parent()
		var origin: Vector2 = map.get_meta(&"_ember_construction_origin", Vector2.ZERO)
		for i in cuts:
			var at := points[i] + origin
			var local := canal.to_local(Vector3(at.x, canal.global_position.y, at.y))
			var station := curve.get_closest_offset(local)
			frames.append(curve.sample_baked_with_rotation(station))
		return frames
	var span := 4.0
	var length := curve.get_baked_length()
	var threshold := RoadFinish.SEAM_TURN
	var best_station := 0.0
	var best_angle := threshold
	var station := span
	while station <= length - span:
		var a := curve.sample_baked(station - span)
		var b := curve.sample_baked(station)
		var c := curve.sample_baked(station + span)
		var angle := absf(RoadFinish._xz(b - a).angle_to(RoadFinish._xz(c - b)))
		if angle > best_angle:
			best_angle = angle
			best_station = station
		elif angle < threshold and best_station > 0.0:
			frames.append(curve.sample_baked_with_rotation(best_station))
			best_station = 0.0
			best_angle = threshold
		station += 0.5
	if best_station > 0.0: frames.append(curve.sample_baked_with_rotation(best_station))
	return frames


func promenade_seams(streets: Array) -> void:
	var surface := get_node_or_null("КаменнаяКладка/Променад") as MeshInstance3D
	var canal := get_parent() as Path3D
	if not street_paving or bank_style != 1 or surface == null or canal.curve == null: return
	_map_paving(surface, canal)
	var coping := get_node_or_null("КаменнаяКладка/КаменныйБорт") as MeshInstance3D
	if coping != null: _finish_coping(coping)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var count := 0
	for frame: Transform3D in _bank_paving_profile().seams:
		var section := canal.global_transform * frame
		var paving := _seam_faces(surface, section)
		for street: Dictionary in streets:
			var road := street.node as MeshInstance3D
			var faces := _seam_faces(road, section)
			var span := _seam_span(faces)
			if span.y - span.x < 0.1: continue
			var side := signf((span.x + span.y) * 0.5)
			var inner := span.y if side < 0.0 else span.x
			var outer := span.x if side < 0.0 else span.y
			var join := _paving_span(paving, inner)
			if join.y - join.x < 0.1: continue
			var start := (join.x if side > 0.0 else join.y) + side * 0.02
			var finish := outer - side * maxf(0.02, float(street.curb.get("width", 0.0)) - 0.03)
			count += _lay_bank_seam(tool, surface.global_transform.affine_inverse() * section,
				paving + faces, start, finish)
	RoadFinish._add_finish(surface, &"ШвыПоворотов", RoadFinish._finish_setts(tool, count))


# Clip the candidate triangles to the narrow band around the separator.
func _seam_faces(surface: MeshInstance3D, section: Transform3D) -> PackedVector3Array:
	var pose := section.affine_inverse() * surface.global_transform
	var source := surface.mesh.get_faces()
	var result := PackedVector3Array()
	for i in range(0, source.size(), 3):
		var a := pose * source[i]
		var b := pose * source[i + 1]
		var c := pose * source[i + 2]
		if minf(a.z, minf(b.z, c.z)) > 0.12 or maxf(a.z, maxf(b.z, c.z)) < -0.12: continue
		result.append_array(PackedVector3Array([a, b, c]))
	return result


func _seam_intervals(faces: PackedVector3Array) -> Array[Vector2]:
	var intervals: Array[Vector2] = []
	for i in range(0, faces.size(), 3):
		var left := INF
		var right := -INF
		for j in 3:
			var a := faces[i + j]
			var b := faces[i + (j + 1) % 3]
			if absf(a.z) < 0.0001:
				left = minf(left, a.x)
				right = maxf(right, a.x)
			if a.z * b.z >= 0.0: continue
			var x := lerpf(a.x, b.x, a.z / (a.z - b.z))
			left = minf(left, x)
			right = maxf(right, x)
		if right - left > 0.0001: intervals.append(Vector2(left, right))
	intervals.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
	var merged: Array[Vector2] = []
	for span in intervals:
		if merged.is_empty() or span.x > merged[-1].y + 0.04:
			merged.append(span)
		else:
			merged[-1].y = maxf(merged[-1].y, span.y)
	return merged


func _seam_span(faces: PackedVector3Array) -> Vector2:
	var intervals := _seam_intervals(faces)
	return intervals[0] if intervals.size() == 1 else Vector2.ZERO


func _paving_span(faces: PackedVector3Array, street_edge: float) -> Vector2:
	for interval in _seam_intervals(faces):
		if street_edge >= interval.x - 0.05 and street_edge <= interval.y + 0.05:
			return interval
	return Vector2.ZERO


func _lay_bank_seam(tool: SurfaceTool, pose: Transform3D, faces: PackedVector3Array, start: float, finish: float) -> int:
	var blocks := maxi(1, roundi(absf(finish - start) / RoadFinish.SETT_LENGTH))
	var colors: Array = RoadFinish.CURB_PROFILES.granite.colors
	var count := 0
	for i in blocks:
		var first := lerpf(start, finish, (float(i) + 0.025) / blocks)
		var last := lerpf(start, finish, (float(i) + 0.975) / blocks)
		var corners := PackedVector3Array()
		for point in [Vector2(first, -0.093), Vector2(last, -0.093), Vector2(last, 0.093), Vector2(first, 0.093)]:
			var height := _seam_height(faces, point)
			if not is_finite(height): break
			corners.append(pose * Vector3(point.x, height, point.y))
		if corners.size() != 4: continue
		RoadFinish._block(tool, corners, (colors[i % colors.size()] as Color).lightened(0.08), 0.025)
		count += 1
	return count


func _seam_height(faces: PackedVector3Array, point: Vector2) -> float:
	var height := -INF
	var ray := Vector3(point.x, 10.0, point.y)
	for i in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(ray, Vector3.DOWN, faces[i], faces[i + 1], faces[i + 2])
		if hit is Vector3: height = maxf(height, hit.y)
	return height


func end_at(world: Vector3, pose := Transform3D.IDENTITY) -> int:
	var canal := get_parent() as Path3D
	if canal == null or canal.curve == null: return 0
	var length := canal.curve.get_baked_length()
	if length < INSIDE_M * 2.0: return 0
	var offset := canal.curve.get_closest_offset(_canal_pose(canal, pose).affine_inverse() * world)
	if offset <= END_PICK_M: return START
	if offset >= length - END_PICK_M: return FINISH
	return 0


func opening_for_river(world: Vector3, outline: PackedVector2Array, pose := Transform3D.IDENTITY) -> int:
	var end := end_at(world, pose)
	if (open_ends & end) == 0: return 0
	var to_frame := _end_frame(end, pose).affine_inverse()
	var half := opening_width_m * 0.5
	var crossed := false
	var outside := false
	for index in outline.size():
		var current := outline[index]
		var next := outline[(index + 1) % outline.size()]
		var a := to_frame * Vector3(current.x, world.y, current.y)
		var b := to_frame * Vector3(next.x, world.y, next.y)
		outside = outside or a.z < -0.25
		if a.z >= -0.25 and a.z <= INSIDE_M and absf(a.x) > half + 0.001: return 0
		if is_equal_approx(a.z, b.z): continue
		for limit in [-0.25, INSIDE_M]:
			var fraction := (float(limit) - a.z) / (b.z - a.z)
			if fraction < 0.0 or fraction > 1.0: continue
			if absf(lerpf(a.x, b.x, fraction)) > half + 0.001: return 0
			if limit < 0.0: crossed = true
	return end if crossed and outside else 0


func _canal_pose(canal: Path3D, draft: Transform3D) -> Transform3D:
	return canal.global_transform if canal.is_inside_tree() else draft * canal.transform


func _end_frame(end: int, pose := Transform3D.IDENTITY) -> Transform3D:
	var canal := get_parent() as Path3D
	var frame := _canal_pose(canal, pose)
	var length := canal.curve.get_baked_length()
	var point := frame * canal.curve.sample_baked(0.0 if end == START else length)
	var next := frame * canal.curve.sample_baked(0.75 if end == START else length - 0.75)
	var inward := next - point
	inward.y = 0.0
	inward = inward.normalized()
	return Transform3D(Basis(Vector3.UP.cross(inward), Vector3.UP, inward), point)


func _linked_ends() -> int:
	var canal := get_parent()
	var props := canal.get_parent()
	var plan: Resource = Plan.read(props.get_parent())
	if plan == null: return 0
	var id := "@/" + str(props.get_path_to(canal))
	var mask := 0
	for region: Dictionary in plan.regions:
		var link: Dictionary = region.get("river_join", {})
		if link.get("host", "") == id: mask |= int(link.get("quay_end", 0))
		var source: Dictionary = region.get("native_water", {})
		if source.get("source_host", "") == id: mask |= int(source.get("source_quay_end", 0))
	return mask


func _opening_boxes(ends: int, width: float) -> Array[Dictionary]:
	var openings: Array[Dictionary] = []
	for end in [START, FINISH]:
		if (ends & end) != 0:
			openings.append({"frame": _end_frame(end),
				"bounds": Rect2(-width * 0.5, -OUTSIDE_M, width, INSIDE_M + OUTSIDE_M)})
	return openings


func prepare_open_ends(ends: int) -> bool:
	if ends == 0: return true
	if not _rebuild_quay(ends, _opening_width_m): return false
	_open_ends = ends
	return true


func _rebuild_quay(ends: int, width: float) -> bool:
	var stone := get_node_or_null("КаменнаяКладка") as Node3D
	var canal := get_parent() as Path3D
	if stone == null or canal == null or canal.curve == null or canal.curve.get_baked_length() < INSIDE_M * 2.0:
		push_warning("У этого канала нет подходящей каменной кладки или линии торцов.")
		return false
	var openings := _opening_boxes(ends, width)
	var originals := closed_quay_meshes.duplicate()
	var replacements: Array[Dictionary] = []
	for child in stone.get_children():
		var surface := child as MeshInstance3D
		if surface == null or surface.mesh == null: continue
		var original: Mesh = originals.get(surface.name, surface.mesh)
		# Generated canals have a horizontal submerged floor, below the passage.
		var underwater_floor := surface.name == &"ПодводныйЦоколь" and canal.has_meta(&"_ember_watercourse_cut")
		var pose := surface.global_transform if surface.is_inside_tree() else canal.transform * transform * stone.transform * surface.transform
		var mesh: Mesh = original if openings.is_empty() or underwater_floor else CutGeometry.cut(original, pose, openings)
		if mesh == null:
			push_warning("Не удалось вырезать проём в каменной кладке.")
			return false
		originals[surface.name] = original
		var collision: CollisionShape3D
		for body in surface.get_children():
			if not body is StaticBody3D: continue
			for node in body.get_children():
				if node is CollisionShape3D: collision = node
		replacements.append({"surface": surface, "mesh": mesh, "collision": collision,
			"shape": mesh.create_trimesh_shape() if collision != null else null})
	if replacements.is_empty(): return false
	for replacement in replacements:
		replacement.surface.mesh = replacement.mesh
		if replacement.collision != null: replacement.collision.shape = replacement.shape
	closed_quay_meshes = originals
	if street_paving and is_inside_tree(): _refresh_style()
	return true
