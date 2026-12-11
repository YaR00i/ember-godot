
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

const EQUIPMENT_LIBRARY := "res://content/animation_workshop/hoshi.tres"
const Action = preload("res://addons/animation_workshop/action.gd")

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

# Activity slots use the same per-actor assignments as authored combat and field slots.
const FISHING_TOOL := "fishing_rod"
const FISHING_SLOTS := {
	"fishing_ready": ["Держать удочку", "stance"],
	"fishing_cast": ["Заброс", "action"],
	"fishing_wait": ["Ожидание поплавка", "stance"],
	"fishing_bite": ["Поклёвка", "action"],
	"fishing_hook": ["Подсечка", "action"],
	"fishing_fight": ["Вываживание", "stance"],
	"fishing_fight_left": ["Вываживание влево", "stance"],
	"fishing_fight_right": ["Вываживание вправо", "stance"],
	"fishing_landing": ["Достать рыбу", "action"],
	"fishing_result": ["Показать улов", "stance"],
	"fishing_missed": ["Рыба сорвалась", "action"],
	"fishing_broken": ["Леска оборвалась", "action"],
}

@export var actors: Dictionary = {}
## Per-actor slot definitions. Clip references stay in actors so reassignment and undo share one owner.
@export var custom_slots: Dictionary = {}
const PrimarySeries = preload("res://addons/animation_workshop/primary_series.gd")
@export var primary_slots: Dictionary = {}
@export var primary_windows: Dictionary = {}
@export var primary_transitions: Dictionary = {}
@export var starting_actions: Dictionary = {}
@export var arm_spacing_degrees: Dictionary = {}
## Actor -> held clip -> locomotion context -> Vector3(forward lift degrees, outward spread degrees, torso compensation percent).
@export var held_motion_fits: Dictionary = {}


func held_fits_for(actor: String) -> Dictionary:
	var result: Dictionary = held_motion_fits.get("civilian", {}).duplicate(true) if actor.begins_with("civilian/") else {}
	for slot in held_motion_fits.get(actor, {}):
		var contexts: Dictionary = result.get(slot, {})
		contexts.merge(held_motion_fits[actor][slot], true)
		result[slot] = contexts
	return result


func set_held_fit(actor: String, slot: String, context: String, degrees: Vector3) -> void:
	if actor.is_empty() or slot.is_empty() or context not in ["walk", "run"]: return
	var slots: Dictionary = held_motion_fits.get(actor, {})
	var contexts: Dictionary = slots.get(slot, {})
	var inherited: Vector3 = held_motion_fits.get("civilian", {}).get(slot, {}).get(context, Vector3.ZERO) if actor.begins_with("civilian/") else Vector3.ZERO
	degrees = degrees.clamp(Vector3(-45, -45, 0), Vector3(45, 45, 100))
	if degrees.is_equal_approx(inherited): contexts.erase(context)
	else: contexts[context] = degrees
	if contexts.is_empty(): slots.erase(slot)
	else: slots[slot] = contexts
	if slots.is_empty(): held_motion_fits.erase(actor)
	else: held_motion_fits[actor] = slots

func starting_action_for(actor: String) -> StringName:
	var inherited: String = starting_actions.get("civilian", "") if actor.begins_with("civilian/") else ""
	return StringName(starting_actions.get(actor, inherited))


func arm_spacing_for(actor: String) -> float:
	var inherited := float(arm_spacing_degrees.get("civilian", 0.0)) if actor.begins_with("civilian/") else 0.0
	return clampf(float(arm_spacing_degrees.get(actor, inherited)), -30.0, 30.0)


func set_arm_spacing(actor: String, degrees: float) -> void:
	if actor.is_empty(): return
	if is_zero_approx(degrees) and not actor.begins_with("civilian/"):
		arm_spacing_degrees.erase(actor)
	else:
		arm_spacing_degrees[actor] = clampf(degrees, -30.0, 30.0)



