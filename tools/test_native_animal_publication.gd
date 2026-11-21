extends SceneTree
## Run after publishing the supplied model IDs from Blender, with a test user://.

const Appearance = preload("res://addons/ember_animation/act_preview_bridge.gd")
const Characters = preload("res://scripts/ember_character_library.gd")
const Actors = preload("res://scripts/ember_actor_animations.gd")
const Review = preload("res://addons/animation_workshop/review_set.gd")
const FIELD := preload("res://prefabs/items/field_animal.tscn")
const MAP := "user://native_animal_publication.tscn"
var _errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ids := OS.get_cmdline_user_args()
	if ids.is_empty() or not ProjectSettings.globalize_path("user://").contains("ember-native-animal-qa"):
		printerr("Supply actor IDs with a test user-data root.")
		quit(2)
		return
	var rows := {}
	for item in Actors.entities(): rows[item.id] = item
	var fixture := Node3D.new()
	for index in ids.size():
		var id: String = ids[index]
		if not _check(rows.has(id), "Missing actor " + id): continue
		var entry: Dictionary = rows[id]
		_check(entry.get("act_id", "") == Characters.native_id(entry.model), "Source did not link to the existing actor " + id)
		if id.begins_with("res://content/animals/"):
			var actor := FIELD.instantiate() as CharacterBody3D
			actor.profile = load(id)
			actor.name = "Animal%d" % index
			actor.position = Vector3(index * 2.0 + 1.0, 0.0, index + 3.0)
			fixture.add_child(actor)
			actor.owner = fixture
		else:
			var model := (load(entry.model) as PackedScene).instantiate() as Node3D
			Appearance.apply_native(model, entry.model)
			root.add_child(model)
			await _check_animation(model, model, entry.model, id)
			model.queue_free()
	var saved := PackedScene.new()
	var valid := saved.pack(fixture) == OK and ResourceSaver.save(saved, MAP) == OK
	fixture.free()
	if _check(valid, "Map fixture could not be saved"):
		var opened := ResourceLoader.load(MAP, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		if _check(opened != null, "Map fixture could not be reopened"):
			var world := opened.instantiate() as Node3D
			root.add_child(world)
			current_scene = world
			for index in ids.size():
				var id: String = ids[index]
				if not id.begins_with("res://content/animals/"): continue
				var actor := world.get_node_or_null("Animal%d" % index) as CharacterBody3D
				if not _check(actor != null and actor.profile.resource_path == id, "Reopen changed profile " + id): continue
				_check(actor.position == Vector3(index * 2.0 + 1.0, 0.0, index + 3.0), "Reopen moved " + id)
				var model := actor.get_node("Visual").get_child(0) as Node3D
				await _check_animation(actor, model, rows[id].model, id)
			world.queue_free()
	await process_frame
	print("NATIVE_ANIMAL_PUBLICATION ", "PASS" if _errors.is_empty() else "FAIL", " ", _errors)
	quit(0 if _errors.is_empty() else 1)


func _check_animation(owner: Node, model: Node3D, original_path: String, id: String) -> void:
	var binding: Dictionary = model.get_meta(Appearance.BINDING, {})
	if not _check(not binding.is_empty(), "Published mesh was not used: " + id): return
	var visual := binding.get("visual") as Node3D
	var edited := visual.find_child("QAEditedAnimal", true, false) as MeshInstance3D
	_check(edited != null and edited.skin != null, "Published edit or skin missing: " + id)
	var source := binding.get("source") as Skeleton3D
	var target := Review.skeleton_in(visual)
	var player := Actors.player_in(model)
	var original := (load(original_path) as PackedScene).instantiate()
	var original_player := Actors.player_in(original)
	for clip in original_player.get_animation_list():
		_check(player.has_animation(clip) and player.get_animation(clip) == original_player.get_animation(clip),
			"The original animation resource changed: %s/%s" % [id, clip])
	original.free()
	if not _check(player.has_animation(&"walk"), "Missing walk clip: " + id): return
	if owner is CharacterBody3D: owner.set_physics_process(false)
	player.play(&"walk")
	player.seek(player.get_animation(&"walk").length * 0.37, true)
	player.pause()
	for frame in 4: await process_frame
	var error := 0.0
	for index in source.get_bone_count():
		var second := target.find_bone(source.get_bone_name(index))
		var original_position := source.to_global(source.get_bone_global_pose(index).origin)
		var new_position := target.to_global(target.get_bone_global_pose(second).origin)
		error = maxf(error, original_position.distance_to(new_position))
	_check(error < 0.01, "Published rig drifted while walking: %s (%.5f)" % [id, error])


func _check(ok: bool, error: String) -> bool:
	if not ok:
		_errors.append(error)
		printerr(error)
	return ok
