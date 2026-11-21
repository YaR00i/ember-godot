
@tool
extends Resource
## Clip references shared by the animation editor and the game's existing players.

const AnimalProfile = preload("res://scripts/ember_animal_profile.gd")
const Review = preload("res://addons/animation_workshop/review_set.gd")
const Exchange = preload("res://addons/animation_workshop/exchange.gd")
const RootMotion = preload("res://addons/animation_workshop/clip_root_motion.gd")
const Profile = preload("res://addons/animation_workshop/profile.gd")
const Characters = preload("res://scripts/ember_character_library.gd")
const PATH := "res://content/animation_workshop/actor_assignments.tres"
const MIRA_MODEL := "res://assets/local_characters/hoshi/mira_avatar.scn"
const KAI_MODEL := "res://assets/local_characters/kai/avatar.scn"
const HOSHI_MODEL := "res://assets/local_characters/hoshi/avatar.scn"
const MIRA_LIBRARY := "res://assets/local_characters/hoshi/mira_motion_editable.tres"
const CIVILIAN_LIBRARY := "res://assets/local_characters/hoshi/mira_motion_trial_base.res"
const HUMAN_LIBRARY := "res://assets/local_characters/hoshi/motion.res"

const HUMAN_SLOTS := {
	"idle": ["Ожидание", &"idle", &"idle_alt"],
	"walk": ["Ходьба", &"walk", &"walk_adventure"],
	"jog": ["Бег", &"jog"],
	"run": ["Ускоренный бег", &"run"],
	"fall": ["Падение", &"fall"],
	"land": ["Приземление", &"land"],
	"swim": ["Плавание", &"swim"],
	"swim_idle": ["На воде", &"swim_idle"],
	"roll": ["Перекат", &"roll"],
}

@export var actors: Dictionary = {}

static func read(path := PATH) -> Resource:
	if path == PATH:
		path = ProjectSettings.get_setting("ember/animation_assignments_path", PATH)
	var stored := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Resource if FileAccess.file_exists(path) else null
	return stored if stored != null else new_resource()


static func new_resource() -> Resource:
	return load("res://scripts/ember_actor_animations.gd").new()


func choice(actor: String, slot: String) -> Dictionary:
	var slots: Dictionary = actors.get(actor, {})
	return slots.get(slot, {})


func assign(actor: String, slot: String, selection: Dictionary) -> void:
	var slots: Dictionary = actors.get(actor, {})
	if selection.is_empty():
		slots.erase(slot)
	else:
		slots[slot] = selection.duplicate()
	if slots.is_empty():
		actors.erase(actor)
	else:
		actors[actor] = slots


func save(path := PATH) -> Error:
	var staging := "%s.%d.pending.tres" % [path.get_basename(), OS.get_process_id()]
	var error := ResourceSaver.save(self, staging)
	if error != OK: return error
	error = DirAccess.rename_absolute(staging, path)
	if error != OK: DirAccess.remove_absolute(staging)
	return error


static func entities() -> Array[Dictionary]:
	var rows: Array[Dictionary] = [
		{"id": "civilian", "name": "Мирный NPC · Хоши", "model": HOSHI_MODEL, "family": "vroid", "stock": CIVILIAN_LIBRARY, "source_model": HOSHI_MODEL},
	]
	for record in Characters.entries():
		if record.rig == "native": continue
		var appearance := Characters.appearance_path(record.id)
		var hero: bool = record.get("kind") == "hero"
		var published := ResourceLoader.exists(appearance, "PackedScene") and (hero or ResourceLoader.exists(Characters.card_path(record.id)))
		var model: String = record.get("model", HOSHI_MODEL)
		var title: String = record.name if published else record.name + " · черновик"
		var definition: String = record.get("definition", Characters.card_path(record.id) if published else "")
		var entry := {"id": Characters.actor_id(record.id), "name": record.name if hero else title, "model": model,
			"family": record.rig, "stock": record.get("stock", CIVILIAN_LIBRARY), "source_model": record.get("source_model", model),
			"act_id": record.id, "appearance": appearance if published else "",
			"appearance_parts": record.get("appearance_parts", {}).keys(), "definition": definition,
			"display_model": appearance if published and not hero else model}
		if hero: rows.push_front(entry)
		else: rows.append(entry)
	rows.append_array(_native_entities())
	for row in rows:
		if row.family == "vroid" or String(row.model).is_empty(): continue
		var id := Characters.native_id(row.model)
		row.native_id = id
		if not Characters.read(id).is_empty():
			row.act_id = id
			var path := Characters.appearance_path(id)
			row.appearance = path if ResourceLoader.exists(path, "PackedScene") else ""
	return rows


