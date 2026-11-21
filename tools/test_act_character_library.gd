extends SceneTree
## Run after publishing an ordinary and a custom-outfit ACT fixture.

const Catalog = preload("res://addons/ember_animation/ember_animation_catalog.gd")
const Characters = preload("res://scripts/ember_character_library.gd")
const Actors = preload("res://scripts/ember_actor_animations.gd")
const Placement = preload("res://addons/ember_import/ember_native_actor_placement.gd")
const ACT = preload("res://addons/ember_animation/act_preview_bridge.gd")
const MAP := "user://act_character_test_map.tscn"
const ASSIGNMENTS := "user://act_character_test_slots.tres"

var _errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [3, 4] or not ProjectSettings.globalize_path("user://").contains("ember-act-test"):
		printerr("Pass stock id, outfit id and outfit node name, optionally followed by reopen, with isolated user data.")
		quit(2)
		return
	ProjectSettings.set_setting("ember/animation_assignments_path", ASSIGNMENTS)
	var ids := args.slice(0, 2)
	var custom_mesh := args[2]
	var reopen := args.size() == 4 and args[3] == "reopen"
	var catalogue := Catalog.new()
	root.add_child(catalogue)
	await process_frame
	var desk = catalogue._actor_desk
	desk.storage_path = ASSIGNMENTS
	desk.start()
	var cards := Placement.library(false)
	var scene := Node3D.new()
	var props := Node3D.new()
	props.name = "Props"
	scene.add_child(props)
	props.owner = scene
	for index in ids.size():
		var id: String = ids[index]
		var actor_id := Characters.actor_id(id)
		var card_index := cards.find_custom(func(card): return card.has("civilian") and card.civilian.civilian_id == id)
		var entry := -1
		for i in desk.entity_picker.item_count:
			if desk.entity_picker.get_item_metadata(i).id == actor_id:
				entry = i
				break
		if not _check(card_index >= 0 and entry >= 0, "Character missing from animation or map library: " + id):
			continue
		desk.entity_picker.select(entry)
		desk._choose_actor(entry)
		var scene_path: String = desk.entity.appearance
		_check(scene_path == Characters.appearance_path(id), "Editor lost the published model path")
		var animation: AnimationPlayer = catalogue._review_motion
		if _check(is_instance_valid(animation), "Published actor did not animate in the catalog"):
			var appearance: Node = animation.get_parent().get_meta("act_preview_visual", null)
			_check(appearance != null, "Catalog showed stock art in place of ACT")
			if appearance != null and index == 1:
				_check(appearance.find_child(custom_mesh, true, false) != null, "Custom outfit missing in the animation editor")
		var baseline := Actors.stock_reference(desk.entity, &"idle_alt")
		if not reopen:
			desk._change(baseline)
			desk.history.undo()
			_check(not desk.has_changes(), "Undo did not restore the saved slot")
			desk.history.redo()
			_check(desk.has_changes(), "Redo did not restore the changed slot")
			desk.discard_assignments()
			_check(not desk.has_changes(), "Discard kept the modified slot")
			desk._change(baseline)
			desk.save_assignments()
		var replay := Actors.read(ASSIGNMENTS)
		_check(replay.choice(actor_id, desk.slot).get("clip") == "idle_alt", "Slot was not saved under the shared actor ID")
		if not reopen:
			var npc := Placement.create(cards[card_index])
			npc.position = Vector3(index * 1.15, 0.0, 0.0)
			props.add_child(npc)
			_own(npc, scene)
	if not reopen:
		var packed := PackedScene.new()
		_check(packed.pack(scene) == OK and ResourceSaver.save(packed, MAP) == OK, "Map save failed")
	scene.free()
	catalogue.queue_free()
	await process_frame
	var saved := ResourceLoader.load(MAP, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not _check(saved != null, "Could not reopen the saved map"):
		_finish()
		return
	var world := saved.instantiate() as Node3D
	root.add_child(world)
	current_scene = world
	var placed := world.get_node("Props").get_children()
	_check(placed.size() == 2, "Saved map lost NPC placements")
	for frame in 300:
		if placed.all(func(npc): return is_instance_valid(npc._hoshi_visual)):
			break
		await create_timer(0.033).timeout
	for index in placed.size():
		var npc = placed[index]
		var id: String = ids[index]
		_check(npc.civilian_card.civilian_id == id, "Reopen changed the NPC's stable ID")
		if not _check(is_instance_valid(npc._hoshi_visual), "Runtime could not bind the animated NPC"):
			continue
		var visual: Node = npc._hoshi_visual.avatar.get_meta("act_preview_visual", null)
		_check(visual != null, "Reopened runtime still showed the stock model")
		if visual != null and index == 1:
			var cloth := visual.find_child(custom_mesh, true, false) as MeshInstance3D
			_check(cloth != null and cloth.skin != null, "Custom garment lost its mesh or skin after reopening")
	world.queue_free()
	await process_frame
	_finish()


func _own(node: Node, owner: Node) -> void:
	node.owner = owner
	for child in node.get_children():
		_own(child, owner)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_errors.append(message)
		printerr(message)
	return condition


func _finish() -> void:
	print("ACT_CHARACTER_LIBRARY ", "PASS" if _errors.is_empty() else "FAIL", " ", _errors)
	quit(0 if _errors.is_empty() else 1)
