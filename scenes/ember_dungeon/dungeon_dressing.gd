extends RefCounted
## Appearance derived from the completed floor. Every added node is visual.

const Floor := preload("res://scenes/ember_dungeon/dungeon_floor.gd")
const CameraOcclusion := preload("res://scripts/ember_camera_occlusion.gd")
const FLAGSTONE := preload("res://content/building_materials/paving_flagstones.svg")
const PAINTED := preload("res://content/building_materials/dungeon_painted_limestone.png")
const ASHLAR := preload("res://content/building_materials/dressed_limestone.svg")
const RIVEN := preload("res://content/building_materials/light_ashlar.svg")
const TIMBER := preload("res://content/building_materials/cartoon_timber.svg")
const MOSS := preload("res://content/terrain_materials/textures/moss_albedo.res")
const LANTERN := preload("res://prefabs/construction_parts/amber_wall_lantern.tscn")
const BARREL := preload("res://content/mesh_models/street_barrel/source.glb")
const SHRUB := preload("res://content/mesh_models/stylized_berry_bush/source.glb")
const STATUE := preload("res://prefabs/voxels/meshes/vox_fan_statue.res")
const WATER := preload("res://shaders/ember_voxel_surface_water.gdshader")
const DEPTH := preload("res://scenes/ember_dungeon/dungeon_depth.gdshader")
const FLAME := preload("res://scenes/ember_dungeon/dungeon_lantern.gdshader")

const PROFILES := [
	{"title": "Заброшенные руины", "floor": "#a7adb3", "wall": "#afb3b1", "trim": "#bfb8a4",
		"base": "#69685f", "ambient": "#c5cede", "sun": "#f8e6cb", "lamp": "#ffbb70",
		"ink": "#9f815c", "deep": "#333d46", "effect": "#e8c99a", "moss": "#87985e", "direction": -34.0},
	{"title": "Затопленные галереи", "floor": "#849a9b", "wall": "#85a4aa", "trim": "#a5c1bd",
		"base": "#516b71", "ambient": "#acd0dd", "sun": "#d2ecf6", "lamp": "#82e9de",
		"ink": "#55a5ac", "deep": "#293c53", "effect": "#a3f4ed", "moss": "#587e67", "direction": 38.0},
	{"title": "Древнее святилище", "floor": "#9793ac", "wall": "#a5a0ba", "trim": "#bfb3af",
		"base": "#5e5678", "ambient": "#c9c4ed", "sun": "#f0d7d1", "lamp": "#c1a8ff",
		"ink": "#d29861", "deep": "#302d4a", "effect": "#ddd0ff", "moss": "#655c85", "direction": -42.0},
]

var style: int
var profile: Dictionary
var floor_material: StandardMaterial3D
var wall_material: StandardMaterial3D
var trim_material: StandardMaterial3D
var base_material: StandardMaterial3D
var gate_material: StandardMaterial3D
var inlay_material: StandardMaterial3D
var marker_material: StandardMaterial3D
var moss_material: StandardMaterial3D
var crystal_material: StandardMaterial3D
var _water: ShaderMaterial
var _warm_glass: ShaderMaterial
var _instances := {}
var _meshes := {}


func _init(floor_number: int, floor_count: int) -> void:
	style = mini(2, floor_number - 1) if floor_count <= 3 else mini(2, int(3.0 * (floor_number - 1) / floor_count))
	profile = PROFILES[style]
	floor_material = _material(profile.floor, PAINTED if style == 0 else FLAGSTONE, 3.25, 0.88 if style != 1 else 0.68)
	wall_material = _material(profile.wall, PAINTED if style == 0 else ASHLAR, 2.05, 0.91 if style != 1 else 0.62)
	trim_material = _material(profile.trim, RIVEN, 3.2)
	base_material = _material(profile.base, RIVEN, 2.7)
	gate_material = _material("#a97c4c", TIMBER, 2.0) if style == 0 else _material(profile.base, ASHLAR, 2.1, 0.56)
	inlay_material = _material(profile.ink, null, 1.0, 0.78)
	marker_material = _material(profile.lamp)
	marker_material.emission_enabled = true
	marker_material.emission = Color(profile.lamp)
	marker_material.emission_energy_multiplier = 0.19
	moss_material = _material(profile.moss, MOSS, 1.6)
	crystal_material = _material(profile.lamp, null, 1.0, 0.32)
	crystal_material.emission_enabled = true
	crystal_material.emission = Color(profile.effect)
	crystal_material.emission_energy_multiplier = 0.22
	_warm_glass = ShaderMaterial.new()
	_warm_glass.shader = FLAME
	_warm_glass.set_shader_parameter("glow_tint", Color("#ffbe75"))