static func _native_entities() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var combat_visuals := {}
	var scenes := _actor_maps("res://scenes")
	scenes.append_array(_actor_maps("res://prefabs"))
	for scene_path in scenes:
		var scene := load(scene_path) as PackedScene
		if scene == null: continue
		var state := scene.get_state()
		for index in state.get_node_count():
			var displayed := ""
			var animated := false
			var alternate_idle := false
			var original_walk := false
			var civilian := false
			var card: Resource
			for property in state.get_node_property_count(index):
				var value: Variant = state.get_node_property_value(index, property)
				match state.get_node_property_name(index, property):
					&"script": civilian = value is Script and value.resource_path == "res://scripts/ember_civilian_activity.gd"
					&"civilian_card": card = value as Resource
					&"use_hoshi_visual": animated = bool(value)
					&"activity_text": displayed = String(value)
					&"hoshi_alternate_idle": alternate_idle = bool(value)
					&"hoshi_original_walk": original_walk = bool(value)
					&"unit_visual_scenes":
						if value is Dictionary: combat_visuals.merge(value)
			if (civilian or animated) and card == null:
				var id := civilian_id(scene_path, state.get_node_path(index))
				var title := displayed if not displayed.is_empty() else String(state.get_node_name(index))
				rows.append({"id": id, "name": title, "definition": scene_path, "node": String(state.get_node_path(index)),
					"model": HOSHI_MODEL if animated else "", "family": "vroid" if animated else "",
					"stock": CIVILIAN_LIBRARY if animated else "", "source_model": HOSHI_MODEL if animated else "",
					"alternate_idle": alternate_idle, "original_walk": original_walk, "native_edit": not animated})
	for file in ResourceLoader.list_directory(Characters.CARDS):
		if file.get_extension() != "tres": continue
		var path := Characters.CARDS.path_join(file)
		var card := load(path) as Resource
		if card == null or not "civilian_id" in card or card.act_character: continue
		var model: String = card.model.resource_path if card.model != null else ""
		rows.append({"id": "civilian/card/" + card.civilian_id, "name": card.display_name, "model": model,
			"family": model, "stock": "", "source_model": model, "definition": path, "native_edit": true})
	for filename in ResourceLoader.list_directory("res://content/animals"):
		if filename.get_extension() != "tres": continue
		var path := "res://content/animals".path_join(filename)
		var profile := load(path) as AnimalProfile
		if profile == null or profile.model == null: continue
		rows.append({"id": path, "name": profile.display_name, "model": profile.model.resource_path,
			"family": profile.model.resource_path, "stock": "", "source_model": profile.model.resource_path,
			"idle": profile.idle_clip, "walk": profile.move_clip, "definition": path})
	var existing := {}
	for entry in Characters.entries():
		if entry.rig != "native": existing[Characters.actor_id(entry.id)] = true
	for unit in EmberCombatUnitCatalog.resources():
		if unit.unit_id in existing: continue
		var visual := combat_visuals.get(unit.unit_id) as PackedScene
		var model := visual.resource_path if visual != null else ""
		rows.append({"id": unit.unit_id, "name": unit.display_name, "model": model, "native_edit": true,
			"family": model, "stock": "", "source_model": model, "definition": unit.resource_path})
	return rows


