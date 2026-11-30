extends SceneTree
## Offline authoring for the published plant meshes. The source generator data
## and the existing low-poly collection stay available in their own resources.
const Surface := preload("res://scripts/ember_tree_surface.gd")
const Bark := preload("res://scripts/ember_tree_bark_surface.gd")
const Profiles := preload("res://scripts/ember_voxel_material_profiles.gd")
const LEAF_MASK := "res://content/material_studies/trees/leaf_cluster_plain_v1.svg"
const FOLIAGE_MATERIAL := "res://world_look/connected_foliage.tres"
const FILL_MATERIAL := "res://world_look/connected_foliage_fill.tres"
const FILL_ART := "res://content/material_studies/trees/leaf_cluster_atlas_v6_one_tone_clean.png"
const DENSITY := 16.0
const BERRY_RADIUS := 0.068
const Geometry := preload("res://scripts/ember_tree_surface_geometry.gd")
const BASE := "res://content/mesh_models/"
const SIDE_OAK := "detailed_oak_side_study"
# Branch IDs in vox_painted_oak. The longest limbs extend at different heights.
const OAK_LIMB_SCALE := {
	1: Vector3(1.24, 0.85, 1.64),
	40: Vector3(1.38, 0.88, 1.36),
	67: Vector3(1.65, 0.90, 1.15),
	92: Vector3(1.57, 0.96, 1.26),
	129: Vector3(1.25, 0.99, 1.32),
	164: Vector3(1.12, 1.07, 1.20),
	198: Vector3(1.20, 1.04, 1.17),
}
const SOURCES := {
	"detailed_oak_study": "vox_painted_oak",
	"detailed_berry_bush_study": "vox_forest_berry_bush",
	SIDE_OAK: "vox_painted_oak",
}
const CARD_FORMAT := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
	| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var selected := OS.get_cmdline_user_args()
	for key in selected:
		if not SOURCES.has(key):
			printerr("Unknown foliage asset: ", key)
			quit(2)
			return
	for key: String in SOURCES:
		if not selected.is_empty() and not selected.has(key):
			continue
		var shrub := key == "detailed_berry_bush_study"
		var side_fill := key == SIDE_OAK
		var source_id: String = SOURCES[key]
		var source := load("res://content/voxel_models/%s.tres" % source_id) as EmberVoxelModelResource
		var prefab := (load("res://prefabs/voxels/%s.tscn" % source_id) as PackedScene).instantiate()
		var original: ArrayMesh = prefab.get_node("Mesh").mesh
		var old_definition := EmberVoxelPrefab.model_of(source.to_definition())
		var layout := Surface.leaf_layout(old_definition)
		var structure: Dictionary = source.tree_surface.structure
		var pivot: Vector2i = source.tree_surface.pivot
		var branches := Geometry.branches(structure)
		var offset := Vector3(pivot.x, 0, pivot.y)
		var source_guides: Dictionary = layout.guides
		var bark_material: Material = original.surface_get_material(0)
		if side_fill:
			var transforms := oak_limb_transforms(branches)
			structure = spread_oak_structure(structure, transforms)
			branches = Geometry.branches(structure)
			source_guides = spread_oak_guides(source_guides, transforms, offset)
			var adjusted_bark := bark_material.duplicate() as ShaderMaterial
			var bark_frames := Bark.material(structure, pivot)
			adjusted_bark.set_shader_parameter("painted_bark_supports",
				bark_frames.get_shader_parameter("painted_bark_supports"))
			bark_material = adjusted_bark
		var material: ShaderMaterial
		var fill_material: ShaderMaterial
		if side_fill:
			material = load(FOLIAGE_MATERIAL) as ShaderMaterial
			fill_material = load(FILL_MATERIAL) as ShaderMaterial
			if material == null or fill_material == null:
				printerr("Build detailed_oak_study to prepare the shared foliage materials.")
				prefab.free()
				quit(2)
				return
		elif not shrub:
			material = connected_material()
			fill_material = connected_material(true)
		var folder := BASE.path_join(key)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
		for distant: bool in [false, true]:
			var stem := "lod" if distant else "source"
			var output := ArrayMesh.new()
			var outline := branch_outline(branches, shrub, distant)
			var guides := supported_crown(source_guides, outline, offset, shrub)
			if not shrub:
				guides = cohesive_crown(guides)
			var berries := PackedVector3Array()
			var stalks: Array = []
			if shrub:
				place_berries(guides, outline, offset, distant, stalks, berries)
			var sections := 3 if shrub else (4 if distant else 5)
			var wood := Geometry.wood_mesh(outline.values(), offset, DENSITY, sections)
			if not stalks.is_empty():
				var tool := SurfaceTool.new()
				tool.begin(Mesh.PRIMITIVE_TRIANGLES)
				tool.append_from(wood, 0, Transform3D.IDENTITY)
				tool.append_from(Geometry.wood_mesh(stalks, offset, DENSITY, 3), 0, Transform3D.IDENTITY)
				wood = tool.commit()
			Surface.append_surface(output, Bark.mesh(wood, structure, pivot), "tree_bark", bark_material)
			var leaf_count: int
			if shrub:
				var leaves := bush_leaves(guides, outline, offset, distant)
				output.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaves.surface_get_arrays(0))
				output.surface_set_name(1, "tree_leaves")
				output.surface_set_material(1, leaves.surface_get_material(0))
				leaf_count = leaves.get_faces().size() / 3
				append_berries(output, berries)
			else:
				var leaves := crown_cards(guides, distant, false, side_fill)
				Surface.append_surface(output, leaves, "tree_leaves", material)
				var fill := crown_cards(guides, distant, true, side_fill)
				Surface.append_surface(output, fill, "tree_leaves", fill_material)
				leaf_count = (leaves.get_faces().size() + fill.get_faces().size()) / 3
			if ResourceSaver.save(output, folder.path_join(stem + ".res"), ResourceSaver.FLAG_COMPRESS) != OK:
				printerr("FOLIAGE SAVE ", key, " ", stem)
				prefab.free()
				quit(2)
				return
			var wood_count := wood.get_faces().size() / 3
			var total := output.get_faces().size() / 3
			print("DETAIL ", key, " ", stem, " triangles=", total, " wood=", wood_count,
				" leaves=", leaf_count, " fruit=", total - wood_count - leaf_count, " bounds=", output.get_aabb())
		prefab.free()
	quit()

