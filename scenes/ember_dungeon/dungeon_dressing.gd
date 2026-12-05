extends RefCounted
## Appearance derived from the completed floor. Every added node is visual.

const Floor := preload("res://scenes/ember_dungeon/dungeon_floor.gd")
const CameraOcclusion := preload("res://scripts/ember_camera_occlusion.gd")
const Enclosure := preload("res://scenes/ember_dungeon/dungeon_enclosure.gd")
const FLAGSTONE := preload("res://content/building_materials/paving_flagstones.svg")
const PAINTED := preload("res://content/building_materials/dungeon_painted_limestone.png")
const ASHLAR := preload("res://content/building_materials/dressed_limestone.svg")
const RIVEN := preload("res://content/building_materials/light_ashlar.svg")
const TIMBER := preload("res://content/building_materials/cartoon_timber.svg")
const MOSS := preload("res://content/terrain_materials/textures/moss_albedo.res")
const LANTERN := preload("res://prefabs/construction_parts/amber_wall_lantern.tscn")
const BARREL := preload("res://content/mesh_models/street_barrel/source.glb")
const SHRUB := preload("res://content/mesh_models/stylized_berry_bush/source.glb")
const BENCH := preload("res://content/mesh_models/residential_storage_bench/source.glb")
const STATUE := preload("res://prefabs/voxels/meshes/vox_fan_statue.res")
const WATER := preload("res://shaders/ember_voxel_surface_water.gdshader")
const FLAME := preload("res://scenes/ember_dungeon/dungeon_lantern.gdshader")

