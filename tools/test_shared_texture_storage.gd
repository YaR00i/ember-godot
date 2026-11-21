extends SceneTree
const Storage = preload("res://scripts/ember_shared_texture_storage.gd")
var failures: Array[String] = []
func _initialize() -> void: run.call_deferred()
func check(condition: bool, message: String) -> void:
	if not condition: failures.append(message); push_error(message)
func fingerprint(image: Image) -> String:
	return (var_to_bytes([image.get_width(), image.get_height(), image.get_format(), image.has_mipmaps()]) + image.get_data()).hex_encode().sha256_text()
func run() -> void:
	if DisplayServer.get_name() == "headless": quit(2); return
	var directory := "user://shared-texture-test-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var art := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	art.fill(Color(0.13, 0.42, 0.81, 0.37)); art.generate_mipmaps()
	var table := Image.create(128, 128, false, Image.FORMAT_RGBAF)
	table.fill(Color(-0.5, 1.7, 0.125, 1.0))
	var shader := Shader.new()
	shader.code = "shader_type spatial; uniform sampler2D art; uniform sampler2D table; void fragment(){ALBEDO=texture(art,UV).rgb;}"
	var paths: Array[String] = []
	for name in ["a", "b"]:
		var material := ShaderMaterial.new(); material.shader = shader
		material.set_shader_parameter("art", ImageTexture.create_from_image(art))
		material.set_shader_parameter("table", ImageTexture.create_from_image(table))
		var node := MeshInstance3D.new(); node.mesh = QuadMesh.new(); node.material_override = material
		var packed := PackedScene.new(); check(packed.pack(node) == OK, "fixture pack"); node.free()
		var path := directory.path_join(name + ".tscn"); paths.append(path)
		var prepared := Storage.prepare(packed, path, {"": ["art"]})
		check(prepared.error == OK and prepared.textures == 2 and prepared.shared == 1, "both generic nested textures published")
		check(ResourceSaver.save(packed, path) == OK, "save external references")
		var again := Storage.prepare(packed, path, {"": ["art"]})
		check(again.error == OK and again.changed == 0 and again.created == 0, "unchanged publication is idempotent")
		check(not '[sub_resource type="Image"' in FileAccess.get_file_as_string(path), "no embedded bitmap in text scene")
	var a := (load(paths[0]) as PackedScene).instantiate() as MeshInstance3D
	var b := (load(paths[1]) as PackedScene).instantiate() as MeshInstance3D
	var ma := a.material_override as ShaderMaterial; var mb := b.material_override as ShaderMaterial
	var shared_a := ma.get_shader_parameter("art") as ImageTexture
	var shared_b := mb.get_shader_parameter("art") as ImageTexture
	var owned_a := ma.get_shader_parameter("table") as ImageTexture
	var owned_b := mb.get_shader_parameter("table") as ImageTexture
	check(shared_a == shared_b, "identical declared artwork is one Resource across assets")
	check(owned_a != owned_b, "identical editable tables retain separate owners")
	check(fingerprint(shared_a.get_image()) == fingerprint(art), "art pixels alpha and all mip levels exact")
	check(fingerprint(owned_a.get_image()) == fingerprint(table), "float table exact, including negative values")
	var old_private_path := owned_a.resource_path
	var old_private_bytes := FileAccess.get_file_as_bytes(old_private_path)
	table.fill(Color(0.75, 0.25, 0.5, 1.0)); owned_a.update(table)
	check(fingerprint(owned_b.get_image()) != fingerprint(table), "editing table A never edits B")
	var independent := shared_a.duplicate() as ImageTexture; independent.resource_path = ""
	var edited_art := art.duplicate() as Image; edited_art.fill(Color(0.8, 0.2, 0.4, 0.6)); edited_art.generate_mipmaps()
	independent.update(edited_art); ma.set_shader_parameter("art", independent)
	check(fingerprint(shared_b.get_image()) == fingerprint(art), "make-unique artwork edit isolates other asset")
	var edited := PackedScene.new(); a.scene_file_path = ""; check(edited.pack(a) == OK, "edited fixture pack")
	check(Storage.prepare(edited, paths[0], {"": ["art"]}).error == OK, "republish edited textures")
	check(ResourceSaver.save(edited, paths[0]) == OK, "save edited fixture")
	var reopened := (ResourceLoader.load(paths[0], "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene).instantiate() as MeshInstance3D
	var reloaded := reopened.material_override as ShaderMaterial
	check(fingerprint(reloaded.get_shader_parameter("art").get_image()) == fingerprint(edited_art), "edited artwork save/reopen exact")
	check(fingerprint(reloaded.get_shader_parameter("table").get_image()) == fingerprint(table), "live table update save/reopen exact")
	check(FileAccess.get_file_as_bytes(old_private_path) == old_private_bytes, "previous payload remains immutable for Undo/references")
	var mixed_paths: Array[String] = []
	for name in ["mixed-a", "mixed-b"]:
		var mixed := ShaderMaterial.new(); mixed.shader = shader
		var alias := ImageTexture.create_from_image(art)
		mixed.set_shader_parameter("art", alias); mixed.set_shader_parameter("table", alias)
		var path := directory.path_join(name + ".tres")
		check(Storage.prepare(mixed, path, {"": ["art"]}).shared == 0, "editable alias prevents accidental static sharing")
		check(mixed.get_shader_parameter("art") == mixed.get_shader_parameter("table"), "within-asset alias preserved")
		mixed_paths.append(mixed.get_shader_parameter("art").resource_path)
	check(mixed_paths[0] != mixed_paths[1], "mixed alias is not shared between assets")
	a.free(); b.free(); reopened.free()
	print("SHARED_TEXTURE_STORAGE ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)