func oak_limb_transforms(branches: Array) -> Dictionary:
	var transforms := {}
	for branch: Dictionary in branches:
		if OAK_LIMB_SCALE.has(branch.id):
			var anchor: Vector3 = branch.path[0]
			var basis := Basis.from_scale(OAK_LIMB_SCALE[branch.id])
			transforms[branch.id] = Transform3D(basis, anchor - basis * anchor)
		elif transforms.has(branch.parent):
			transforms[branch.id] = transforms[branch.parent]
	return transforms


func spread_oak_structure(structure: Dictionary, transforms: Dictionary) -> Dictionary:
	var spread := structure.duplicate()
	var lines := []
	for line: Dictionary in structure.lines:
		if transforms.has(line.branch_id):
			var transform: Transform3D = transforms[line.branch_id]
			var moved := line.duplicate()
			moved.start = transform * line.start
			moved.finish = transform * line.finish
			lines.append(moved)
		else:
			lines.append(line)
	spread.lines = lines
	return spread


func spread_oak_guides(guides: Dictionary, transforms: Dictionary, offset: Vector3) -> Dictionary:
	var spread := guides.duplicate(true)
	for id: int in spread:
		if not transforms.has(id):
			continue
		var transform: Transform3D = transforms[id]
		var guide: Dictionary = spread[id]
		var point: Vector3 = guide.center * DENSITY - offset
		guide.center = (transform * point + offset) / DENSITY
		var scale := transform.basis.get_scale()
		# Stretch the foliage less than its branch to leave room between neighbouring tips.
		guide.radii *= Vector3.ONE.lerp(scale, 0.38)
	return spread


