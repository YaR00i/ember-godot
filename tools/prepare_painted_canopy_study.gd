extends SceneTree
## Four silhouettes for the solid painted-canopy study, in local metres.
const Geometry := preload("res://scripts/ember_tree_surface_geometry.gd")
const Bark := preload("res://scripts/ember_tree_bark_surface.gd")
const LIBRARY := preload("res://addons/ember_import/ember_scene_asset_library.gd")
const MODELS := "res://content/mesh_models/painted_canopy_study"
const MATERIAL := "res://materials/ember_painted_canopy_study.tres"
const LOD_DISTANCE := 52.0
const PLANTS := {
	"painted_round_tree_study": {
		"center": Vector3(0.08, 3.42, 0.02), "radii": Vector3(1.53, 1.42, 1.39),
		"roundness": 1.0, "taper": 0.04, "bend": 0.24, "phase": 0.21, "trunk": 1.95,
		"lobes": [Vector3(-0.18, -0.04, 0.08), Vector3(0.21, -0.025, 0.09),
			Vector3(0.14, 0.16, 0.15), Vector3(-0.12, 0.13, 0.13),
			Vector3(-0.04, 0.10, -0.19), Vector3(-0.09, -0.08, -0.13),
			Vector3(0.02, -0.07, 0.18), Vector3(0.11, 0.19, -0.09),
			Vector3(0.15, -0.11, -0.11)],
	},
	"painted_tall_tree_study": {
		"center": Vector3(-0.05, 3.04, 0), "radii": Vector3(0.88, 1.76, 0.86),
		"roundness": 1.0, "taper": 0.27, "bend": -0.20, "phase": 1.84, "trunk": 1.32,
		"lobes": [Vector3(0.15, -0.08, -0.05), Vector3(-0.16, -0.10, 0.05),
			Vector3(0.05, -0.09, 0.16), Vector3(-0.08, -0.02, -0.15),
			Vector3(0.10, 0.10, 0.07), Vector3(-0.10, 0.06, 0.10),
			Vector3(0.06, 0.16, -0.09), Vector3(-0.09, 0.14, -0.04)],
	},
	"painted_round_shrub_study": {
		"center": Vector3(0, 0.50, 0), "radii": Vector3(0.78, 0.54, 0.67),
		"roundness": 0.88, "taper": 0.15, "bend": 0.04, "phase": 2.28, "trunk": 0.0,
		"lobes": [Vector3(-0.20, 0.06, 0.04), Vector3(0.17, 0.04, -0.10),
			Vector3(-0.04, 0.05, 0.16), Vector3(0.10, 0.14, 0.06),
			Vector3(-0.05, 0.12, -0.12)],
	},
	"painted_hedge_study": {
		"center": Vector3(0, 0.46, 0), "radii": Vector3(1.10, 0.50, 0.57),
		"roundness": 0.53, "taper": -0.02, "bend": -0.03, "phase": 4.29, "trunk": 0.0,
		"lobes": [Vector3(0.05, 0.08, 0.04), Vector3(0.06, 0.00, -0.05),
			Vector3(-0.07, 0.06, 0.07), Vector3(-0.06, 0.03, -0.05)],
	},
}


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var foliage := make_material()
	var error := ResourceSaver.save(foliage, MATERIAL, ResourceSaver.FLAG_CHANGE_PATH)
	if error == OK:
		foliage.take_over_path(MATERIAL)
		error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MODELS))
	if error == OK:
		for key: String in PLANTS:
			error = publish(key, PLANTS[key], foliage)
			if error != OK:
				break
	if error != OK:
		printerr("CANOPY build failed: ", error_string(error))
	quit(0 if error == OK else 2)


func make_material() -> ShaderMaterial:
	var material := preload("res://materials/ember_voxel_toon.tres").duplicate() as ShaderMaterial
	material.resource_name = "Листва · рисованная крона"
	material.shader = preload("res://shaders/ember_tree_foliage.gdshader")
	material.set_shader_parameter("painted_foliage_albedo", load(Bark.FOLIAGE_ART))
	material.set_shader_parameter("painted_foliage_period_m", 1.63)
	material.set_shader_parameter("painted_foliage_paint_reference", Vector3(0.155, 0.255, 0.12))
	material.set_shader_parameter("surface_response_enabled", false)
	material.set_shader_parameter("object_style_rim_enabled", false)
	material.set_shader_parameter("toon_steps", 5)
	material.set_shader_parameter("band_floor", 0.30)
	return material


func publish(key: String, spec: Dictionary, foliage: ShaderMaterial) -> Error:
	var tree: bool = spec.trunk > 0.0
	var plant: Node3D = StaticBody3D.new() if tree else Node3D.new()
	plant.name = key
	for far: bool in [false, true]:
		var suffix := "_far" if far else "_near"
		var mesh := shell(spec, foliage, far)
		if tree:
			var trunk := wood(spec, far)
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, trunk.surface_get_arrays(0))
			mesh.surface_set_name(1, "Trunk")
			mesh.surface_set_material(1, trunk.surface_get_material(0))
		var mesh_path := MODELS.path_join(key + suffix + ".res")
		var error := ResourceSaver.save(mesh, mesh_path, ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_CHANGE_PATH)
		if error != OK:
			plant.free()
			return error
		mesh.take_over_path(mesh_path)
		var visual := MeshInstance3D.new()
		visual.name = "MeshLOD1" if far else "MeshLOD0"
		visual.mesh = mesh
		if far:
			visual.visibility_range_begin = LOD_DISTANCE
		else:
			visual.visibility_range_end = LOD_DISTANCE
		plant.add_child(visual)
		visual.owner = plant
		print("CANOPY ", key, suffix, " triangles=", mesh.get_faces().size() / 3, " bounds=", mesh.get_aabb())
	if tree:
		(plant as StaticBody3D).collision_mask = 0
		var shape := CapsuleShape3D.new()
		shape.radius = 0.19 if spec.trunk > 1.5 else 0.115
		shape.height = spec.trunk
		var collision := CollisionShape3D.new()
		collision.name = "TrunkCollision"
		collision.shape = shape
		collision.position.y = shape.height * 0.5
		plant.add_child(collision)
		collision.owner = plant
	var scene := PackedScene.new()
	var error := scene.pack(plant)
	plant.free()
	if error != OK:
		return error
	return ResourceSaver.save(scene, LIBRARY.path_for("scene:" + key))


