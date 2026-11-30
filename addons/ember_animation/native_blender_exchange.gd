@tool
extends RefCounted
## Blender exchange for the clip selected on Godot's native AnimationPlayer timeline.

const Exchange = preload("res://addons/animation_workshop/exchange.gd")
const Profile = preload("res://addons/animation_workshop/profile.gd")
const Characters = preload("res://scripts/ember_character_library.gd")
const DEFAULT_BLENDER := "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe"

static func selection(player: AnimationPlayer, scene: Node) -> Dictionary:
	var assigned := String(player.assigned_animation)
	if assigned.is_empty() or not player.has_animation(assigned):
		return {"error": "Выбери клип на нижней шкале «Анимация»."}
	var parts := assigned.split("/", false, 1)
	var library_key := StringName(parts[0] if parts.size() > 1 else "")
	var clip_id := StringName(parts[-1])
	var library := player.get_animation_library(library_key)
	var original := player.get_animation(assigned)
	var avatar := player.get_node_or_null(player.root_node)
	if avatar == null:
		return {"error": "У AnimationPlayer не найдена корневая сцена анимации."}
	var skeletons := avatar.find_children("*", "Skeleton3D", true, false)
	if avatar is Skeleton3D:
		skeletons.push_front(avatar)
	if skeletons.size() != 1:
		return {"error": "Для обмена выбери AnimationPlayer с одним скелетом в его корневой сцене."}
	var skeleton: Skeleton3D = skeletons[0]
	var has_bones := false
	for track in original.get_track_count():
		if Exchange.bone_track(original, track, skeleton, avatar):
			has_bones = true
			break
	if not has_bones:
		return {"error": "В клипе нет ключей костей. Добавь их на шкале Godot перед экспортом."}
	var file := external_library_path(library)
	var scene_path := scene.scene_file_path if scene != null else ""
	if file.is_empty() and not scene_path.get_extension() in ["scn", "tscn"]:
		return {"error": "Сохрани редактируемую сцену или библиотеку .tres/.res и снова выбери клип."}
	if file.is_empty() and not library.is_built_in():
		return {"error": "Библиотека подключена из импортированного файла. Сохрани её как .tres/.res в проекте."}
	var owner_scene := library.resource_path.get_slice("::", 0)
	if file.is_empty() and not owner_scene.is_empty() and owner_scene != scene_path:
		return {"error": "Открой исходную сцену, которой принадлежит встроенная библиотека: " + owner_scene}
	var node_key := String(scene.get_path_to(player)) if scene != null else String(player.get_path())
	var identity := JSON.stringify([file, scene_path, node_key, assigned, Exchange.clip_revision(original,skeleton,library)]).sha256_text()
	var directory := ProjectSettings.globalize_path(Exchange.WORK_DIR.path_join("editor").path_join(identity))
	return {"error": "", "player": player, "skeleton": skeleton, "library": library, "id": clip_id,
		"original": original, "at":player.current_animation_position, "model": avatar.scene_file_path if not avatar.scene_file_path.is_empty() else scene_path, "file": file, "directory": directory}

static func external_library_path(library: AnimationLibrary) -> String:
	if library == null or library.is_built_in():
		return ""
	var path := library.resource_path
	if path.begins_with("res://") and path.get_extension() in ["tres", "res"] and FileAccess.file_exists(path):
		return path
	return ""

static func prepare_clip(selected: Dictionary) -> String:
	var directory: String = selected.directory
	var source := directory.path_join("source.glb")
	if FileAccess.file_exists(directory.path_join("clip.blend")) and FileAccess.file_exists(source):
		return ""
	var error := DirAccess.make_dir_recursive_absolute(directory)
	if error == OK:
		var library := selected.get("library") as AnimationLibrary
		var profile_library := library if library != null and not Profile.read(library).is_empty() else null
		error = Exchange.export_player_clip(selected.player, selected.skeleton, selected.original, selected.id, source, profile_library)
	return "" if error == OK else "Не удалось подготовить клип для Blender (%s)." % error_string(error)

static func clip_args(source: String, blend: String, output: String, record: Dictionary, at: float = 0.0, capture: bool = true) -> PackedStringArray:
	if record.get("rig") == "vroid":
		var authored := ProjectSettings.globalize_path(Characters.source_path(record.id))
		if FileAccess.file_exists(authored):
			return PackedStringArray(["act-clip", authored, blend, source, output,
				ProjectSettings.globalize_path("res://addons/animation_workshop/pose_controls.py"), str(at),"bindings" if capture else "clip-only"])
	return PackedStringArray([source,blend,output]) if capture else PackedStringArray(["model-clip",source,blend,output,"clip-only"])

