@tool
extends RefCounted
## Bake Cosmo's current geometry into the same reusable scene for manual and Scatter placement.


static func save_tree(tree: Node3D, path: String) -> Error:
	tree.generate()
	var result := Node3D.new()
	result.name = path.get_file().get_basename().validate_node_name()
	for lod in 3:
		var sources: Array = tree.get_meshes(lod)
		if sources.is_empty():
			continue
		var mesh := ArrayMesh.new()
		for source: MeshInstance3D in sources:
			for surface in source.mesh.get_surface_count():
				mesh.add_surface_from_arrays(source.mesh.surface_get_primitive_type(surface),
					source.mesh.surface_get_arrays(surface))
				mesh.surface_set_material(mesh.get_surface_count() - 1, source.get_active_material(surface))
		var visual := MeshInstance3D.new()
		visual.name = "Tree_LOD%d" % lod
		visual.mesh = mesh
		visual.custom_aabb = sources[0].custom_aabb
		visual.visibility_range_begin = sources[0].visibility_range_begin
		visual.visibility_range_end = sources[0].visibility_range_end
		visual.visibility_range_begin_margin = sources[0].visibility_range_begin_margin
		visual.visibility_range_end_margin = sources[0].visibility_range_end_margin
		result.add_child(visual)
		visual.owner = result
	if result.get_child_count() == 0:
		result.free()
		return ERR_INVALID_DATA

	for original: StaticBody3D in tree.get_collisions():
		var body := original.duplicate(0) as StaticBody3D
		result.add_child(body)
		body.owner = result
		for shape in body.get_children():
			shape.owner = result

	var scene := PackedScene.new()
	var error := scene.pack(result)
	result.free()
	if error != OK:
		return error
	return ResourceSaver.save(scene, path, ResourceSaver.FLAG_COMPRESS)