static func _actor_maps(directory: String) -> PackedStringArray:
	var result := PackedStringArray()
	for file in ResourceLoader.list_directory(directory):
		if file.ends_with("/"):
			result.append_array(_actor_maps(directory.path_join(file.trim_suffix("/"))))
		elif file.get_extension() == "tscn":
			var path := directory.path_join(file)
			var dependencies := "\n".join(ResourceLoader.get_dependencies(path))
			if "ember_civilian_activity.gd" in dependencies or "ember_field_encounter.gd" in dependencies:
				result.append(path)
	return result


static func civilian_id(scene_path: String, path: NodePath) -> String:
	return "civilian/" + scene_path + "::" + String(path).trim_prefix("./")


static func human_choice(stored: Resource, actor: String, slot: String) -> Dictionary:
	var selection: Dictionary = stored.choice(actor, slot)
	if selection.is_empty() and actor.begins_with("civilian/"):
		selection = stored.choice("civilian", slot)
	return selection


static func player_in(model: Node) -> AnimationPlayer:
	var motion := model.get_node_or_null("Motion") as AnimationPlayer
	if motion != null: return motion
	return model.find_child("AnimationPlayer", true, false) as AnimationPlayer


static func slots_for(entity: Dictionary) -> Dictionary:
	if entity.get("native_edit", false): return {}
	if entity.family != "vroid":
		return {"idle": ["Ожидание", entity.idle], "walk": ["Движение", entity.walk]}
	var result := {}
	var library := library_for(stock_reference(entity, &""))
	if library == null: return result
	for slot: String in HUMAN_SLOTS:
		var row: Array = HUMAN_SLOTS[slot]
		for alias in row.slice(1):
			if library.has_animation(alias) or library.has_animation(String(alias) + "_stowed"):
				result[slot] = row
				break
	return result


static func default_clip(entity: Dictionary, slot: String) -> Dictionary:
	var row: Array = slots_for(entity).get(slot, [])
	if row.is_empty(): return {}
	var reference := stock_reference(entity, row[1])
	if entity.family != "vroid": return reference
	var source := library_for(reference)
	var candidates := row.slice(1)
	if (slot == "walk" and not entity.get("original_walk", false)) or (slot == "idle" and entity.get("alternate_idle", false)):
		candidates.reverse()
	for alias in candidates:
		for id in [String(alias) + "_stowed", String(alias)]:
			if source.has_animation(id):
				reference.clip = id
				return reference
	return reference


static func stock_reference(entity: Dictionary, clip: StringName) -> Dictionary:
	return {"model": entity.source_model, "library": entity.stock, "clip": String(clip), "family": entity.family}


static func library_for(reference: Dictionary, fresh := false) -> AnimationLibrary:
	var path: String = reference.get("library", "")
	if not path.is_empty():
		return ResourceLoader.load(path, "AnimationLibrary", ResourceLoader.CACHE_MODE_IGNORE if fresh else ResourceLoader.CACHE_MODE_REUSE) as AnimationLibrary if ResourceLoader.exists(path) else null
	var model_path: String = reference.get("model", "")
	var model := load(model_path) as PackedScene if not model_path.is_empty() and ResourceLoader.exists(model_path) else null
	if model == null: return null
	var root := model.instantiate()
	var motion := player_in(root)
	var library := motion.get_animation_library(&"") if motion != null and motion.has_animation_library(&"") else null
	root.free()
	return library


