@tool
extends RefCounted
## The project catalogue shared by ACT and the NPC card/animation editors.

const ROOT := "res://content/characters/act"
const CARDS := "res://content/characters/civilians"


static func valid_id(id: String) -> bool:
	return not id.is_empty() and id.length() <= 64 and ("x" + id).is_valid_identifier() and id == id.to_lower()


static func read(id: String) -> Dictionary:
	if not valid_id(id): return {}
	var path := ROOT.path_join(id).path_join("character.json")
	if not FileAccess.file_exists(path): return {}
	var record: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not record is Dictionary or record.get("version") != 1 or record.get("id") != id:
		return {}
	var title: Variant = record.get("name")
	if not title is String or title.strip_edges().is_empty() or record.get("rig") not in ["vroid", "native"]:
		return {}
	return record


static func entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(ROOT): return result
	for id in DirAccess.get_directories_at(ROOT):
		var record := read(id)
		if not record.is_empty(): result.append(record)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
	return result


static func source_path(id: String) -> String:
	if not valid_id(id): return ""
	var linked: String = read(id).get("source", "")
	if linked.is_empty(): return ROOT.path_join(id).path_join("source/character.blend")
	if linked.is_absolute_path(): return ProjectSettings.globalize_path(linked)
	return ProjectSettings.globalize_path("res://").path_join(linked).simplify_path()


static func appearance_path(id: String) -> String:
	return ROOT.path_join(id).path_join("appearance.scn") if valid_id(id) else ""


static func actor_id(id: String) -> String:
	return id if read(id).get("kind") == "hero" else "civilian/act/" + id


static func publication(actor: String, model: String) -> Dictionary:
	var entry := read(actor)
	if entry.is_empty() and valid_id(actor) and FileAccess.file_exists(appearance_path(actor)):
		return {"path": appearance_path(actor), "parts": []}
	if entry.get("model", "") != model or entry.get("kind") != "hero": return {}
	return {"path": appearance_path(actor), "parts": entry.get("appearance_parts", {}).keys()}


static func by_model(model: String) -> Dictionary:
	if model.is_empty(): return {}
	for entry in entries():
		if entry.get("model", "") == model or appearance_path(entry.id) == model: return entry
	return {}


static func card_path(id: String) -> String:
	return CARDS.path_join(id + ".tres") if valid_id(id) else ""


static func native_id(model: String) -> String:
	return "native_" + model.sha256_text().left(24) if not model.is_empty() else ""


static func native_seed_path(id: String) -> String:
	return ROOT.path_join(id).path_join("source/opening.glb") if valid_id(id) else ""


static func prepare_native(model_path: String, title: String) -> Error:
	if not ResourceLoader.exists(model_path, "PackedScene"): return ERR_FILE_NOT_FOUND
	var id := native_id(model_path)
	if not read(id).is_empty():
		if FileAccess.file_exists(source_path(id)) or FileAccess.file_exists(native_seed_path(id)): return OK
	var model := (load(model_path) as PackedScene).instantiate() as Node3D
	if model == null: return ERR_INVALID_DATA
	if model.find_children("*", "Skeleton3D", true, false).size() != 1:
		model.free()
		return ERR_UNAVAILABLE
	model.transform = Transform3D.IDENTITY
	for node in model.find_children("*", "", true, false):
		if node is AnimationPlayer or node is AnimationTree:
			node.free()
		else:
			node.owner = model
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var seed := native_seed_path(id)
	var directory := seed.get_base_dir()
	var error := DirAccess.make_dir_recursive_absolute(directory)
	if error == OK:
		var marker := FileAccess.open(directory.path_join(".gdignore"), FileAccess.WRITE)
		if marker == null: error = FileAccess.get_open_error()
		else: marker.close()
	if error == OK: error = document.append_from_scene(model, state)
	var pending := directory.path_join("opening-%s.glb" % OS.get_process_id())
	if error == OK: error = document.write_to_filesystem(state, pending)
	model.free()
	if error == OK: error = DirAccess.rename_absolute(pending, seed)
	if error != OK:
		if FileAccess.file_exists(pending): DirAccess.remove_absolute(pending)
		return error
	var path := directory.get_base_dir().path_join("character.json")
	var file := FileAccess.open(path + ".pending", FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"version": 1, "id": id, "name": title, "rig": "native", "model": model_path}, "\t"))
	file.close()
	return DirAccess.rename_absolute(path + ".pending", path)