func branch_outline(branches: Array, shrub: bool, distant: bool) -> Dictionary:
	var outline := {}
	for branch: Dictionary in branches:
		var order: int = branch.order
		var first_radius: float = branch.radii[0]
		if shrub:
			if order > 1:
				continue
		elif order > 2 or (order == 1 and first_radius < 0.6):
			continue
		elif order == 2:
			# A few upward forks from the original boughs stay visible near the crown.
			var rise: float = branch.path[-1].y - branch.path[0].y
			if distant or first_radius < 0.85 or branch.attachment < 0.9 or rise < 0.5 * DENSITY:
				continue
		if order > 0 and not outline.has(branch.parent):
			continue
		var point_budget := 3 if distant else 4
		if order == 2:
			point_budget = 2
		if order == 0 and not shrub:
			point_budget = 6 if distant else 8
		var sampled := sample_branch(branch, point_budget)
		if order > 0:
			# Simplification changes the parent curve. Seat the fork on that curve.
			var parent: Dictionary = outline[branch.parent]
			sampled.path[0] = nearest_on_path(parent.path, sampled.path[0])
		if order == 2:
			sampled.radii[-1] = minf(sampled.radii[-1], 0.09)
			sampled.fork = true
		outline[branch.id] = sampled
	return outline


func sample_branch(branch: Dictionary, point_budget: int) -> Dictionary:
	var path: Array = branch.path
	var points: Array = []
	var radii: Array = []
	var count := mini(path.size(), point_budget)
	for i in count:
		var index := roundi(float(i) * (path.size() - 1) / (count - 1))
		points.append(path[index])
		radii.append(branch.radii[index])
	return {"path": points, "radii": radii}


func nearest_on_path(path: Array, point: Vector3) -> Vector3:
	var nearest: Vector3 = path[0]
	for i in path.size() - 1:
		var candidate := Geometry3D.get_closest_point_to_segment(point, path[i], path[i + 1])
		if point.distance_squared_to(candidate) < point.distance_squared_to(nearest):
			nearest = candidate
	return nearest


func supported_crown(source_guides: Dictionary, outline: Dictionary, offset: Vector3, shrub: bool) -> Dictionary:
	var guides := {}
	for id: int in source_guides:
		if not outline.has(id):
			continue
		var guide: Dictionary = source_guides[id].duplicate()
		var branch: Dictionary = outline[id]
		if shrub:
			# Short, gently flaring shoots carry the leaf fans at their own nodes.
			branch.path[-1] = (guide.center + Vector3.UP * 0.25) * DENSITY - offset
			for i in branch.radii.size():
				branch.radii[i] *= 1.34 - 0.18 * float(i) / (branch.radii.size() - 1)
		elif id == 0:
			guide.center += Vector3(0.08, 0, 0.10)
			guide.radii = (guide.radii as Vector3).max(Vector3(0.86, 0.57, 0.9))
		else:
			# Follow the last segment into the lower crown with a tapered end.
			var support: Vector3 = guide.center - Vector3.UP * (0.24 * guide.radii.y)
			branch.path.append(support * DENSITY - offset)
			branch.radii.append(0.12)
		guides[id] = guide
	for id: int in outline:
		var branch: Dictionary = outline[id]
		if not branch.get("fork", false):
			continue
		var tip: Vector3 = (branch.path[-1] + offset) / DENSITY
		var direction := (branch.path[-1] - branch.path[0] as Vector3).normalized()
		guides[id] = {
			"center": tip + direction * 0.13,
			"radii": Vector3(0.58, 0.48, 0.57) * sqrt(float(branch.radii[0])),
			"fork": true,
		}
	return guides


