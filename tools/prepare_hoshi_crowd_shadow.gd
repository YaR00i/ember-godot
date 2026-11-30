extends SceneTree
## Bakes a single lightweight native Skin mesh from the locally staged avatar.
const HoshiVisual := preload("res://scripts/ember_hoshi_visual.gd")


func _initialize() -> void:
	var output := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("output="):
			output = argument.trim_prefix("output=")
	if output.is_empty() or output == HoshiVisual.AVATAR_PATH:
		printerr("Provide -- output=<shadow.res>.")
		quit(2)
		return
	var source := load(HoshiVisual.AVATAR_PATH) as PackedScene
	if source == null:
		quit(1)
		return
	var avatar := source.instantiate()
	var parts := avatar.find_children("*", "MeshInstance3D", true, false)
	var shadow := _bake(parts)
	avatar.free()
	if shadow == null or ResourceSaver.save(shadow, output, ResourceSaver.FLAG_COMPRESS) != OK:
		quit(1)
		return
	print("HOSHI_CROWD_SHADOW ", shadow.surface_get_array_index_len(0) / 3, " triangles")
	quit()


func _bake(parts: Array[Node]) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	var skin: Skin
	for part: MeshInstance3D in parts:
		if part.skin == null or (skin != null and part.skin != skin) or part.transform != Transform3D.IDENTITY:
			printerr("Expected one Skin and identity mesh transforms.")
			return null
		skin = part.skin
		var mesh := part.mesh as ArrayMesh
		var importer := ImporterMesh.from_mesh(mesh)
		for surface in mesh.get_surface_count():
			if part.name == &"Face" and not "_Face_00_SKIN" in mesh.surface_get_name(surface):
				continue
			var arrays := mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var surface_bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var surface_weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			if surface_bones.size() != points.size() * 4 or surface_weights.size() != points.size() * 4:
				printerr("Expected four skin weights per vertex.")
				return null
			var triangles := _shadow_indices(importer, surface, arrays, part.name == &"Face")
			var remap := PackedInt32Array()
			remap.resize(points.size())
			remap.fill(-1)
			for vertex in triangles:
				if remap[vertex] == -1:
					remap[vertex] = vertices.size()
					vertices.append(points[vertex])
					for channel in 4:
						bones.append(surface_bones[vertex * 4 + channel])
						weights.append(surface_weights[vertex * 4 + channel])
				indices.append(remap[vertex])
	if indices.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.set_meta(&"source_meshes", HoshiVisual.crowd_shadow_source(parts))
	return mesh


func _shadow_indices(importer: ImporterMesh, surface: int, arrays: Array, face: bool) -> PackedInt32Array:
	var full: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if full.size() < 450:
		return full
	# The original face has morphs but no index LOD. The caster uses the same
	# rest geometry with the original weights and no expression blend shapes.
	if face:
		importer = ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		importer.generate_lods(60.0, 0.0, [])
		surface = 0
	var best := full
	var target := full.size() * (0.35 if face else 0.18)
	for level in importer.get_surface_lod_count(surface):
		var indices := importer.get_surface_lod_indices(surface, level)
		if indices.size() >= best.size():
			continue
		best = indices
		if best.size() <= target:
			break
	return best