static func read(path := PATH) -> Resource:
	if path == PATH:
		path = ProjectSettings.get_setting("ember/animation_assignments_path", PATH)
	var stored := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Resource if FileAccess.file_exists(path) else null
	return stored if stored != null else new_resource()


static func new_resource() -> Resource:
	return load("res://scripts/ember_actor_animations.gd").new()


func primary_slots_for(actor: String) -> Dictionary:
	var slots: Dictionary = primary_slots.get("civilian", {}).duplicate() if actor.begins_with("civilian/") else {}
	slots.merge(primary_slots.get(actor, {}), true)
	return slots


func primary_windows_for(actor: String) -> Dictionary:
	var values: Dictionary = primary_windows.get("civilian", {}).duplicate() if actor.begins_with("civilian/") else {}
	values.merge(primary_windows.get(actor, {}), true)
	return values


func primary_transitions_for(actor: String) -> Dictionary:
	var result: Dictionary = primary_transitions.get("civilian", {}).duplicate(true) if actor.begins_with("civilian/") else {}
	for weapon in primary_transitions.get(actor, {}):
		var edges: Dictionary = result.get(weapon, {})
		edges.merge(primary_transitions[actor][weapon], true)
		result[weapon] = edges
	return result


func set_primary_transition(actor: String, weapon: String, edge: String, settings: Dictionary) -> void:
	var weapons: Dictionary = primary_transitions.get(actor, {})
	var edges: Dictionary = weapons.get(weapon, {})
	edges[edge] = settings.duplicate()
	weapons[weapon] = edges
	primary_transitions[actor] = weapons


func set_primary_window(actor: String, weapon: String, seconds: float) -> void:
	var values: Dictionary = primary_windows.get(actor, {}).duplicate()
	var inherited := PrimarySeries.DEFAULT_WINDOW
	if actor.begins_with("civilian/"): inherited = primary_windows.get("civilian", {}).get(weapon, inherited)
	var value := clampf(seconds, 0.0, PrimarySeries.MAX_WINDOW)
	if is_equal_approx(value, inherited): values.erase(weapon)
	else: values[weapon] = value
	if values.is_empty(): primary_windows.erase(actor)
	else: primary_windows[actor] = values


func primary_options(actor: String, weapon: String) -> Dictionary:
	var options := {}
	var library := preload(EQUIPMENT_LIBRARY)
	if not weapon.is_empty():
		for id in library.get_animation_list():
			var data := Action.settings(library.get_animation(id))
			if Action.primary_eligible(data, weapon): options[String(id)] = data.title
	var authored := authored_slots(actor)
	for id in authored:
		if Action.primary_eligible(authored[id], weapon) and not human_choice(self, actor, id).is_empty():
			options[id] = authored[id].title
	return options


func set_primary_slot(actor: String, weapon: String, id: Variant) -> void:
	if actor.is_empty(): return
	var slots: Dictionary = primary_slots.get(actor, {}).duplicate()
	if id == null:
		slots.erase(weapon)
	else:
		var steps := Action.primary_sequence(id)
		var options := primary_options(actor, weapon)
		var existing := Action.primary_sequence(slots.get(weapon))
		for key in steps:
			if not options.has(key) and key not in existing: return
		if steps.is_empty() and not actor.begins_with("civilian/"):
			slots.erase(weapon)
		elif steps.size() <= 1:
			slots[weapon] = "" if steps.is_empty() else steps[0]
		else:
			slots[weapon] = steps
	if slots.is_empty(): primary_slots.erase(actor)
	else: primary_slots[actor] = slots


func authored_slots(actor: String) -> Dictionary:
	var slots: Dictionary = custom_slots.get("civilian", {}).duplicate() if actor.begins_with("civilian/") else {}
	slots.merge(custom_slots.get(actor, {}), true)
	if actor in ["protagonist", "mira"]:
		for id: String in FISHING_SLOTS:
			var row: Array = FISHING_SLOTS[id]
			slots[id] = {"title": row[0], "section": "field", "weapon": FISHING_TOOL,
				"role": row[1], "activity": true}
	return slots


