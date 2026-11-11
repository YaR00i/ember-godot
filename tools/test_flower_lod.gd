extends SceneTree
## Inspect the actual native LOD buffers used by both the editor and the game.
const Cover = preload("res://scripts/ember_flowered_grass.gd")
var errors: Array[String] = []
var checked := 0

func check(ok: bool, label: String) -> void:
	if not ok: errors.append(label)

func _initialize() -> void:
	for entry in Cover.SETS:
		var pattern: Resource = load(entry[1])
		for growth in [0, 1]:
			var mesh := Cover.mesh(pattern, growth)
			var arrays := mesh.surface_get_arrays(0)
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var centres: Array[int] = []
			var base_head_indices := 0
			for i in uv.size():
				if uv[i].distance_to(Vector2(.75, .5)) < .0001: centres.append(i)
			for index in arrays[Mesh.ARRAY_INDEX]:
				if uv[index].x > .50001: base_head_indices += 1
			var surface := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
			var lods: Array = surface.get("lods", [])
			if growth == 0: check(not lods.is_empty(), str(entry[0]) + " retains distance LOD")
			for lod: Dictionary in lods:
				var bytes: PackedByteArray = lod.index_data
				var width := 2 if uv.size() <= 65536 else 4
				var seen := {}
				var head_indices := 0
				for offset in range(0, bytes.size(), width):
					var index := bytes.decode_u16(offset) if width == 2 else bytes.decode_u32(offset)
					seen[index] = true
					if uv[index].x > .50001: head_indices += 1
				var label := "%s growth=%d lod=%s" % [entry[0], growth, lod.edge_length]
				for centre in centres: check(seen.has(centre), label + " keeps every flower centre")
				if centres.is_empty(): check(head_indices >= base_head_indices, label + " keeps all crossed wheat ears")
				check(head_indices > 0, label + " has heads, not bare stems")
				check(bytes.size() / width < (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), label + " reduces geometry")
				checked += 1
	print("FLOWER_LOD ", JSON.stringify({"checked": checked, "errors": errors}))
	quit(0 if errors.is_empty() else 1)
