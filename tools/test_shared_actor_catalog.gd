extends "res://tools/animation_workshop.gd"
## Run with both hero appearance publications available, optionally with --island.

const ActorCatalog = preload("res://scripts/ember_actor_animations.gd")
const Characters = preload("res://scripts/ember_character_library.gd")
const Appearance = preload("res://addons/ember_animation/act_preview_bridge.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var rows := {}
	for entry in ActorCatalog.entities():
		_check(not rows.has(entry.id), "Duplicate actor ID " + entry.id)
		rows[entry.id] = entry
	for unit in EmberCombatUnitCatalog.resources():
		_check(rows.has(unit.unit_id) and rows[unit.unit_id].definition == unit.resource_path,
			"Combat owner missing: " + unit.unit_id)
	for file in ResourceLoader.list_directory("res://content/animals"):
		if file.get_extension() != "tres": continue
		var path := "res://content/animals".path_join(file)
		_check(rows.has(path) and not ActorCatalog.slots_for(rows[path]).is_empty(), "Animal slots missing: " + path)
	for id in ["mira", "protagonist"]:
		if not _check(rows.has(id), "Hero missing: " + id): continue
		var entry: Dictionary = rows[id]
		_check(FileAccess.file_exists(Characters.source_path(id)), "Blender source missing: " + id)
		_check(entry.act_id == id and ActorCatalog.default_clip(entry, "idle").has("clip"), "Hero changed animation identity: " + id)
		var model := (load(entry.model) as PackedScene).instantiate() as Node3D
		var animation := ActorCatalog.player_in(model)
		var before := animation.get_animation_list()
		var visual := Appearance.load_visual(entry.appearance)
		if _check(visual != null, "Publication missing: " + id):
			_check(visual.get_meta("ember_source_model", "") == entry.model, "Publication lost its target model: " + id)
			_check(Appearance.attach(model, visual, null, [], entry.appearance_parts), "Could not bind publication: " + id)
			_expect_parts(model, id, entry.appearance_parts)
			_check(animation.get_animation_list() == before, "Placement update altered clips: " + id)
			if visual.get_parent() == null: visual.free()
		model.free()
	if "--island" in OS.get_cmdline_user_args() and _failures.is_empty(): await _verify_island(rows)
	print("SHARED_ACTOR_CATALOG ", "PASS" if _failures.is_empty() else "FAIL", " ", rows.size(), " entries ", _failures)
	quit(0 if _failures.is_empty() else 1)


func _verify_island(rows: Dictionary) -> void:
	var world := await open_review_world("shared-actor-catalog-test")
	if not _check(world != null, "Island did not start"): return
	var attached := {}
	for frame in 120:
		await create_timer(0.04).timeout
		for node in world.find_children("*", "", true, false):
			var script: Script = node.get_script()
			if script == null or script.resource_path != "res://scripts/ember_hoshi_visual.gd": continue
			var avatar := node.get("avatar") as Node3D
			if avatar == null or not avatar.has_meta(Appearance.BINDING): continue
			for id in ["mira", "protagonist"]:
				if avatar.scene_file_path == rows[id].model: attached[id] = avatar
		if attached.size() == 2: break
	for id in ["mira", "protagonist"]:
		if _check(attached.has(id), "Published hero appearance not bound on the island: " + id):
			_expect_parts(attached[id], id, rows[id].appearance_parts)


func _expect_parts(model: Node3D, id: String, parts: Array) -> void:
	var binding: Dictionary = model.get_meta(Appearance.BINDING, {})
	var originals: Dictionary = binding.get("visibility", {})
	if not _check(not originals.is_empty(), "No base meshes replaced: " + id): return
	var published: Node3D = binding.visual
	_check(published.get_meta("ember_author_source_sha256", "") == FileAccess.get_sha256(Characters.source_path(id)),
		"Publication differs from the saved Blender source: " + id)
	var hidden: Array = originals.keys().map(func(mesh): return String(mesh.name))
	for mesh: MeshInstance3D in binding.base_meshes:
		var replaced: bool = parts.is_empty() or String(mesh.name) in parts
		_check(originals.has(mesh) == replaced and (not replaced or not mesh.visible),
			"Unexpected base visibility: %s / %s" % [id, mesh.name])
	if not parts.is_empty():
		hidden.sort()
		var expected := parts.duplicate()
		expected.sort()
		_check(hidden == expected, "Part selection changed: " + id)
		return
	var required := ["Мира · Короткий жакет", "Мира · Верхняя синяя юбка", "Мира · Нижняя юбка со складками"] if id == "mira" else ["Кай A · Распашная рубашка", "Кай A · Бордовый шарф", "Кай A · Перчатка Л", "03 · Укороченные брюки"]
	for label: String in required:
		var garment := published.find_child(label, true, false) as MeshInstance3D
		_check(garment != null and garment.visible and garment.mesh != null and garment.skin != null
			and garment.get_node_or_null(garment.skeleton) is Skeleton3D,
			"Published costume missing its skinned garment: %s / %s" % [id, label])



func _check(ok: bool, message: String) -> bool:
	if not ok:
		_failures.append(message)
		printerr(message)
	return ok