static func start_blender(selected: Dictionary) -> String:
	var config := ConfigFile.new()
	config.load(Profile.USER_DIR.path_join("tools.cfg"))
	var blender: String = config.get_value("blender", "executable", DEFAULT_BLENDER)
	if not FileAccess.file_exists(blender):
		return "Укажи Blender кнопкой «Путь к Blender…» на вкладке «Анимации»."
	var error := prepare_clip(selected)
	if not error.is_empty():
		return error
	var folder: String = selected.directory
	var record: Dictionary = selected.get("record",Characters.by_model(selected.get("model","")))
	var args := PackedStringArray(["--python", ProjectSettings.globalize_path(Exchange.HELPER),"--"])
	args.append_array(clip_args(folder.path_join("source.glb"),folder.path_join("clip.blend"),folder.path_join("return.glb"),record,selected.get("at",0.0),selected.get("capture",true)))
	var pid := OS.create_process(blender,args)
	return "" if pid > 0 else "Blender не запустился."

static func review_job_file(model_dir: String, library_path: String, clip_id: StringName) -> String:
	return model_dir.path_join("review-" + JSON.stringify([library_path, String(clip_id)]).sha256_text() + ".session")

static func store_review_job(file: String, job: Dictionary) -> Error:
	var pending := file + ".%d.tmp" % OS.get_process_id()
	var stream := FileAccess.open(pending, FileAccess.WRITE)
	if stream == null: return FileAccess.get_open_error()
	stream.store_var(job)
	var error := stream.get_error()
	stream.close()
	if error == OK: error = DirAccess.rename_absolute(pending, file)
	if error != OK: DirAccess.remove_absolute(pending)
	return error

static func load_review_job(file: String) -> Dictionary:
	if not FileAccess.file_exists(file): return {}
	var stream := FileAccess.open(file, FileAccess.READ)
	var value: Variant = stream.get_var() if stream != null else null
	return value if value is Dictionary else {}

static func saved_act_scene(directory: String) -> String:
	var found := ""
	for name in DirAccess.get_files_at(directory):
		if name.begins_with("pose-") and name.ends_with(".blend"):
			if not found.is_empty(): return ""
			found = directory.path_join(name)
	return found

static func ready_return(path: String, blend: String, revision: String) -> bool:
	if not FileAccess.file_exists(path) or not FileAccess.file_exists(path + ".json"): return false
	if blend.is_empty(): return true
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
	if not data is Dictionary: return false
	var source_info := path.get_base_dir().path_join("source.glb.json")
	if FileAccess.file_exists(source_info):
		var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(source_info))
		if source is Dictionary and not str(source.get("item_id","")).is_empty() and not data.has("item_fit_source_hash"):
			return false
	if data.has("working_revision"): return data.working_revision == revision
	return FileAccess.get_modified_time(path) >= FileAccess.get_modified_time(blend)

static func resume_stance_job(job: Dictionary, blend: String, signature: String) -> bool:
	if signature.is_empty() or signature == job.get("stance_signature", "") or str(job.get("applied", "")).is_empty():
		return true
	# A fresh scene can replace the session pointer only after these exact saved edits were imported.
	# Legacy exports without a content hash cannot prove this, even when their timestamps agree.
	var revision := FileAccess.get_sha256(blend)
	if revision.is_empty(): return true
	for path: String in [job.path, String(job.path).get_base_dir().path_join("return-saved.glb")]:
		if not FileAccess.file_exists(path) or not FileAccess.file_exists(path + ".json"): continue
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
		if not meta is Dictionary or meta.get("working_revision", "") != revision: continue
		if FileAccess.get_sha256(path) + FileAccess.get_sha256(path + ".json") == job.applied:
			return false
	return true


static func returned_clip(selected: Dictionary) -> Animation:
	var original: Animation = selected.original
	var path: String = selected.get("returned_path", selected.directory.path_join("return.glb"))
	if not FileAccess.file_exists(path) or not FileAccess.file_exists(path+".json"):
		return null
	var edited := Exchange.import_player_clip(selected.player, selected.skeleton, original, selected.id, path, true)
	if edited == null:
		return null
	# Blender markers snap to frames. Keep the source sub-frame time if the
	# marker was left on the nearest exchange frame.
	for name in edited.get_marker_names():
		if not original.has_marker(name):
			continue
		var at := edited.get_marker_time(name)
		if absf(at - original.get_marker_time(name)) <= 0.5 / 60.0 + 0.00001:
			edited.remove_marker(name)
			edited.add_marker(name, original.get_marker_time(name))
		edited.set_marker_color(name, original.get_marker_color(name))
	if absf(edited.length - original.length) <= 0.5 / 60.0 + 0.00001:
		edited.length = original.length
	return edited

static func back_up_library(path: String) -> String:
	if path.is_empty():
		return ""
	var before := FileAccess.get_sha256(path)
	if before.is_empty():
		return "Не удалось прочитать исходную библиотеку: " + path
	var backup_dir := Profile.USER_DIR.path_join("editor-backups").path_join(path.sha256_text())
	var error := DirAccess.make_dir_recursive_absolute(backup_dir)
	if error == OK:
		var backup := backup_dir.path_join(before + "." + path.get_extension())
		if not FileAccess.file_exists(backup):
			error = DirAccess.copy_absolute(path, backup)
	if error != OK:
		return "Не удалось сохранить резервную копию: " + path
	return ""