static func clip_for(reference: Dictionary, target: AnimationPlayer, skeleton: Skeleton3D) -> Animation:
	var library := library_for(reference)
	var id := StringName(reference.get("clip", ""))
	if library == null or not library.has_animation(id) or skeleton == null: return null
	var scene := load(reference.model) as PackedScene if ResourceLoader.exists(reference.get("model", "")) else null
	if scene == null: return null
	var model := scene.instantiate()
	var motion := player_in(model)
	var base := Review.skeleton_in(model)
	var source_root := motion.get_node_or_null(motion.root_node) if motion != null else null
	var target_root := target.get_node_or_null(target.root_node)
	var clip: Animation
	if source_root != null and target_root != null and base != null:
		var original := library.get_animation(id)
		var source_path := source_root.get_path_to(base)
		var target_path := target_root.get_path_to(skeleton)
		clip = Review._adapt_clip(original, base, skeleton, source_path, target_path)
		if clip != null:
			for track in range(clip.get_track_count() - 1, -1, -1):
				if not Exchange.bone_track(clip, track, skeleton, target_root):
					clip.remove_track(track)
			if clip.get_track_count() == 0: clip = null
	model.free()
	return clip


static func apply_human(library: AnimationLibrary, motion: AnimationPlayer, skeleton: Skeleton3D, actor: String, stored: Resource = null) -> AnimationLibrary:
	if actor.is_empty(): return library
	if stored == null: stored = read()
	var result := library
	for slot: String in HUMAN_SLOTS:
		var reference := human_choice(stored, actor, slot)
		if reference.get("family") != "vroid": continue
		var clip := clip_for(reference, motion, skeleton)
		if clip == null: continue
		if result == library: result = library.duplicate() as AnimationLibrary
		var root := motion.get_node(motion.root_node)
		RootMotion.remove_planar_drift(clip, skeleton, root.get_path_to(skeleton))
		clip.loop_mode = Animation.LOOP_NONE if slot in ["land", "roll"] else Animation.LOOP_LINEAR
		for alias: StringName in HUMAN_SLOTS[slot].slice(1):
			for id: StringName in [alias, StringName(String(alias) + "_stowed")]:
				var stock := library.get_animation(id) if library.has_animation(id) else null
				if stock == null and id != alias: continue
				var playable := _with_game_tracks(clip, stock, motion, skeleton)
				result.add_animation(id, playable)
	return result


static func _with_game_tracks(clip: Animation, stock: Animation, motion: AnimationPlayer, skeleton: Skeleton3D) -> Animation:
	if stock == null: return clip
	var root := motion.get_node(motion.root_node)
	var result := clip.duplicate() as Animation
	for track in stock.get_track_count():
		if Exchange.bone_track(stock, track, skeleton, root): continue
		var index := result.add_track(stock.track_get_type(track))
		result.track_set_path(index, stock.track_get_path(track))
		result.track_set_interpolation_type(index, stock.track_get_interpolation_type(track))
		result.track_set_enabled(index, stock.track_is_enabled(track))
		if stock.track_get_type(track) == Animation.TYPE_VALUE:
			result.value_track_set_update_mode(index, stock.value_track_get_update_mode(track))
		for key in stock.track_get_key_count(track):
			var time := stock.track_get_key_time(track, key) * result.length / maxf(0.001, stock.length)
			result.track_insert_key(index, time, stock.track_get_key_value(track, key), stock.track_get_key_transition(track, key))
	return result


static func apply_animal(motion: AnimationPlayer, model: Node, profile: AnimalProfile, stored: Resource = null) -> Dictionary:
	var result := {"idle": profile.idle_clip, "walk": profile.move_clip}
	if motion == null: return result
	if stored == null: stored = read()
	var overrides := AnimationLibrary.new()
	for slot: String in result:
		var reference: Dictionary = stored.choice(profile.resource_path, slot)
		if reference.get("family") != profile.model.resource_path: continue
		var clip := clip_for(reference, motion, Review.skeleton_in(model))
		if clip == null: continue
		clip.loop_mode = Animation.LOOP_LINEAR
		overrides.add_animation(slot, clip)
		result[slot] = StringName("ember_assignments/" + slot)
	if not overrides.get_animation_list().is_empty():
		motion.add_animation_library(&"ember_assignments", overrides)
	return result