func light(environment_node: WorldEnvironment, sun: DirectionalLight3D) -> void:
	var environment := environment_node.environment.duplicate() as Environment
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(profile.deep)
	environment.ambient_light_color = Color(profile.ambient)
	environment.ambient_light_energy = 0.84
	environment.ssao_intensity = 0.86
	environment.fog_enabled = true
	environment.fog_light_color = Color(profile.deep).lightened(0.14)
	environment.fog_density = 0.012 if style == 1 else 0.008
	environment.fog_sky_affect = 0.0
	environment_node.environment = environment
	sun.rotation_degrees = Vector3(-48.0 if style == 0 else -59.0, float(profile.direction), 0.0)
	sun.light_color = Color(profile.sun)
	sun.light_energy = 0.81


func build(parent: Node3D, walls: StaticBody3D, plan: Dictionary, run_seed: int, floor_number: int) -> void:
	var decoration := Node3D.new()
	decoration.name = "DungeonDressing"
	parent.add_child(decoration)
	_backdrop(decoration, plan.rooms)
	for child in walls.get_children():
		if not child is MeshInstance3D or not child.mesh is BoxMesh:
			continue
		var span: Vector3 = child.mesh.size
		var top: float = child.position.y + span.y * 0.5
		var center: Vector3 = child.position
		_add("WallCoping", trim_material, Vector3(center.x, top - 0.045, center.z), Vector3(span.x, 0.11, 1.005))
		_add("WallFoot", base_material, Vector3(center.x, 0.115, center.z), Vector3(span.x, 0.23, 1.002))
		_add("Bedrock", base_material, Vector3(center.x, -0.75, center.z), Vector3(span.x, 1.48, 0.98))

	for passage: Dictionary in plan.passages:
		var edge: Vector2i = passage.edge
		if plan.rooms[edge.y].role == "secret":
			continue
		_threshold(decoration, plan.floor, passage, edge.y == int(plan.exit))

	var ornate := Node3D.new()
	ornate.name = "HighOrnaments"
	ornate.add_to_group("ember_battle_redundant_labels")
	decoration.add_child(ornate)
	for index in plan.rooms.size():
		var room: Dictionary = plan.rooms[index]
		if room.role == "secret":
			continue
		var random := RandomNumberGenerator.new()
		random.seed = Floor.seed_for(run_seed, floor_number, "dressing", index)
		_dress_room(decoration, ornate, plan.floor, room, random, index in plan.required and style == 2 and index == plan.required.back())
	_flush(decoration)
	_instances.clear()
	_meshes.clear()


func cover(host: Node3D) -> void:
	for body in host.get_children():
		if not body is StaticBody3D or not String(body.name).contains("Cover"):
			continue
		for visual in body.get_children():
			if not visual is MeshInstance3D or not visual.mesh is BoxMesh:
				continue
			visual.material_override = wall_material
			var bounds: Vector3 = visual.mesh.size
			var cap := BoxMesh.new()
			cap.size = Vector3(bounds.x * 0.96, 0.10, bounds.z * 0.96)
			var top := MeshInstance3D.new()
			top.position = Vector3.UP * (bounds.y * 0.5 - 0.04)
			top.mesh = cap
			top.material_override = trim_material
			visual.add_child(top)