const PROFILES := [
	{"title": "Заброшенные руины", "floor": "#a7adb3", "wall": "#afb3b1", "trim": "#bfb8a4",
		"base": "#777073", "ambient": "#b2a1ad", "lamp": "#ffb36b",
		"ink": "#b69a70", "effect": "#e8c99a", "moss": "#87985e"},
	{"title": "Затопленные галереи", "floor": "#849a9b", "wall": "#85a4aa", "trim": "#a5c1bd",
		"base": "#526672", "ambient": "#91acb8", "lamp": "#7feade",
		"ink": "#55a5ac", "effect": "#a3f4ed", "moss": "#587e67"},
	{"title": "Древнее святилище", "floor": "#9793ac", "wall": "#a5a0ba", "trim": "#bfb3af",
		"base": "#5c506e", "ambient": "#a097c4", "lamp": "#bc9aff",
		"ink": "#d8a268", "effect": "#ddd0ff", "moss": "#655c85"},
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
var _enclosure: Enclosure
var _arch_mesh: ArrayMesh
var _arch_material: StandardMaterial3D
var _mote_motion: ParticleProcessMaterial
var _mote_meshes: Dictionary[Color, SphereMesh] = {}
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
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_sky_contribution = 0.0
	environment.ambient_light_color = Color(profile.ambient)
	environment.ambient_light_energy = 0.13
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment_node.environment = environment
	sun.hide()


func build(parent: Node3D, walls: StaticBody3D, plan: Dictionary, run_seed: int, floor_number: int, opened_secrets: Dictionary) -> void:
	var decoration := Node3D.new()
	decoration.name = "DungeonDressing"
	parent.add_child(decoration)
	_enclosure = Enclosure.new()
	_enclosure.name = "Enclosure"
	decoration.add_child(_enclosure)
	_enclosure.build(plan, style, wall_material, trim_material, base_material)
	for child in walls.get_children():
		if child is MeshInstance3D:
			child.hide()

	for passage: Dictionary in plan.passages:
		var edge: Vector2i = passage.edge
		if plan.rooms[edge.y].role == "secret":
			var secret: Dictionary = plan.rooms[edge.y]
			if not opened_secrets.has(secret.id):
				var axis: Vector2i = passage.axis
				var start: Vector2i = Floor._door(plan.rooms[edge.x], axis)
				var finish: Vector2i = Floor._door(secret, -axis)
				var hidden: Array[Vector2i] = []
				for cell: Vector2i in Floor._corridor(start, finish, axis):
					if Vector2(cell - (passage.door as Vector2i)).dot(Vector2(axis)) > 0.0:
						hidden.append(cell)
				_enclosure.seal_cache(secret.id, secret.bounds, hidden)
			continue
		_threshold(decoration, plan.floor, passage, edge.y == int(plan.exit))

	var ornate := Node3D.new()
	ornate.name = "HighOrnaments"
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


func reveal_cache(id: String) -> void:
	_enclosure.reveal_cache(id)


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
	material.set_shader_parameter("sky_reflection_color", Color("#315a69"))
	material.set_shader_parameter("shallow_opacity", 0.60)
	material.set_shader_parameter("deep_opacity", 0.72)
	material.set_shader_parameter("flow_network_strength", 0.24)
	material.set_shader_parameter("ripple_alpha", 0.20)
	material.set_shader_parameter("reflection_pixel_strength", 0.12)
	material.set_shader_parameter("wave_strength", 0.07)
	material.set_shader_parameter("underwater_caustic_strength", 0.21)
	material.set_shader_parameter("underwater_caustic_color", Color("#a1dfca"))
	_water = material
	return material


func _dress_room(parent: Node3D, tall: Node3D, floor_cells: Dictionary, room: Dictionary, random: RandomNumberGenerator, finale: bool) -> void:
	var walls := _room_edges(floor_cells, room.bounds)
	if walls.is_empty():
		return
	var lamp_index := random.randi_range(0, walls.size() - 1)
	var anchor: Dictionary = walls[lamp_index]
	var base: Vector3 = _point(anchor.cell) - anchor.outward * 0.49
	var safe: bool = room.role in ["entry", "rest", "cache", "puzzle"]
	var lamp_color := Color("#ffc183") if safe else Color(profile.lamp)
	var box: Rect2i = room.bounds
	var opposite := _opposite_wall(walls, anchor)
	var reach := clampf(Vector2(box.size).length() * 0.65, 6.3, 10.1)
	var key := _wall_source(parent, base, anchor.outward, 2.12 if style == 0 else 2.28,
		lamp_color, reach, 4.2, safe or style == 0, style == 1 and not safe)
	if opposite.cell != anchor.cell:
		var second_color := Color("#eb8c52") if style == 0 else Color("#ffb06e")
		var second: Vector3 = _point(opposite.cell) - opposite.outward * 0.49
		_wall_source(parent, second, opposite.outward, 1.87 if style != 2 else 2.55,
			second_color, reach * 0.84, 3.1, true, false)

	var top := 0.58
	for offset in [0, walls.size() / 3, walls.size() * 2 / 3]:
		var wall: Dictionary = walls[(lamp_index + int(offset)) % walls.size()]
		var spot: Vector3 = _point(wall.cell) - wall.outward * 0.37
		_pilaster(spot, trim_material)
		if int(offset) != 0:
			_wall_post(parent, spot, wall.outward, _enclosure.height_at(room.center))
		var scatter := Vector3(-wall.outward.z, 0, wall.outward.x)
		if style == 0:
			_lichen(spot, scatter, wall.outward, top, random)
		else:
			_minerals(spot + scatter * 0.45 + Vector3.UP * top, random, 1.0 if style == 1 else 0.80)
			if style == 1 and int(offset) == 0:
				_drain(spot, wall.outward)

	if room.role in ["entry", "rest", "cache"]:
		var barrel := BARREL.instantiate() as Node3D
		barrel.position = base + Vector3(-anchor.outward.z, 0, anchor.outward.x) * 0.72 - anchor.outward * 0.38
		barrel.rotation.y = random.randf_range(-PI, PI)
		barrel.scale = Vector3.ONE * 0.65
		parent.add_child(barrel)
	if style == 0 and room.role in ["entry", "rest"]:
		var shrub := SHRUB.instantiate() as Node3D
		shrub.position = base - anchor.outward * 0.18 + Vector3.UP * 0.07
		shrub.scale = Vector3.ONE * 0.56
		parent.add_child(shrub)
		_camp_niche(parent, base, anchor.outward)
	if room.role in ["entry", "rest", "exit"]:
		_emblem(_point(room.center), 1.25 if room.role != "exit" else 1.75)
	if not safe or room.role in ["entry", "rest"]:
		_local_motes(parent, key.position + Vector3.UP * 0.16, lamp_color)
	if finale:
		_crest(tall, base - anchor.outward * 0.08, anchor.outward)
		_wall_source(parent, base, anchor.outward, 3.55, Color("#ffd299"), 6.5, 3.2, false, true)
		for offset: int in [-2, 0, 2]:
			var bearing := Vector3(-anchor.outward.z, 0.0, anchor.outward.x)
			var ledge: Vector3 = base + bearing * offset - anchor.outward * 0.24
			_add("Reliquary", inlay_material, ledge + Vector3.UP * (top + 0.12), Vector3(0.60, 0.24, 0.60), PI * 0.25, "pier")
			_minerals(ledge + Vector3.UP * (top + 0.22), random, 0.88)


func _opposite_wall(walls: Array[Dictionary], anchor: Dictionary) -> Dictionary:
	var best := anchor
	var best_score := -1.0
	for wall in walls:
		var gap: Vector2i = wall.cell - anchor.cell
		var score: float = gap.length_squared() * (1.4 if wall.outward == -anchor.outward else 1.0)
		if score > best_score:
			best = wall
			best_score = score
	return best


func _wall_source(parent: Node3D, at: Vector3, outward: Vector3, height: float, color: Color,
		reach: float, energy: float, fire: bool, crystal: bool) -> Node3D:
	var source := Node3D.new()
	source.name = "CrystalSconce" if crystal else "DungeonLantern"
	source.position = at + Vector3.UP * height
	source.rotation.y = atan2(-outward.x, -outward.z)
	parent.add_child(source)
	var light: OmniLight3D
	if crystal or (style == 0 and fire and energy >= 4.0):
		var stone := MeshInstance3D.new()
		if crystal:
			var mesh := PrismMesh.new()
			mesh.size = Vector3(0.23, 0.58, 0.22)
			stone.mesh = mesh
			var luminous := _material(color, null, 1.0, 0.34)
			luminous.emission_enabled = true
			luminous.emission = color
			luminous.emission_energy_multiplier = 0.83
			stone.material_override = luminous
		else:
			var flame := SphereMesh.new()
			flame.radius = 0.10
			flame.height = 0.33
			flame.radial_segments = 8
			flame.rings = 4
			stone.mesh = flame
			stone.material_override = _warm_glass
			var grip := CylinderMesh.new()
			grip.height = 0.40
			grip.top_radius = 0.065
			grip.bottom_radius = 0.035
			var handle := MeshInstance3D.new()
			handle.mesh = grip
			handle.position = Vector3(0, -0.27, 0.22)
			handle.rotation.x = -0.32
			handle.material_override = gate_material
			source.add_child(handle)
			_enclosure.track_wall_detail(handle, outward)
		stone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stone.position.z = 0.30
		source.add_child(stone)
		_enclosure.track_wall_detail(stone, outward)
		light = OmniLight3D.new()
		light.position.z = 0.43
		source.add_child(light)
	else:
		var lantern := LANTERN.instantiate() as Node3D
		lantern.scale = Vector3.ONE * 1.20
		source.add_child(lantern)
		light = lantern.get_node("Light") as OmniLight3D
		lantern.get_node("Window").material_override = _warm_glass if fire else marker_material
		for node in lantern.get_children():
			if node is MeshInstance3D:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_enclosure.track_wall_detail(node, outward)
	light.add_to_group("ember_dungeon_local_light")
	light.set_meta(&"ember_keep_light_settings", true)
	light.set_meta(&"ember_keep_light_shadows", true)
	light.light_color = color
	light.light_energy = energy
	light.light_specular = 0.65
	light.omni_range = reach
	light.omni_attenuation = 1.38
	light.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	light.shadow_enabled = true
	light.shadow_bias = 0.06
	light.shadow_normal_bias = 0.48
	light.distance_fade_enabled = true
	light.distance_fade_begin = 30.0
	light.distance_fade_shadow = 32.0
	light.distance_fade_length = 9.0
	if fire:
		_enclosure.track_flame(light)
	return source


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
		if side == 2:
			var outward := Vector3(across.x, 0, across.y)
			var lamp_color := Color("#eaa36b") if style == 0 or exit else Color(profile.lamp)
			_wall_source(parent, near - outward * 0.49, outward, 1.85, lamp_color,
				4.9, 2.45, style == 0 or exit, style == 1 and not exit)
	_corridor_arch(parent, door, yaw)


func _corridor_arch(parent: Node3D, door: Vector2i, yaw: float) -> void:
	if _arch_mesh == null:
		_arch_mesh = _make_arch_mesh()
		_arch_material = trim_material.duplicate() as StandardMaterial3D
		_arch_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var arch := Node3D.new()
	arch.name = "DoorArch"
	arch.position = _point(door)
	arch.rotation.y = yaw
	parent.add_child(arch)
	var masonry := MeshInstance3D.new()
	masonry.mesh = _arch_mesh
	masonry.material_override = _arch_material
	arch.add_child(masonry)
	_enclosure.track_ceiling(masonry)


func _make_arch_mesh() -> ArrayMesh:
	var voussoirs := SurfaceTool.new()
	voussoirs.begin(Mesh.PRIMITIVE_TRIANGLES)
	voussoirs.set_smooth_group(-1)
	var span := 1.51
	var rise := 0.44 if style != 2 else 0.48
	var depth := 0.31 if style != 1 else 0.42
	for section in 14:
		var b := float(section) * PI / 14.0
		var e := float(section + 1) * PI / 14.0
		var inner_b := Vector2(cos(b) * span, 2.18 + sin(b) * rise)
		var inner_e := Vector2(cos(e) * span, 2.18 + sin(e) * rise)
		var outer_b := Vector2(cos(b) * (span + 0.17), 2.18 + sin(b) * (rise + 0.24))
		var outer_e := Vector2(cos(e) * (span + 0.17), 2.18 + sin(e) * (rise + 0.24))
		var ib := Vector3(inner_b.x, inner_b.y, depth)
		var ie := Vector3(inner_e.x, inner_e.y, depth)
		var ob := Vector3(outer_b.x, outer_b.y, depth)
		var oe := Vector3(outer_e.x, outer_e.y, depth)
		var back := Vector3.BACK * depth * 2.0
		_arch_quad(voussoirs, ib, ie, oe, ob)
		_arch_quad(voussoirs, ob - back, oe - back, ie - back, ib - back)
		_arch_quad(voussoirs, ib - back, ie - back, ie, ib)
	voussoirs.generate_normals()
	return voussoirs.commit()


func _arch_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for point in [a, b, c, a, c, d]:
		surface.add_vertex(point)


func _camp_niche(parent: Node3D, wall: Vector3, outward: Vector3) -> void:
	var tangent := Vector3(-outward.z, 0, outward.x)
	var bench := BENCH.instantiate() as Node3D
	bench.position = wall - outward * 0.53 + tangent * 1.22
	bench.rotation.y = atan2(-outward.x, -outward.z)
	bench.scale = Vector3.ONE * 0.60
	parent.add_child(bench)
	_add("CampFoldedCloth", inlay_material, bench.position + Vector3.UP * 0.31, Vector3(0.46, 0.07, 0.30), bench.rotation.y)


func _pilaster(at: Vector3, material: StandardMaterial3D) -> void:
	_add("Pier", material, at + Vector3.UP * 0.48, Vector3(0.58, 0.96, 0.58), 0.0, "pier")
	_add("PierFoot", base_material, at + Vector3.UP * 0.13, Vector3(0.76, 0.26, 0.76))
	_add("PierCap", material, at + Vector3.UP * 0.94, Vector3(0.72, 0.15, 0.72))


func _wall_post(parent: Node3D, at: Vector3, outward: Vector3, height: float) -> void:
	var post := Node3D.new()
	post.position = at + Vector3.UP * 0.92
	parent.add_child(post)
	var shaft := _column_mesh(post, height - 1.08, 0.29 if style == 2 else 0.22, trim_material)
	_enclosure.track_wall_detail(shaft, outward)
	var capital := MeshInstance3D.new()
	var block := BoxMesh.new()
	block.size = Vector3(0.69, 0.29, 0.68) if style == 2 else Vector3(0.55, 0.20, 0.54)
	capital.mesh = block
	capital.material_override = trim_material
	capital.position.y = height - 1.12
	post.add_child(capital)
	_enclosure.track_wall_detail(capital, outward)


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
	for ornament in crest.find_children("*", "MeshInstance3D", true, false):
		_enclosure.track_wall_detail(ornament, outward)


func _column_mesh(parent: Node3D, height: float, width: float, material: StandardMaterial3D) -> MeshInstance3D:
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
	return visual


func _local_motes(parent: Node3D, at: Vector3, color: Color) -> void:
	var motes := GPUParticles3D.new()
	motes.position = at
	motes.amount = 5
	motes.lifetime = 3.2
	motes.fixed_fps = 15
	motes.visibility_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2.8, 2))
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _mote_motion == null:
		_mote_motion = _make_mote_motion()
	if not _mote_meshes.has(color):
		var tint := _material(color.darkened(0.17))
		tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var mesh := SphereMesh.new()
		mesh.radius = 0.018
		mesh.height = 0.036
		mesh.radial_segments = 5
		mesh.rings = 2
		mesh.material = tint
		_mote_meshes[color] = mesh
	motes.process_material = _mote_motion
	motes.draw_pass_1 = _mote_meshes[color]
	parent.add_child(motes)


func _make_mote_motion() -> ParticleProcessMaterial:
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
	return motion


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