func add_slot(actor: String, title: String, section: String, item: String, role: String) -> String:
	title = title.strip_edges()
	if actor.is_empty() or title.is_empty() or section not in ["combat", "field"] or role not in ["action", "stance"]: return ""
	if not item.is_empty() and not Profile.read(preload(EQUIPMENT_LIBRARY)).items.has(item): return ""
	for existing: Dictionary in authored_slots(actor).values():
		if title.nocasecmp_to(existing.title) == 0 and existing.section == section and existing.weapon == item and existing.role == role: return ""
	var id := "move_%x" % ResourceUID.create_id()
	var slots: Dictionary = custom_slots.get(actor, {})
	slots[id] = {"title": title, "section": section, "weapon": item, "role": role}
	custom_slots[actor] = slots
	return id


## Adapt the selected clip to a named slot on the target rig. Source libraries remain editable independently.
static func configure_authored_clip(clip: Animation, def: Dictionary, profile: Dictionary, rig: Skeleton3D) -> String:
	if clip == null: return "У клипа нет совместимых костей."
	var data := Action.settings(clip).duplicate(true)
	var source_item := str(data.get("weapon", ""))
	var item: String = def.weapon
	if not item.is_empty() and not profile.get("items", {}).has(item): return "В профиле персонажа нет этого предмета."
	if not source_item.is_empty() and source_item != item:
		return "Выбери клип для этого оружия или движение без предмета."
	for marker in [&"grip", &"release"]:
		if clip.has_marker(marker): return "Для этого движения нужен слот доставания или уборки."
	var mask := PackedStringArray(data.get("bones", []))
	if mask.is_empty():
		for track in clip.get_track_count():
			var path := clip.track_get_path(track)
			if clip.track_is_enabled(track) and path.get_subname_count() == 1 and rig.find_bone(path.get_subname(0)) >= 0 and path.get_subname(0) not in mask:
				mask.append(path.get_subname(0))
	var carry: Dictionary = profile.get("loadout", {}).get(item, {}).duplicate()
	var activity := bool(def.get("activity", false))
	if activity:
		carry = profile.items[item].get("activity_binding", {})
	if not item.is_empty() and (source_item.is_empty() or not data.has("grip") or not data.has("holster") or not data.has("bones")):
		var shared := preload(EQUIPMENT_LIBRARY)
		for key in shared.get_animation_list():
			var base := Action.settings(shared.get_animation(key))
			if base.get("weapon") == item and base.get("slot") == "held":
				carry.merge(base)
				if def.role == "stance" and not data.has("bones"):
					var held_mask := PackedStringArray()
					for bone in base.bones:
						if bone in mask: held_mask.append(bone)
					mask = held_mask
				break
	var slot := str(data.get("slot", "action"))
	if def.role == "stance": slot = "held" if not item.is_empty() else "stance"
	elif def.section != "combat": slot = "action"
	elif slot not in ["cast", "strike", "guard"]: slot = "strike" if clip.has_marker(&"impact") else "action"
	data.merge({"version": 2, "title": def.title, "role": def.role, "slot": slot, "weapon": item,
		"bones": mask, "authored_slot": true, "next_stance": "", "section": def.section,
		"activity_slot": activity}, true)
	var contexts := PackedStringArray()
	for context in data.get("contexts", ["stand", "walk"]):
		if profile.get("contexts", {}).has(context): contexts.append(context)
	if contexts.is_empty(): return "Для этого движения в профиле нет подходящей основы."
	data.contexts = contexts
	if not data.has("priority"): data.priority = 10
	if activity or source_item.is_empty() or not data.has("grip"): data.grip = carry.get("grip", "right")
	if activity or source_item.is_empty() or not data.has("holster"): data.holster = carry.get("holster", "back")
	if not item.is_empty() and (not profile.grips.has(data.grip) or not profile.holsters.has(data.holster)):
		return "Для предмета не найдено крепление из клипа."
	data.fade_in = minf(data.get("fade_in", 0.15), clip.length * 0.5)
	data.fade_out = minf(data.get("fade_out", 0.15), clip.length - data.fade_in)
	clip.loop_mode = Animation.LOOP_LINEAR if def.role == "stance" else Animation.LOOP_NONE
	clip.set_meta(Action.META, data)
	return Action.validate(clip, rig)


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


