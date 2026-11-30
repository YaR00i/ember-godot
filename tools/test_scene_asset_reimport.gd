extends SceneTree
## Run ONLY in an isolated project: seed -> native editor import -> author ->
## native editor reimport -> verify. Exercises real imported GLB dependencies.
const Library = preload("res://addons/ember_import/ember_scene_asset_library.gd")
const SOURCE := "res://content/mesh_models/reimport_probe/source.glb"
const WRAPPER := "res://prefabs/imported/reimport_probe.tscn"
const MAP := "res://probe_map.tscn"

func _init() -> void:
	_run.call_deferred()

func _export(path: String, size: float, name := "Body") -> void:
	var model := Node3D.new()
	model.name = "Model"
	var mesh := MeshInstance3D.new()
	mesh.name = name
	var box := BoxMesh.new()
	box.size = Vector3.ONE * size
	mesh.mesh = box
	model.add_child(mesh)
	mesh.owner = model
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	assert(document.append_from_scene(model, state) == OK)
	assert(document.write_to_filesystem(state, path) == OK)
	model.free()

func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	assert(arguments.size() == 1, "Use seed, author or verify in an isolated project")
	match arguments[0]:
		"seed":
			_export("user://source_v1.glb", 1.0)
			assert(Library.copy_glb("user://source_v1.glb", SOURCE).ok)
		"author":
			assert(Library.register_scene(SOURCE, "reimport_probe").ok)
			var wrapper: Node3D = load(WRAPPER).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
			var mesh := wrapper.get_node("Source/Body") as MeshInstance3D
			assert(mesh != null)
			var material := StandardMaterial3D.new()
			material.albedo_color = Color.MAGENTA
			mesh.material_override = material
			mesh.position = Vector3(0.25, 0.5, 0.75)
			var attachment := Node3D.new()
			attachment.name = "AuthoredAttachment"
			wrapper.add_child(attachment)
			attachment.owner = wrapper
			var authored := PackedScene.new()
			assert(authored.pack(wrapper) == OK)
			assert(ResourceSaver.save(authored, WRAPPER) == OK)
			wrapper.free()
			var map := Node3D.new()
			map.name = "Map"
			var placed := (ResourceLoader.load(WRAPPER, "", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
			map.add_child(placed)
			placed.owner = map
			placed.position = Vector3(4, 5, 6)
			placed.scale = Vector3(16, 12, 20)
			var scene := PackedScene.new()
			assert(scene.pack(map) == OK)
			assert(ResourceSaver.save(scene, MAP) == OK)
			map.free()
			var before := FileAccess.get_sha256(WRAPPER)
			assert(Library.register_scene(SOURCE, "reimport_probe").existing)
			assert(FileAccess.get_sha256(WRAPPER) == before)
			_export("user://renamed.glb", 2.0, "Renamed")
			var source_before := FileAccess.get_sha256(SOURCE)
			assert(not Library.copy_glb("user://renamed.glb", SOURCE, true).ok)
			assert(FileAccess.get_sha256(SOURCE) == source_before)
			var corrupt := FileAccess.open("user://corrupt.glb", FileAccess.WRITE)
			corrupt.store_string("invalid"); corrupt.close()
			assert(not Library.copy_glb("user://corrupt.glb", SOURCE, true).ok)
			assert(FileAccess.get_sha256(SOURCE) == source_before)
			_export("user://source_v2.glb", 2.0)
			assert(Library.copy_glb("user://source_v2.glb", SOURCE, true).ok)
			assert(FileAccess.get_sha256(WRAPPER) == before)
		"verify":
			var map: Node3D = load(MAP).instantiate()
			var placed := map.get_child(0) as Node3D
			assert(placed.position == Vector3(4, 5, 6))
			assert(placed.scale == Vector3(16, 12, 20))
			assert(placed.has_node("AuthoredAttachment"))
			var mesh := placed.get_node("Source/Body") as MeshInstance3D
			assert(mesh.mesh.get_aabb().size.is_equal_approx(Vector3.ONE * 2.0))
			assert(mesh.position == Vector3(0.25, 0.5, 0.75))
			assert(mesh.material_override.albedo_color == Color.MAGENTA)
			assert(placed.scene_file_path == WRAPPER)
			map.free()
		_:
			assert(false, "Unknown phase")
	print("SCENE_ASSET_REIMPORT_", arguments[0].to_upper(), "_PASS")
	quit()