func connected_material(inner := false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://world_look/foliage_cards.gdshader")
	var mask: Texture2D
	if inner:
		mask = load(FILL_ART)
	else:
		mask = Bark.artwork(LEAF_MASK, true)
		var mask_path := LEAF_MASK.get_basename() + ".res"
		var mask_error := ResourceSaver.save(mask, mask_path, ResourceSaver.FLAG_COMPRESS)
		assert(mask_error == OK)
		mask.take_over_path(mask_path)
	material.set_shader_parameter("leaf_mask", mask)
	var grass := load("res://world_look/grass_material.tres") as ShaderMaterial
	material.set_shader_parameter("leaf_tint", grass.get_shader_parameter("grass_tint"))
	material.set_shader_parameter("shadow_tint", Color(0.56, 0.72, 0.58))
	material.set_shader_parameter("shadow_fill", 0.16)
	material.set_shader_parameter("alpha_cutoff", 0.4)
	var path := FILL_MATERIAL if inner else FOLIAGE_MATERIAL
	var error := ResourceSaver.save(material, path)
	assert(error == OK)
	material.take_over_path(path)
	return material


func cohesive_crown(guides: Dictionary) -> Dictionary:
	var center := Vector3.ZERO
	var main_count := 0
	for guide: Dictionary in guides.values():
		if not guide.get("fork", false):
			center += guide.center
			main_count += 1
	center /= main_count
	var result := {}
	for id: int in guides:
		var guide: Dictionary = guides[id].duplicate()
		if not guide.get("fork", false):
			var width := 1.04 + 0.08 * cos(float(id) * 0.81)
			guide.center = (guide.center as Vector3).lerp(center, 0.18)
			guide.radii *= Vector3(width, 0.86, width)
		result[id] = guide
	return result


func crown_bounds(guides: Dictionary) -> AABB:
	var bounds := AABB()
	for guide: Dictionary in guides.values():
		var box := AABB(guide.center - guide.radii, guide.radii * 2.0)
		bounds = bounds.merge(box) if bounds.has_surface() else box
	return bounds


func crown_surface(direction: Vector3, guides: Dictionary, center: Vector3) -> Dictionary:
	var farthest := -INF
	var surface := {}
	for id: int in guides:
		var guide: Dictionary = guides[id]
		var origin: Vector3 = (center - guide.center) / guide.radii
		var axis: Vector3 = direction / guide.radii
		var squared := axis.length_squared()
		var projected := origin.dot(axis)
		var discriminant := projected * projected - squared * (origin.length_squared() - 1.0)
		if discriminant < 0.0:
			continue
		var distance := (-projected + sqrt(discriminant)) / squared
		if distance <= 0.0 or distance <= farthest:
			continue
		farthest = distance
		var point := center + direction * distance
		var normal := ((point - guide.center) / (guide.radii * guide.radii) as Vector3).normalized()
		surface = {"point": point, "normal": normal, "id": id, "radii": guide.radii, "center": guide.center}
	return surface


func crown_sites(guides: Dictionary, distant: bool, inner: bool, side_fill: bool) -> Array:
	var sites := []
	var center := crown_bounds(guides).get_center()
	if inner:
		for id: int in guides:
			var guide: Dictionary = guides[id]
			var anchor: Vector3 = guide.center
			if not guide.get("fork", false):
				anchor = anchor.lerp(center, 0.16 if side_fill else 0.32)
			var card_count := 1 if guide.get("fork", false) else (4 if distant else 5)
			for index in card_count:
				var angle := index * 2.39996 + float(id) * 0.17
				var normal := Vector3(cos(angle), 0.42 + 0.12 * index, sin(angle)).normalized()
				var point: Vector3 = anchor + normal * guide.radii * 0.21
				if side_fill and id == 67 and index < 2:
					# Cover the middle of the longest lateral limb, above the exposed fork.
					point = point.lerp(center, 0.36) + Vector3.UP * 0.19
				sites.append({"point": point, "normal": normal, "id": id, "radii": guide.radii, "center": anchor})
		return sites
	var main_count := guides.values().filter(func(guide: Dictionary) -> bool:
		return not guide.get("fork", false)).size()
	var near_count := main_count * 17
	var count := main_count * 11 if distant else near_count
	for index in count:
		# Shared envelope distributes tufts over the whole connected canopy.
		var sample := roundi(float(index) * (near_count - 1) / (count - 1))
		var y := lerpf(-0.78, 0.98, (sample + 0.5) / near_count)
		var radius := sqrt(1.0 - y * y)
		var angle := sample * 2.39996323
		var direction := Vector3(cos(angle) * radius, y, sin(angle) * radius)
		var site := crown_surface(direction, guides, center)
		if site.is_empty():
			continue
		site.point -= site.normal * 0.04
		site.sample = sample
		sites.append(site)
	if side_fill:
		# Extra tufts cover the lower sides of the crown.
		const SIDE_SAMPLES := 12
		var side_count := 8 if distant else SIDE_SAMPLES
		for index in side_count:
			var sample := roundi(float(index) * SIDE_SAMPLES / side_count)
			var angle := TAU * (sample + 0.5) / SIDE_SAMPLES
			var y := -0.35 + 0.14 * sin(angle * 3.0)
			var radius := sqrt(1.0 - y * y)
			var direction := Vector3(cos(angle) * radius, y, sin(angle) * radius)
			var site := crown_surface(direction, guides, center)
			if site.is_empty():
				continue
			site.normal = Vector3(cos(angle), -0.32, sin(angle)).normalized()
			site.point += site.normal * 0.24 + Vector3.UP * 0.12
			site.sample = near_count + sample
			sites.append(site)
	return sites


func crown_cards(guides: Dictionary, distant: bool, underpaint := false, side_fill := false) -> ArrayMesh:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var roles := PackedFloat32Array()
	var macro := PackedFloat32Array()
	var bounds := crown_bounds(guides)
	var crown_center := bounds.get_center()
	var crown_radii := bounds.size * 0.5
	var leaf_role: Vector4 = Profiles.PROFILES.foliage
	var order := 0
	for site: Dictionary in crown_sites(guides, distant, underpaint, side_fill):
		var radii: Vector3 = site.radii
		var normal: Vector3 = site.normal
		var axis := Vector3.UP if absf(normal.y) < 0.95 else Vector3.RIGHT
		var sample: int = site.get("sample", order)
		var across := normal.cross(axis).normalized().rotated(normal, 0.32 * sin(sample * 1.71))
		var along := normal.cross(across)
		var width := minf(radii.x, radii.z) * (2.20 if underpaint else 1.62)
		var scale := 1.0 + 0.07 * cos(sample * 1.91) if underpaint else 0.88 + 0.15 * cos(sample * 1.91)
		width *= scale * (1.07 if distant else 1.0)
		var length := width * (1.0 if underpaint else 0.93 + 0.17 * sin(sample * 2.07))
		var base := positions.size()
		var tile := sample % 4
		var variation := 0.965 + 0.035 * sin(sample * 0.81)
		for v: float in [0.0, 1.0]:
			for u: float in [0.0, 1.0]:
				var point: Vector3 = site.point + across * (u - 0.5) * width + along * (0.5 - v) * length
				var group_normal := ((point - site.center) / (radii * radii) as Vector3).normalized()
				var volume_normal := ((point - crown_center) / (crown_radii * crown_radii)).normalized()
				var form := (volume_normal * 0.62 + group_normal * 0.38).normalized()
				var height := clampf((point.y - bounds.position.y) / bounds.size.y, 0.0, 1.0)
				var shade := lerpf(0.48, 1.0, height) * variation
				positions.append(point)
				normals.append(normal)
				colors.append(Color(shade * 0.94, shade, shade * 0.96, 1.0).srgb_to_linear())
				uvs.append((Vector2(tile % 2, tile / 2) + Vector2(u, v).clamp(Vector2.ONE * 0.003, Vector2.ONE * 0.997)) * 0.5)
				roles.append_array(PackedFloat32Array([leaf_role.x, leaf_role.y, leaf_role.z, 0.0]))
				macro.append_array(PackedFloat32Array([form.x, form.y, form.z, float(site.id)]))
		indices.append_array(PackedInt32Array([base, base + 2, base + 1, base + 1, base + 2, base + 3]))
		order += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_CUSTOM0] = roles
	arrays[Mesh.ARRAY_CUSTOM1] = macro
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, CARD_FORMAT)
	return mesh