static func slots_for(entity: Dictionary, stock: AnimationLibrary = null) -> Dictionary:
	if entity.get("native_edit", false): return {}
	if entity.family != "vroid":
		return {"idle": ["Ожидание", entity.idle], "walk": ["Движение", entity.walk]}
	var result := {}
	var library := stock if stock != null else library_for(stock_reference(entity, &""))
	if library == null: return result
	for slot: String in HUMAN_SLOTS:
		var row: Array = HUMAN_SLOTS[slot]
		for alias in row.slice(1):
			if library.has_animation(alias) or library.has_animation(String(alias) + "_stowed"):
				result[slot] = row
				break
	var equipment := preload(EQUIPMENT_LIBRARY)
	var items: Dictionary = Profile.read(equipment).items
	var keys := Array(equipment.get_animation_list())
	var priority := {"equip":0, "held":1, "unequip":2}
	keys.sort_custom(func(a, b):
		var first: int = priority.get(Action.settings(equipment.get_animation(a)).get("slot", ""), 3)
		var second: int = priority.get(Action.settings(equipment.get_animation(b)).get("slot", ""), 3)
		return first < second if first != second else String(a) < String(b))
	for item in items:
		for id in keys:
			var data := Action.settings(equipment.get_animation(id))
			if data.get("weapon", "") != item: continue
			result[String(id)] = ["%s · %s" % [items[item].title, String(data.title).get_slice(" · ", 0)], id, item]
	return result


static func default_clip(entity: Dictionary, slot: String, stock: AnimationLibrary = null) -> Dictionary:
	if entity.get("family") == "vroid" and slot not in HUMAN_SLOTS:
		var equipment := preload(EQUIPMENT_LIBRARY)
		if equipment.has_animation(slot) and not str(Action.settings(equipment.get_animation(slot)).get("weapon", "")).is_empty():
			return {"family":"vroid", "model":Profile.read(equipment).scene, "library":EQUIPMENT_LIBRARY, "clip":slot}
		return {}
	var row: Array = HUMAN_SLOTS.get(slot, []) if entity.family == "vroid" else slots_for(entity).get(slot, [])
	if row.is_empty(): return {}
	var reference := stock_reference(entity, row[1])
	if entity.family != "vroid": return reference
	var source := stock if stock != null else library_for(reference)
	if source == null: return {}
	var candidates := row.slice(1)
	if (slot == "walk" and not entity.get("original_walk", false)) or (slot == "idle" and entity.get("alternate_idle", false)):
		candidates.reverse()
	for alias in candidates:
		for id in [String(alias) + "_stowed", String(alias)]:
			if source.has_animation(id):
				reference.clip = id
				return reference
	return {}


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


static func clip_for(reference: Dictionary, target: AnimationPlayer, skeleton: Skeleton3D, original: Animation = null) -> Animation:
	if skeleton == null: return null
	if original == null:
		var library := library_for(reference)
		var id := StringName(reference.get("clip", ""))
		if library == null or not library.has_animation(id): return null
		original = library.get_animation(id)
	var scene := load(reference.model) as PackedScene if ResourceLoader.exists(reference.get("model", "")) else null
	if scene == null: return null
	var model := scene.instantiate()
	var motion := player_in(model)
	var base := Review.skeleton_in(model)
	var source_root := motion.get_node_or_null(motion.root_node) if motion != null else null
	var target_root := target.get_node_or_null(target.root_node)
	var clip: Animation
	if source_root != null and target_root != null and base != null:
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


