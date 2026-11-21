extends SceneTree
## Run headless: --script res://tools/stage_act_hair.gd -- <avatar.scn> <ACT hair.glb>
## Writes a local hair sidecar matched to the existing avatar geometry and rest skin.

const CELL := 0.001
const POSITION_TOLERANCE_SQ := 0.00018 * 0.00018
const UV_TOLERANCE_SQ := 0.0003 * 0.0003


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		fail("Provide an avatar scene and its ACT hair GLB.")
		return
	var scene := load(args[0]) as PackedScene
	if scene == null:
		fail("The game avatar could not be loaded.")
		return
	var path := args[1]
	var profile: Variant = JSON.parse_string(FileAccess.get_file_as_string(path.get_basename() + ".hair.json"))
	if not profile is Dictionary or profile.get("schema") != 1 or not profile.get("surfaces") is Dictionary:
		fail("The ACT profile beside the GLB is missing or invalid.")
		return
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		fail("The ACT hair GLB could not be imported.")
		return
	var avatar := scene.instantiate() as Node3D
	var source := document.generate_scene(state) as Node3D
	root.add_child(avatar)
	root.add_child(source)
	var references := {}
	for mesh: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		for index in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(index) as StandardMaterial3D
			if material == null or not profile.surfaces.has(material.resource_name):
				continue
			var arrays := mesh.mesh.surface_get_arrays(index)
			if arrays[Mesh.ARRAY_CUSTOM0] == null or arrays[Mesh.ARRAY_TEX_UV2] == null:
				fail("Missing strand coordinates in " + material.resource_name)
				return
			references[material_name(material.resource_name)] = {
				"arrays": arrays, "material": material, "settings": profile.surfaces[material.resource_name],
			}
	var parts := []
	var surface_count := 0
	for mesh: MeshInstance3D in avatar.find_children("*", "MeshInstance3D", true, false):
		var original := mesh.mesh as ArrayMesh
		if original == null:
			continue
		var stored: Array = original.get("_surfaces")
		var surfaces := {}
		for index in original.get_surface_count():
			var material := original.surface_get_material(index)
			var name := material_name(material.resource_name) if material != null else ""
			if not references.has(name) or "_hairback_" in name.to_lower():
				continue
			var reference: Dictionary = references[name]
			var prepared := prepare_surface(original, index, reference.arrays)
			if prepared.is_empty():
				fail("Hair topology or UVs differ on %s. Export the same hairstyle from ACT." % name)
				return
			if stored[index].has("lods"):
				prepared.lods = stored[index].lods
			stored[index] = prepared
			surfaces[index] = {"material": reference.material, "settings": reference.settings}
			surface_count += 1
		if not surfaces.is_empty():
			var replacement := ArrayMesh.new()
			replacement.resource_name = original.resource_name
			replacement.set("_surfaces", stored)
			replacement.custom_aabb = original.custom_aabb
			for key in original.get_meta_list():
				replacement.set_meta(key, original.get_meta(key))
			parts.append({"path": avatar.get_path_to(mesh), "mesh": replacement, "surfaces": surfaces})
	if not surface_count:
		fail("No matching hair surfaces in the existing game avatar.")
		return
	var resource := Resource.new()
	resource.set_meta("source_hash", FileAccess.get_sha256(args[0]))
	resource.set_meta("parts", parts)
	var destination := args[0].get_basename() + ".hair.res"
	if ResourceSaver.save(resource, destination, ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_COMPRESS) != OK:
		fail("Could not save the hair sidecar.")
		return
	print("ACT_HAIR_STAGE_PASS ", surface_count, " ", destination)
	quit()


func material_name(raw: String) -> String:
	var name := raw.trim_suffix(" · Godot")
	var suffix := name.get_extension()
	return name.get_basename() if suffix.length() == 3 and suffix.is_valid_int() else name


func cell(position: Vector3) -> Vector3i:
	return Vector3i((position / CELL).floor())


func min_position(positions: PackedVector3Array) -> Vector3:
	var value := positions[0]
	for p in positions:
		value = value.min(p)
	return value


func prepare_surface(original: ArrayMesh, index: int, reference: Array) -> Dictionary:
	if original.get_blend_shape_count() != 0 or original.surface_get_primitive_type(index) != Mesh.PRIMITIVE_TRIANGLES:
		return {}
	var arrays := original.surface_get_arrays(index)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var ref_positions: PackedVector3Array = reference[Mesh.ARRAY_VERTEX]
	var ref_uv: PackedVector2Array = reference[Mesh.ARRAY_TEX_UV]
	var ref_uv2: PackedVector2Array = reference[Mesh.ARRAY_TEX_UV2]
	var ref_custom: PackedFloat32Array = reference[Mesh.ARRAY_CUSTOM0]
	var offset := min_position(ref_positions) - min_position(positions)
	var buckets := {}
	for i in ref_positions.size():
		var key := cell(ref_positions[i])
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append(i)
	var uv2 := PackedVector2Array()
	var custom := PackedFloat32Array()
	uv2.resize(positions.size())
	custom.resize(positions.size() * 4)
	for i in positions.size():
		var point := positions[i] + offset
		var key := cell(point)
		var best := -1
		var distance := INF
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					for candidate: int in buckets.get(key + Vector3i(x, y, z), []):
						var spatial := point.distance_squared_to(ref_positions[candidate])
						var texture := uv[i].distance_squared_to(ref_uv[candidate])
						if spatial <= POSITION_TOLERANCE_SQ and texture <= UV_TOLERANCE_SQ and spatial + texture < distance:
							distance = spatial + texture
							best = candidate
		if best < 0:
			return {}
		uv2[i] = ref_uv2[best]
		for component in 4:
			custom[4 * i + component] = ref_custom[4 * best + component]
	var replacement := arrays.duplicate()
	replacement[Mesh.ARRAY_TEX_UV2] = uv2
	replacement[Mesh.ARRAY_CUSTOM0] = custom
	var format := (original.surface_get_format(index) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	format |= (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, replacement, [], {}, format)
	if mesh.get_surface_count() != 1:
		return {}
	var check := mesh.surface_get_arrays(0)
	for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_INDEX]:
		if check[channel] != arrays[channel]:
			return {}
	mesh.surface_set_material(0, original.surface_get_material(index))
	mesh.surface_set_name(0, original.surface_get_name(index))
	var stored: Array = mesh.get("_surfaces")
	return stored[0]


func fail(message: String) -> void:
	printerr(message)
	quit(1)