func bush_leaves(guides: Dictionary, outline: Dictionary, offset: Vector3, distant: bool) -> ArrayMesh:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(material)
	var tiers := [0.39, 0.68, 0.96] if not distant else [0.39, 0.90]
	var group := 0
	for id: int in guides:
		var branch: Dictionary = outline[id]
		for tier in tiers.size():
			var count := 3 if not distant and tier == 1 else 2
			var root := (Geometry.point_at(branch, tiers[tier]) + offset) / DENSITY
			for i in count:
				var angle := TAU * i / count + group * 1.43 + tier * 0.95
				var outward := Vector3(cos(angle), 0, sin(angle))
				var length := (0.58 - 0.05 * tier) * (0.93 + 0.12 * cos(angle * 2.0))
				if distant:
					length *= 1.07
				var hue := Color("50813f").lerp(Color("85ac52"), (tier + 0.4 * i) / 3.4)
				append_bush_leaf(tool, root, outward, length, 0.09 - 0.044 * tier,
					hue.srgb_to_linear(), not distant and tier > 0)
		group += 1
	tool.index()
	return tool.commit()


func append_bush_leaf(tool: SurfaceTool, root: Vector3, outward: Vector3,
		length: float, rise: float, hue: Color, folded: bool) -> void:
	var side := outward.cross(Vector3.UP) * length * 0.27
	var lower := root + outward * length * 0.34 + Vector3.UP * rise
	var upper := root + outward * length * 0.70 + Vector3.UP * (rise + 0.01)
	var ridge := lower.lerp(upper, 0.5) + Vector3.UP * length * 0.12
	var edge := [root, lower - side * 0.87, upper - side,
		root + outward * length + Vector3.UP * (rise - 0.04),
		upper + side, lower + side * 0.87]
	var triangles := [0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 5]
	if folded:
		edge.append(ridge)
		triangles = [0, 1, 6, 1, 2, 6, 2, 3, 6, 3, 4, 6, 4, 5, 6, 5, 0, 6]
	for i: int in triangles:
		var point: Vector3 = edge[i]
		tool.set_normal((Vector3.UP + (point - ridge) * (0.55 / length)).normalized())
		tool.set_color(hue if i == 6 else hue.darkened(0.09))
		tool.add_vertex(point)