static func with_running_context(library: AnimationLibrary, scene: PackedScene, rig: Skeleton3D, path: NodePath) -> AnimationLibrary:
	var profile := Profile.read(library)
	if profile.is_empty() or profile.contexts.has("run"): return library
	var record := Characters.by_model(scene.resource_path)
	if record.get("rig","") != "vroid" and scene.resource_path != HOSHI_MODEL: return library
	var result := library.duplicate() as AnimationLibrary
	if not result.has_animation(&"run"):
		var stock := preload("res://addons/animation_workshop/stock_locomotion.gd").adapt(load(CIVILIAN_LIBRARY),load(HOSHI_MODEL),scene,rig,path)
		if not stock.has_animation(&"run"): return library
		result.add_animation(&"run",stock.get_animation(&"run"))
	var data := profile.duplicate(true)
	data.contexts.run = "run"
	result.set_meta(Profile.META,data)
	return result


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


## Preserve the slot's hand, holster and transition contract when replacing its bone motion.
static func apply_equipment(library: AnimationLibrary, motion: AnimationPlayer, rig: Skeleton3D, actor: String, stored: Resource) -> AnimationLibrary:
	var result := library
	for id in library.get_animation_list():
		var stock := library.get_animation(id)
		var data := Action.settings(stock)
		if str(data.get("weapon", "")).is_empty(): continue
		var reference := human_choice(stored, actor, id)
		if reference.get("family") != "vroid": continue
		var clip := clip_for(reference, motion, rig)
		if clip == null: continue
		if not equipment_clip_error(clip, stock, rig).is_empty(): continue
		if result == library: result = library.duplicate() as AnimationLibrary
		result.add_animation(id, clip)
	var authored: Dictionary = stored.authored_slots(actor)
	for key: String in authored:
		var reference := human_choice(stored, actor, key)
		if reference.is_empty(): continue
		var clip := clip_for(reference, motion, rig)
		var definition: Dictionary = authored[key]
		var error := configure_authored_clip(clip, definition, Profile.read(library), rig)
		if not error.is_empty():
			push_warning("%s · %s: %s" % [actor, definition.title, error])
			continue
		if result == library: result = library.duplicate() as AnimationLibrary
		result.add_animation(key, clip)
	return result


## The caller owns clip. Timings follow its duration and markers authored on the replacement.
static func equipment_clip_error(clip: Animation, stock: Animation, rig: Skeleton3D) -> String:
	var slot := Action.settings(stock).duplicate(true)
	var source := Action.settings(clip)
	if source.get("slot") == "held" and source.get("weapon") == slot.get("weapon"):
		slot.bones = Exchange.held_arm_mask(clip, slot, rig, clip.get_meta(&"workshop_pose_waypoints", {}))
	var ratio := clip.length / maxf(0.001, stock.length)
	slot.fade_in *= ratio
	slot.fade_out *= ratio
	clip.set_meta(Action.META, slot)
	clip.loop_mode = stock.loop_mode
	for marker in [&"grip", &"release"]:
		if clip.has_marker(marker) and not stock.has_marker(marker): clip.remove_marker(marker)
	for marker in stock.get_marker_names():
		if not clip.has_marker(marker): clip.add_marker(marker, stock.get_marker_time(marker) * ratio)
	return Action.validate(clip, rig)


func has_equipment_choices(actor: String) -> bool:
	if not starting_action_for(actor).is_empty() or not custom_slots.get(actor, {}).is_empty() \
			or (actor.begins_with("civilian/") and not custom_slots.get("civilian", {}).is_empty()):
		return true
	for binding in primary_slots_for(actor).values():
		if not str(binding).is_empty(): return true
	var base := preload(EQUIPMENT_LIBRARY)
	for actor_id in ([actor, "civilian"] if actor.begins_with("civilian/") else [actor]):
		for slot in actors.get(actor_id, {}):
			if base.has_animation(slot) and not str(Action.settings(base.get_animation(slot)).get("weapon", "")).is_empty(): return true
	return false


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