func stations(props: Node3D) -> void:
	for child in props.get_children():
		if not String(child.name).begins_with("Cache_"):
			continue
		for visual in child.get_node("CacheWalls").get_children():
			if visual is MeshInstance3D:
				visual.material_override = wall_material
		for bar in child.get_node("Grate").get_children():
			if bar is MeshInstance3D:
				bar.material_override = base_material
		var pressure := child.get_node_or_null("WeightPlate/Visual") as MeshInstance3D
		if pressure != null:
			pressure.material_override = marker_material


func ring(marker: MeshInstance3D, size: float) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = size * 0.89
	mesh.outer_radius = size
	mesh.rings = 32
	mesh.ring_segments = 6
	marker.mesh = mesh
	marker.material_override = inlay_material


func water_material() -> ShaderMaterial:
	if _water != null:
		return _water
	var material := ShaderMaterial.new()
	material.shader = WATER
	material.set_shader_parameter("coordinate_scale", 1.0)
	material.set_shader_parameter("water_tint", Color("#428b9c"))
	material.set_shader_parameter("water_light_tone", Color("#83d1cc"))
	material.set_shader_parameter("water_deep_tone", Color("#397581"))
	material.set_shader_parameter("sky_reflection_color", Color("#adcce8"))
	material.set_shader_parameter("shallow_opacity", 0.60)
	material.set_shader_parameter("deep_opacity", 0.72)
	material.set_shader_parameter("flow_network_strength", 0.24)
	material.set_shader_parameter("ripple_alpha", 0.20)
	material.set_shader_parameter("reflection_pixel_strength", 0.12)
	material.set_shader_parameter("wave_strength", 0.07)
	_water = material
	return material


func _backdrop(parent: Node3D, rooms: Array) -> void:
	var bounds: Rect2i = rooms[0].bounds
	for room: Dictionary in rooms:
		bounds = bounds.merge(room.bounds)
	var center := Vector2(bounds.get_center())
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(bounds.size) + Vector2(230.0, 230.0)
	var material := ShaderMaterial.new()
	material.shader = DEPTH
	material.set_shader_parameter("shadow_tone", Color(profile.deep).darkened(0.52))
	material.set_shader_parameter("mist_tone", Color(profile.deep).lightened(0.19))
	var visual := MeshInstance3D.new()
	visual.name = "DepthBackdrop"
	visual.position = Vector3(center.x, -2.25, center.y)
	visual.mesh = mesh
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(visual)