func place_berries(guides: Dictionary, outline: Dictionary, offset: Vector3, distant: bool,
		stalks: Array, berries: PackedVector3Array) -> void:
	var group := 0
	for id: int in guides:
		# Space three bunches around the outer shoots.
		if group in [0, 1, 3]:
			var guide: Dictionary = guides[id]
			var base := (Geometry.point_at(outline[id], 0.85) + offset) / DENSITY
			var outward := Vector3(guide.center.x, 0, guide.center.z).normalized()
			var side := outward.cross(Vector3.UP)
			var fork := base + outward * 0.23 + Vector3.UP * (0.05 if distant else 0.09)
			var path := [base * DENSITY - offset, fork * DENSITY - offset]
			for i in (1 if distant else 2):
				var spread := -0.075 if i == 0 else 0.073
				var center := fork + outward * 0.056 + side * spread - Vector3.UP * (0.086 + 0.024 * i)
				var join := (center + Vector3.UP * BERRY_RADIUS * 0.73) * DENSITY - offset
				if i == 0:
					path.append(join)
					stalks.append({"path": path, "radii": [0.22, 0.16, 0.10]})
				else:
					stalks.append({"path": [path[1], join], "radii": [0.14, 0.10]})
				berries.append(center)
		group += 1


func append_berries(mesh: ArrayMesh, berries: PackedVector3Array) -> void:
	var berry_mesh := make_berry()
	var berry := StandardMaterial3D.new()
	berry.albedo_color = Color("d84c76")
	berry.roughness = 0.93
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for center in berries:
		tool.append_from(berry_mesh, 0, Transform3D(Basis.IDENTITY, center))
	var combined := tool.commit()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, combined.surface_get_arrays(0))
	mesh.surface_set_material(mesh.get_surface_count() - 1, berry)
	mesh.surface_set_name(mesh.get_surface_count() - 1, "study_berries")


func make_berry() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 6
	for i in SIDES:
		var left := Vector3.FORWARD.rotated(Vector3.UP, -TAU * i / SIDES)
		var right := Vector3.FORWARD.rotated(Vector3.UP, -TAU * (i + 1) / SIDES)
		for point: Vector3 in [Vector3.UP, left, right, Vector3.DOWN, right, left]:
			tool.set_normal(point)
			tool.add_vertex(point * BERRY_RADIUS)
	tool.index()
	return tool.commit()