func shell(spec: Dictionary, foliage: ShaderMaterial, far: bool) -> ArrayMesh:
	var shrub: bool = spec.trunk == 0.0
	var sectors := 10 if far else (18 if shrub else 22)
	var bands := 6 if far else (8 if shrub else 11)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(foliage)
	add_shell_vertex(tool, Vector3.UP, spec)
	for row in range(1, bands):
		var latitude := PI * row / bands
		for column in sectors:
			var longitude := TAU * column / sectors
			var direction := Vector3(sin(latitude) * cos(longitude), cos(latitude), sin(latitude) * sin(longitude))
			add_shell_vertex(tool, direction, spec)
	var south := 1 + (bands - 1) * sectors
	add_shell_vertex(tool, Vector3.DOWN, spec)
	for column in sectors:
		var next := (column + 1) % sectors
		add_triangle(tool, 0, 1 + column, 1 + next)
		for row in bands - 2:
			var start := 1 + row * sectors
			add_triangle(tool, start + column, start + sectors + column, start + next)
			add_triangle(tool, start + next, start + sectors + column, start + sectors + next)
		add_triangle(tool, south - sectors + column, south, south - sectors + next)
	var result := tool.commit()
	result.surface_set_name(0, "Canopy")
	return result


func add_triangle(tool: SurfaceTool, a: int, b: int, c: int) -> void:
	tool.add_index(a)
	tool.add_index(b)
	tool.add_index(c)


func shell_point(direction: Vector3, spec: Dictionary) -> Vector3:
	var fullness := 0.0
	for lobe: Vector3 in spec.lobes:
		var overlap := maxf(direction.dot(lobe.normalized()), 0.0)
		fullness += lobe.length() * pow(overlap, 23.0)
	var phase: float = spec.phase
	var edge := 0.018 * sin(direction.x * 13.0 + phase) * cos(direction.z * 15.0 - direction.y * 9.0)
	var stretch := Vector3(
		signf(direction.x) * pow(absf(direction.x), spec.roundness),
		signf(direction.y) * pow(absf(direction.y), spec.roundness),
		signf(direction.z) * pow(absf(direction.z), spec.roundness))
	var taper := 1.0 - float(spec.taper) * direction.y
	stretch *= Vector3(taper, 1.0, taper)
	return spec.center + spec.radii * stretch * (1.0 + fullness + edge) \
		+ Vector3.RIGHT * float(spec.bend) * direction.y


func add_shell_vertex(tool: SurfaceTool, direction: Vector3, spec: Dictionary) -> void:
	var axis := Vector3.UP if absf(direction.y) < 0.90 else Vector3.RIGHT
	var u := direction.cross(axis).normalized() * 0.016
	var v := direction.cross(u)
	var tangent := shell_point((direction + u).normalized(), spec) - shell_point((direction - u).normalized(), spec)
	var bitangent := shell_point((direction + v).normalized(), spec) - shell_point((direction - v).normalized(), spec)
	var normal := tangent.cross(bitangent).normalized()
	var base_normal := (direction / spec.radii as Vector3).normalized()
	var height := smoothstep(-0.85, 0.8, direction.y)
	var pigment := Color("5d873a").lerp(Color("8caf4e"), height)
	tool.set_normal(normal.lerp(base_normal, 0.48).normalized())
	tool.set_color(pigment)
	tool.add_vertex(shell_point(direction, spec))


func wood(spec: Dictionary, far: bool) -> ArrayMesh:
	var thick: bool = spec.trunk > 1.5
	var height: float = spec.trunk
	var radius := 0.26 if thick else 0.15
	var middle := Vector3(-0.10, height * 0.51, 0.02)
	var fork := Vector3(-0.06, height * 0.83, 0.0)
	var crown_anchor := Vector3(0.22, height + 0.68, 0.08)
	var limbs := [{
		"path": [Vector3.ZERO, middle, fork, crown_anchor],
		"radii": [radius * 1.24, radius * 0.78, radius * 0.75, radius * 0.42],
	}]
	if thick:
		limbs.append({
			"path": [fork, Vector3(-0.48, height + 0.18, 0.03), Vector3(-0.80, height + 0.65, 0.09)],
			"radii": [radius * 0.71, radius * 0.54, radius * 0.29],
		})
	var mesh := Geometry.wood_mesh(limbs, Vector3.ZERO, 1.0, 5 if far else 7)
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color("795039")
	bark.roughness = 1.0
	mesh.surface_set_material(0, bark)
	return mesh

