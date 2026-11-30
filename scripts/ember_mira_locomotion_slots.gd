@tool
extends RefCounted
## Mira's native animation assignments. The movement controller owns travel and contact.

const RootMotion = preload("res://addons/animation_workshop/clip_root_motion.gd")

const PATH := "res://content/animation_workshop/mira_locomotion.res"
const META := &"locomotion_slots"
const AVATAR := "res://assets/local_characters/hoshi/mira_avatar.scn"
const TITLES := {
	"idle": "Ожидание", "walk": "Ходьба", "jog": "Бег", "run": "Ctrl-бег",
	"start": "Начало движения", "stop": "Остановка",
}
const LOOPS := {
	"idle": ["idle", "idle_stowed", "idle_alt", "idle_alt_stowed"],
	"walk": ["walk", "walk_stowed", "walk_adventure", "walk_adventure_stowed"],
	"jog": ["jog", "jog_stowed"], "run": ["run", "run_stowed"],
}


static func read(path := PATH) -> AnimationLibrary:
	var library := ResourceLoader.load(path, "AnimationLibrary", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary if ResourceLoader.exists(path) else null
	return library if library != null else AnimationLibrary.new()


static func settings(library: AnimationLibrary, slot: String) -> Dictionary:
	if library == null:
		return {}
	var rows: Dictionary = library.get_meta(META, {})
	return rows.get(slot, {})


static func clip(library: AnimationLibrary, slot: String) -> Animation:
	return library.get_animation(slot) if library != null and library.has_animation(slot) else null


static func edit(library: AnimationLibrary, slot: String, values: Dictionary, animation: Animation) -> AnimationLibrary:
	var updated := AnimationLibrary.new()
	for id in library.get_animation_list():
		if id != StringName(slot):
			updated.add_animation(id, library.get_animation(id))
	var rows: Dictionary = library.get_meta(META, {}).duplicate(true)
	if values.is_empty():
		rows.erase(slot)
	else:
		rows[slot] = values.duplicate()
	if animation != null:
		updated.add_animation(slot, animation)
	updated.set_meta(META, rows)
	return updated


static func save(library: AnimationLibrary, path := PATH) -> Error:
	var absolute := ProjectSettings.globalize_path(path)
	var staging := absolute.get_basename() + ".%d.pending.res" % OS.get_process_id()
	var error := ResourceSaver.save(library, staging)
	return DirAccess.rename_absolute(staging, absolute) if error == OK else error


static func apply_loops(overrides: AnimationLibrary, native: AnimationLibrary) -> void:
	for slot: String in LOOPS:
		var assigned := clip(overrides, slot)
		if assigned != null:
			for alias: String in LOOPS[slot]:
				if native.has_animation(alias):
					native.remove_animation(alias)
					native.add_animation(alias, assigned)


static func prepare(clip_source: Animation, skeleton: Skeleton3D, skeleton_path: NodePath, slot: String) -> bool:
	if clip_source.length <= 0.05:
		return false
	for i in range(clip_source.get_track_count() - 1, -1, -1):
		var track_path := clip_source.track_get_path(i)
		var kind := clip_source.track_get_type(i)
		if (kind not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D]
			or track_path.get_concatenated_names() != String(skeleton_path)
			or track_path.get_subname_count() != 1):
			clip_source.remove_track(i)
			continue
		var bone := skeleton.find_bone(track_path.get_subname(0))
		if bone < 0 or clip_source.track_get_key_count(i) == 0:
			clip_source.remove_track(i)
			continue
		if kind == Animation.TYPE_POSITION_3D and (skeleton.get_bone_parent(bone) < 0 or skeleton.get_bone_name(bone) == &"J_Bip_C_Hips"):
			RootMotion.for_slot(clip_source, i, skeleton.get_bone_rest(bone).origin)
	clip_source.loop_mode = Animation.LOOP_LINEAR if LOOPS.has(slot) else Animation.LOOP_NONE
	return clip_source.find_track(NodePath("%s:J_Bip_C_Hips" % skeleton_path), Animation.TYPE_ROTATION_3D) >= 0