func _dress_room(parent: Node3D, tall: Node3D, floor_cells: Dictionary, room: Dictionary, random: RandomNumberGenerator, finale: bool) -> void:
	var walls := _room_edges(floor_cells, room.bounds)
	if walls.is_empty():
		return
	var lamp_index := random.randi_range(0, walls.size() - 1)
	var anchor: Dictionary = walls[lamp_index]
	var base: Vector3 = _point(anchor.cell) - anchor.outward * 0.38
	var safe: bool = room.role in ["entry", "rest", "cache", "puzzle"]
	var lamp_color := Color("#ffc183") if safe else Color(profile.lamp)
	var lantern := LANTERN.instantiate() as Node3D
	lantern.rotation.y = atan2(-anchor.outward.x, -anchor.outward.z)
	lantern.position = base + Vector3.UP * 1.10
	lantern.scale = Vector3.ONE * 1.35
	var local_light := lantern.get_node("Light") as OmniLight3D
	local_light.light_color = lamp_color
	local_light.light_energy = 0.62 if safe else 0.58
	local_light.omni_range = 5.2
	local_light.shadow_enabled = false
	lantern.get_node("Window").material_override = _warm_glass if safe or style == 0 else marker_material
	parent.add_child(lantern)

	var top := float(room.get("wallTop", 1.08))
	for offset in [0, walls.size() / 3, walls.size() * 2 / 3]:
		var wall: Dictionary = walls[(lamp_index + int(offset)) % walls.size()]
		var spot: Vector3 = _point(wall.cell) - wall.outward * 0.12
		_pilaster(spot, trim_material)
		var scatter := Vector3(-wall.outward.z, 0, wall.outward.x)
		if style == 0:
			_lichen(spot, scatter, wall.outward, top, random)
		else:
			_minerals(spot + scatter * 0.45 + Vector3.UP * top, random, 1.0 if style == 1 else 0.80)
			if style == 1 and int(offset) == 0:
				_drain(spot, wall.outward)

	if room.role in ["entry", "rest", "cache"]:
		var barrel := BARREL.instantiate() as Node3D
		barrel.position = base + Vector3(-anchor.outward.z, 0, anchor.outward.x) * 0.58 + anchor.outward * 0.30
		barrel.position.y = float(room.get("wallTop", 1.08)) - 0.08
		barrel.rotation.y = random.randf_range(-PI, PI)
		barrel.scale = Vector3.ONE * 0.65
		parent.add_child(barrel)
	if style == 0 and room.role in ["entry", "rest"]:
		var shrub := SHRUB.instantiate() as Node3D
		shrub.position = base + anchor.outward * 0.26 + Vector3.UP * float(room.get("wallTop", 1.08))
		shrub.scale = Vector3.ONE * 0.56
		parent.add_child(shrub)
	if room.role in ["entry", "rest", "exit"]:
		_emblem(_point(room.center), 1.25 if room.role != "exit" else 1.75)
		_local_motes(parent, lantern.position + Vector3.UP * 0.16, lamp_color)
	if finale:
		_crest(tall, base + anchor.outward * 0.25, anchor.outward)
		for offset: int in [-2, 0, 2]:
			var bearing := Vector3(-anchor.outward.z, 0.0, anchor.outward.x)
			var ledge: Vector3 = base + bearing * offset + anchor.outward * 0.32
			_add("Reliquary", inlay_material, ledge + Vector3.UP * (top + 0.12), Vector3(0.60, 0.24, 0.60), PI * 0.25, "pier")
			_minerals(ledge + Vector3.UP * (top + 0.22), random, 0.88)


func _room_edges(cells: Dictionary, box: Rect2i) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for direction in Floor.DIRECTIONS:
		var tangent := Vector2i(-direction.y, direction.x)
		var length := box.size.y if direction.x != 0 else box.size.x
		for i in range(2, length - 2, 2):
			var at := box.position
			at += Vector2i(box.size.x - 1 if direction.x > 0 else 0, i) if direction.x != 0 else Vector2i(i, box.size.y - 1 if direction.y > 0 else 0)
			var wall := at + direction
			if cells.has(at) and not cells.has(wall) and not cells.has(wall + tangent) and not cells.has(wall - tangent):
				result.append({"cell": wall, "outward": Vector3(direction.x, 0, direction.y)})
	return result


func _threshold(parent: Node3D, cells: Dictionary, passage: Dictionary, exit: bool) -> void:
	var axis: Vector2i = passage.axis
	var across := Vector2i(-axis.y, axis.x)
	var yaw := 0.0 if across.x != 0 else PI * 0.5
	var door: Vector2i = passage.door
	for offset: int in [-1, 0, 1]:
		var cell := door + across * offset
		if cells.has(cell):
			_add("ThresholdInlay", inlay_material, _point(cell, 0.004), Vector3(0.98, 0.007, 0.15), yaw)
	for side: int in [-2, 2]:
		var footing := door + across * side
		if cells.has(footing):
			continue
		var near := _point(footing)
		_pilaster(near, trim_material)
		if exit:
			var beacon := Node3D.new()
			beacon.add_to_group("ember_battle_redundant_labels")
			beacon.add_to_group(CameraOcclusion.GROUP)
			beacon.position = near
			parent.add_child(beacon)
			_column_mesh(beacon, 1.65, 0.40, trim_material)


func _pilaster(at: Vector3, material: StandardMaterial3D) -> void:
	_add("Pier", material, at + Vector3.UP * 0.48, Vector3(0.58, 0.96, 0.58), 0.0, "pier")
	_add("PierFoot", base_material, at + Vector3.UP * 0.13, Vector3(0.76, 0.26, 0.76))
	_add("PierCap", material, at + Vector3.UP * 0.94, Vector3(0.72, 0.15, 0.72))


