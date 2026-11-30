extends SceneTree
## Validate a Blender export before replacing the model used by the project's NPC card.

const Characters = preload("res://scripts/ember_character_library.gd")
const Actors = preload("res://scripts/ember_actor_animations.gd")
const Card = preload("res://scripts/ember_civilian_card.gd")
const Appearance = preload("res://addons/ember_animation/act_preview_bridge.gd")
const Review = preload("res://addons/animation_workshop/review_set.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--catalog":
		var file := FileAccess.open(args[1], FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(Actors.entities()))
			file.close()
		quit(0 if file != null else 1)
		return
	if args.size() == 3 and args[0] == "--native-source":
		var result := FileAccess.open(args[2], FileAccess.WRITE)
		var error := ERR_DOES_NOT_EXIST
		var id := ""
		for entry in Actors.entities():
			if entry.id != args[1] or not entry.has("native_id"): continue
			error = Characters.prepare_native(entry.model, entry.name)
			id = entry.native_id
			break
		if result != null:
			result.store_string(JSON.stringify({"id": id, "error": error_string(error)}))
			result.close()
		quit(0 if error == OK and result != null else 1)
		return
	if args.size() != 4:
		quit(2)
		return
	var error := publish(args[0], args[1], args[2])
	var result := FileAccess.open(args[3], FileAccess.WRITE)
	if result != null:
		result.store_string(JSON.stringify({"error": error}))
	quit(0 if error.is_empty() and result != null else 1)


static func publish(id: String, candidate: String, source_hash: String) -> String:
	var record := Characters.read(id)
	var source := Characters.source_path(id)
	if record.is_empty() or source_hash.is_empty() or FileAccess.get_sha256(source) != source_hash:
		return "Авторский файл изменился. Сохрани и опубликуй персонажа ещё раз."
	var destination := Characters.appearance_path(id)
	var native: bool = record.rig == "native"
	var card_path := Characters.card_path(id) if not native and record.get("kind") != "hero" else ""
	var card := ResourceLoader.load(card_path, "", ResourceLoader.CACHE_MODE_IGNORE) as Card if not card_path.is_empty() and ResourceLoader.exists(card_path) else null
	if card != null and (not card.act_character or card.civilian_id != id or card.model == null
			or card.model.resource_path != destination):
		return "Игровая карточка уже принадлежит другому персонажу."
	var visual := Appearance.load_visual(candidate)
	if visual == null: return "Не удалось прочитать модель и скелет из ACT."
	var model: String = record.get("model", Actors.HOSHI_MODEL)
	var stock := load(model) as PackedScene if ResourceLoader.exists(model) else null
	var base := stock.instantiate() if stock != null else null
	var matches := []
	if base != null:
		var source_rig := Review.skeleton_in(base)
		var target_rig := Review.skeleton_in(visual)
		matches = Appearance.native_links(base, visual, source_rig, target_rig) if native else Appearance.bone_matches(source_rig, target_rig)
	if base != null: base.free()
	if matches.is_empty():
		visual.free()
		return "Имена, иерархия или исходное положение костей изменились. Предыдущая модель сохранена." if native else "Скелет модели несовместим с общим скелетом VRoid в Ember."
	if visual.find_children("*", "MeshInstance3D", true, false).is_empty():
		visual.free()
		return "В модели нет видимой геометрии."
	if native and (visual.find_children("*", "Skeleton3D", true, false).size() != 1
			or not visual.find_children("*", "MeshInstance3D", true, false).any(func(mesh): return mesh.skin != null)):
		visual.free()
		return "Опубликуй модель с одним игровым скелетом и привязанными к нему мешами."
	var parts: Dictionary = record.get("appearance_parts", {})
	if not parts.is_empty():
		var actual := {}
		for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
			var label: String = mesh.get_meta("extras", {}).get("ember_appearance_part", "")
			if label not in parts or label in actual:
				visual.free()
				return "Обновление внешности содержит лишнюю или повторяющуюся деталь. Игровой костюм сохранён."
			actual[label] = true
		if actual.size() != parts.size():
			visual.free()
			return "В обновлении не хватает одной из деталей внешности. Игровой костюм сохранён."
	if record.get("kind") == "hero":
		visual.set_meta("ember_source_model", model)
		visual.set_meta("ember_replace_parts", parts.keys())
	if native:
		visual.set_meta("ember_source_model", model)
		visual.set_meta("ember_native_rig", true)
	visual.set_meta("ember_author_source_sha256", source_hash)
	var scene := PackedScene.new()
	var error := scene.pack(visual)
	visual.free()
	if error != OK: return error_string(error)
	var pending := destination.get_base_dir().path_join(".%s.scn" % OS.get_process_id())
	error = ResourceSaver.save(scene, pending, ResourceSaver.FLAG_COMPRESS)
	if error == OK and FileAccess.get_sha256(source) != source_hash:
		DirAccess.remove_absolute(pending)
		return "Авторский файл изменился во время публикации. Опубликуй новую версию."
	if error == OK: error = Appearance.publish(pending, destination)
	if error != OK:
		DirAccess.remove_absolute(pending)
		return "Не удалось сохранить модель: " + error_string(error)
	if card == null and not card_path.is_empty():
		card = Card.new()
		card.civilian_id = id
		card.display_name = record.name
		card.act_character = true
		card.model = ResourceLoader.load(destination, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
		error = DirAccess.make_dir_recursive_absolute(Card.ROOT)
		if error == OK and card.model != null: error = ResourceSaver.save(card, card_path)
		elif error == OK: error = ERR_FILE_CORRUPT
		if error != OK: return "Модель сохранена. Не удалось создать игровую карточку: " + error_string(error)
	return ""
