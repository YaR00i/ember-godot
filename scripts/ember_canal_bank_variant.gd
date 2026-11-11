@tool
extends Node3D

const CutGeometry = preload("res://scripts/ember_canal_cut_geometry.gd")
const Plan = preload("res://scripts/ember_terrain_plan_resource.gd")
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

@export_storage var stone_surfaces: Array[NodePath] = []
@export_storage var street_surfaces: Array[NodePath] = []
@export_storage var closed_quay_meshes: Dictionary = {}

var _open_ends := 0
var _opening_width_m := 4.0

@export_flags("Начало", "Конец") var open_ends: int:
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
	_apply_style()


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


func end_at(world: Vector3) -> int:
	var canal := get_parent() as Path3D
	if canal == null or canal.curve == null: return 0
	var length := canal.curve.get_baked_length()
	if length < INSIDE_M * 2.0: return 0
	var offset := canal.curve.get_closest_offset(canal.to_local(world))
	if offset <= END_PICK_M: return START
	if offset >= length - END_PICK_M: return FINISH
	return 0


func opening_for_river(world: Vector3, outline: PackedVector2Array) -> int:
	var end := end_at(world)
	if (open_ends & end) == 0: return 0
	var to_frame := _end_frame(end).affine_inverse()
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


func _end_frame(end: int) -> Transform3D:
	var canal := get_parent() as Path3D
	var length := canal.curve.get_baked_length()
	var point := canal.to_global(canal.curve.sample_baked(0.0 if end == START else length))
	var next := canal.to_global(canal.curve.sample_baked(0.75 if end == START else length - 0.75))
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
	return mask


func _rebuild_quay(ends: int, width: float) -> bool:
	var stone := get_node_or_null("КаменнаяКладка") as Node3D
	var canal := get_parent() as Path3D
	if stone == null or canal == null or canal.curve == null or canal.curve.get_baked_length() < INSIDE_M * 2.0:
		push_warning("У этого канала нет подходящей каменной кладки или линии торцов.")
		return false
	var openings: Array[Dictionary] = []
	for end in [START, FINISH]:
		if (ends & end) != 0:
			openings.append({"frame": _end_frame(end),
				"bounds": Rect2(-width * 0.5, -OUTSIDE_M, width, INSIDE_M + OUTSIDE_M)})
	var originals := closed_quay_meshes.duplicate()
	var replacements: Array[Dictionary] = []
	for child in stone.get_children():
		var surface := child as MeshInstance3D
		if surface == null or surface.mesh == null: continue
		var original: Mesh = originals.get(surface.name, surface.mesh)
		var mesh: Mesh = original if openings.is_empty() else CutGeometry.cut(original, surface.global_transform, openings)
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
	return true