func _lichen(at: Vector3, tangent: Vector3, outward: Vector3, top: float, random: RandomNumberGenerator) -> void:
	for step in 3:
		var offset := (step - 1) * 0.31 + random.randf_range(-0.13, 0.13)
		var height := random.randf_range(0.18, 0.31)
		_add("Rubble", trim_material, at + tangent * offset + Vector3.UP * (top + height * 0.16),
			Vector3(0.43, height, 0.39), random.randf_range(-PI, PI), "stone")
	var ledge := at - outward * 0.23
	_add("Lichen", moss_material, ledge + Vector3.UP * top, Vector3(0.94, 0.14, 0.64), 0.25, "stone")
	_add("Lichen", moss_material, ledge - outward * 0.10 + Vector3.UP * (top - 0.18), Vector3(0.53, 0.36, 0.22), 0.0, "stone")
	for step: int in [0, 1, 2]:
		var trail := ledge + tangent * float(step - 1) * 0.14 - outward * 0.12
		_add("Roots", gate_material, trail + Vector3.UP * (top - float(step) * 0.17),
			Vector3(0.10, 0.34, 0.12), random.randf_range(-PI, PI), "stone")


func _minerals(at: Vector3, random: RandomNumberGenerator, size: float) -> void:
	var main := random.randf_range(0.36, 0.61) * size
	for index in 3:
		var height := main * (1.0 if index == 1 else 0.62)
		var offset := (index - 1) * 0.17
		_add("Minerals", crystal_material, at + Vector3(offset, height * 0.5, offset * 0.5),
			Vector3(0.20 * size, height, 0.20 * size), random.randf_range(-PI, PI), "crystal")


func _drain(at: Vector3, outward: Vector3) -> void:
	var yaw := atan2(outward.x, outward.z)
	var tangent := Vector3(-outward.z, 0, outward.x)
	var frame := at - outward * 0.34 + Vector3.UP * 0.36 - tangent * 0.63
	_add("DrainRecess", base_material, frame, Vector3(0.58, 0.56, 0.11), yaw)
	for slot: int in [-1, 0, 1]:
		_add("DrainGrate", trim_material, frame + tangent * float(slot) * 0.14 - outward * 0.05, Vector3(0.04, 0.49, 0.04), yaw)


func _emblem(at: Vector3, radius: float) -> void:
	for index in 8:
		var angle := index * TAU / 8.0
		var direction := Vector3(sin(angle), 0, cos(angle))
		_add("InlaidRosette", inlay_material, at + direction * radius * 0.72 + Vector3.UP * 0.005,
			Vector3(0.075, 0.007, radius * 0.40), angle)
	_add("InlaidRosette", inlay_material, at + Vector3.UP * 0.005, Vector3(0.40, 0.007, 0.40), PI * 0.25)


func _crest(parent: Node3D, at: Vector3, outward: Vector3) -> void:
	var crest := Node3D.new()
	crest.add_to_group(CameraOcclusion.GROUP)
	crest.position = at
	crest.rotation.y = atan2(-outward.x, -outward.z)
	parent.add_child(crest)
	var relief := MeshInstance3D.new()
	var stone := BoxMesh.new()
	stone.size = Vector3(1.63, 1.94, 0.18)
	relief.mesh = stone
	relief.material_override = base_material
	relief.position = Vector3(0, 1.93, -0.07)
	crest.add_child(relief)
	for side in [-1.10, 1.10]:
		var post := Node3D.new()
		post.position.x = side
		crest.add_child(post)
		_column_mesh(post, 2.55, 0.46, trim_material)
		var guardian := MeshInstance3D.new()
		guardian.mesh = STATUE
		guardian.material_override = trim_material
		var bounds := guardian.get_aabb()
		var scale_factor := 0.90 / maxf(0.01, bounds.size.y)
		guardian.scale = Vector3.ONE * scale_factor
		var center := bounds.get_center()
		guardian.position = Vector3(signf(side) * 1.58, 1.15, 0.07) - Vector3(center.x, bounds.position.y, center.z) * scale_factor
		crest.add_child(guardian)
	for index in range(9):
		var angle := PI * index / 8.0
		var block := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.45, 0.39, 0.53)
		block.mesh = mesh
		block.material_override = inlay_material if index == 4 else trim_material
		block.position = Vector3(cos(angle) * 1.10, 2.18 + sin(angle) * 1.10, 0)
		block.rotation.z = angle + PI * 0.5
		crest.add_child(block)


func _column_mesh(parent: Node3D, height: float, width: float, material: StandardMaterial3D) -> void:
	var column := CylinderMesh.new()
	column.top_radius = width * 0.82
	column.bottom_radius = width
	column.height = height
	column.radial_segments = 8
	column.rings = 1
	var visual := MeshInstance3D.new()
	visual.mesh = column
	visual.position.y = height * 0.5
	visual.material_override = material
	parent.add_child(visual)


func _local_motes(parent: Node3D, at: Vector3, color: Color) -> void:
	var motes := GPUParticles3D.new()
	motes.position = at
	motes.amount = 5
	motes.lifetime = 3.2
	motes.fixed_fps = 15
	motes.visibility_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2.8, 2))
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(0.44, 0.09, 0.25)
	motion.direction = Vector3.UP if style != 1 else Vector3.DOWN
	motion.gravity = Vector3.ZERO
	motion.spread = 27.0
	motion.initial_velocity_min = 0.06
	motion.initial_velocity_max = 0.20
	motion.scale_min = 0.50
	motion.scale_max = 1.15
	var tint := _material(color.darkened(0.17))
	tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var point := SphereMesh.new()
	point.radius = 0.018
	point.height = 0.036
	point.radial_segments = 5
	point.rings = 2
	point.material = tint
	motes.process_material = motion
	motes.draw_pass_1 = point
	parent.add_child(motes)


func _add(name: String, material: StandardMaterial3D, at: Vector3, size: Vector3, yaw := 0.0, shape := "block") -> void:
	var batch: Array = _instances.get_or_add(name, [material, shape, []])
	batch[2].append(Transform3D(Basis(Vector3.UP, yaw).scaled_local(size), at))


func _flush(parent: Node3D) -> void:
	for name: String in _instances:
		var batch: Array = _instances[name]
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.mesh = _mesh(batch[1])
		mesh.instance_count = batch[2].size()
		for index in mesh.instance_count:
			mesh.set_instance_transform(index, batch[2][index])
		var draw := MultiMeshInstance3D.new()
		draw.name = name
		draw.multimesh = mesh
		draw.material_override = batch[0]
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(draw)


func _mesh(shape: String) -> PrimitiveMesh:
	if _meshes.has(shape):
		return _meshes[shape]
	var mesh: PrimitiveMesh
	match shape:
		"pier", "crystal":
			var pillar := CylinderMesh.new()
			pillar.top_radius = 0.10 if shape == "crystal" else 0.44
			pillar.bottom_radius = 0.5
			pillar.radial_segments = 5 if shape == "crystal" else 8
			pillar.rings = 1
			pillar.height = 1.0
			mesh = pillar
		"stone":
			var stone := SphereMesh.new()
			stone.radial_segments = 7
			stone.rings = 3
			mesh = stone
		_:
			mesh = BoxMesh.new()
	_meshes[shape] = mesh
	return mesh


func _point(cell: Vector2i, y := 0.0) -> Vector3:
	return Vector3(cell.x + 0.5, y, cell.y + 0.5)


func _material(color: Variant, texture: Texture2D = null, repeat_m := 1.0, roughness := 0.91) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color)
	material.roughness = roughness
	if texture != null:
		material.albedo_texture = texture
		material.uv1_triplanar = true
		material.uv1_world_triplanar = true
		material.uv1_triplanar_sharpness = 8.0
		material.uv1_scale = Vector3.ONE / repeat_m
	return material
