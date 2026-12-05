class_name EmberMapTransition
extends RefCounted
## Process-local map transition handoff. The authored targetMapId/targetRegionId
## remains in the existing Ember schema; no Godot-only save format is created.

const DEFAULT_MAP_ID := "ember_village_island"
const RETIRED_MAP_IDS := [
	"fan_town", "fan_town_house", "fan_town_inn", "fan_town_mage", "fan_town_smith",
	"agent_sandbox", "agent_sandbox_interior", "test_pier",
	"landscape_compact", "coastal_house_interior",
]
const RETURN_TRIGGER_GUARD_MS := 1200
const LOCATION_TEST_MODE := &"ember_location_test_mode"
const STORY_BEFORE_TEST := &"ember_story_before_test"
const DUNGEON_MAP_ID := "ember_dungeon"
const TEST_DESTINATIONS := {
	"Основная карта": {
		DEFAULT_MAP_ID: "Островная деревня",
	},
	"Мастерская · Terrain3D": {
		"ember_workshop_lake": "Озеро",
		"ember_workshop_quarry": "Карьер",
		"ember_workshop_quarry_construction": "Карьер · застройка",
		"ember_workshop_quarry_rooms": "Карьер · комнаты",
		"ember_quarry_water": "Карьер · реки и вода",
	},
	"Глава 1 · город": {
		"chapter1_residential": "Жилая улица", "chapter1_home": "Дом Кая",
		"chapter1_centre": "Центр и торговая улица", "chapter1_guild": "Гильдия",
		"chapter1_general_store": "Лавка", "chapter1_smith": "Кузница",
		"chapter1_alchemy": "Алхимическая лавка", "chapter1_harbor": "Порт",
		"chapter1_estate": "Двор и сад Миры", "chapter1_mansion": "Особняк Миры",
	},
	"Глава 1 · за городом": {
		"chapter1_woodland": "Опушка и склоны", "chapter1_coast": "Побережье",
		"chapter1_tide_cave": "Приливная пещера",
	},
	"Полигоны": {
		DUNGEON_MAP_ID: "Подземелье",
		"mira_palace_test": "Дворец и сад Миры · проба",
		"traversal_ice_park": "Ледяной спуск, каток и сани", "traversal_vine_park": "Парк лиан",
		"traversal_cable_park": "Большая трасса и парк канатов",
	},
}

# The water scene is a playable variant of the construction map. Its gates
# and saved regions still use the construction map ID.
const TEST_ARRIVALS := {
	"ember_quarry_water": ["ember_workshop_quarry_construction", "entry"],
	DEFAULT_MAP_ID: [DEFAULT_MAP_ID, "island_entry"],
}

static var _test_destinations := {}
static var test_world_light := EmberLights.MAP_LIGHT
static var _dungeon_return := {}
static var _dungeon_return_leader_map := ""

static var _pending_map_id := ""
static var _pending_region_id := ""
static var _pending_cargo: Array[Dictionary] = []
static var _cargo_map_id := ""
static var _blocked_region_id := ""
static var _blocked_until_ms := 0
static var _blocked_until_frame := 0


static func scene_path(map_id: String, directory := EmberInteractionContent.MAP_SCENE_DIRECTORY) -> String:
	var flat := directory.path_join(map_id + ".tscn")
	if ResourceLoader.exists(flat): return flat
	var nested := directory.path_join(map_id).path_join(map_id + ".tscn")
	return nested if ResourceLoader.exists(nested) else flat

static func test_destinations(refresh := false) -> Dictionary:
	if not refresh and not _test_destinations.is_empty():
		return _test_destinations
	_test_destinations = TEST_DESTINATIONS.duplicate(true)
	var known := {}
	for group: Dictionary in _test_destinations.values():
		for id in group:
			known[id] = true
	var other := {}
	for id in EmberInteractionContent.map_ids():
		if known.has(id) or id == "world_canvas":
			continue
		if "_qa" in id or id.ends_with("_study") or id.ends_with("_review") or _is_island_house_fixture(id):
			continue
		other[id] = id.replace("_", " ").capitalize()
	if not other.is_empty():
		_test_destinations["Другие карты"] = other
	return _test_destinations



static func _is_island_house_fixture(id: String) -> bool:
	return id.begins_with("island_house_") and id.trim_prefix("island_house_").get_slice("_", 0).is_valid_int()



static func has_authored_region(map_id: String, region_id: String) -> bool:
	var path := scene_path(map_id)
	if not ResourceLoader.exists(path, "PackedScene"): return false
	var scene := ResourceLoader.load(path, "PackedScene") as PackedScene
	if scene == null: return false
	var state := scene.get_state()
	for node in state.get_node_count():
		if state.get_node_type(node) != &"Area3D": continue
		for property in state.get_node_property_count(node):
			if state.get_node_property_name(node, property) == &"region_id" \
					and state.get_node_property_value(node, property) == region_id:
				return true
	return false


static func saved_destination(map_id: String) -> Dictionary:
	var clean := map_id.strip_edges()
	var path := scene_path(clean)
	if not clean.is_empty() and clean not in RETIRED_MAP_IDS and ResourceLoader.exists(path):
		return {"map_id": clean, "at_entry": false}
	# Retired maps must never reopen, even while their archived scenes are still
	# physically present. An unavailable fallback remains a controlled load error.
	if clean in RETIRED_MAP_IDS or ResourceLoader.exists(scene_path(DEFAULT_MAP_ID)):
		return {"map_id": DEFAULT_MAP_ID, "at_entry": true}
	return {"map_id": clean, "at_entry": false}



static func prepare(map_id: String, region_id: String) -> void:
	_pending_map_id = map_id.strip_edges()
	_pending_region_id = region_id.strip_edges()


static func change_scene(tree: SceneTree, map_id: String, region_id: String) -> Error:
	return _change_scene(tree, scene_path(map_id.strip_edges()), map_id, region_id)


static func _change_scene(tree: SceneTree, path: String, map_id: String, region_id: String) -> Error:
	var clean_map_id := map_id.strip_edges()
	if tree == null or clean_map_id.is_empty() or not ResourceLoader.exists(path):
		_clear_pending()
		return ERR_FILE_NOT_FOUND
	prepare(clean_map_id, region_id)
	_pending_cargo.clear()
	_cargo_map_id = clean_map_id
	if tree.current_scene != null:
		for body in tree.get_nodes_in_group("ember_world_item_bodies"):
			if not tree.current_scene.is_ancestor_of(body) or body.is_queued_for_deletion() or not body.is_carried(): continue
			body.capture_progress()
			var progress := body.get("progress_state") as EmberExploreState
			var row: Dictionary = progress.world_items.get(body.pickup_id, {}) if progress != null else {}
			if int(row.get("count", 0)) > 0:
				_pending_cargo.append({"id":body.pickup_id,"sourceMapId":body.map_id,"heroId":str(row.get("carrierHeroId", ""))})
	var error := tree.change_scene_to_file(path)
	if error != OK:
		_clear_pending()
	return error

static func test_mode(progress: EmberExploreState) -> bool:
	return progress != null and bool(progress.get_meta(LOCATION_TEST_MODE, false))

static func enable_test_mode(progress: EmberExploreState, story_snapshot: Dictionary = {}) -> void:
	if not test_mode(progress) and progress.persistence_enabled:
		progress.set_meta(STORY_BEFORE_TEST, {
			"save": progress.capture_save() if story_snapshot.is_empty() else story_snapshot,
			"leader": progress.exploration_leader_id,
			"followMode": progress.party_follow_mode,
		})
	progress.set_meta(LOCATION_TEST_MODE, true)
	progress.persistence_enabled = false
	progress.restore_enabled = false

static func restart_test_session(tree: SceneTree, progress: EmberExploreState) -> Error:
	if tree == null or tree.current_scene == null or progress == null or progress.combat_party_locked:
		return ERR_UNAVAILABLE
	var path := tree.current_scene.scene_file_path
	if path.is_empty() or not ResourceLoader.exists(path):
		return ERR_FILE_NOT_FOUND
	var scene := load(path) as PackedScene
	if scene == null or not scene.can_instantiate():
		return ERR_CANT_CREATE
	var was_testing := test_mode(progress)
	var old_persistence := progress.persistence_enabled
	var old_restore := progress.restore_enabled
	enable_test_mode(progress)
	if not progress.reset_new_game():
		if not was_testing:
			progress.remove_meta(LOCATION_TEST_MODE)
			progress.remove_meta(STORY_BEFORE_TEST)
		progress.persistence_enabled = old_persistence
		progress.restore_enabled = old_restore
		return ERR_INVALID_DATA
	_clear_pending()
	return tree.change_scene_to_packed(scene)

static func visit_test_location(tree: SceneTree, progress: EmberExploreState, map_id: String) -> Error:
	if progress == null or progress.combat_party_locked:
		return ERR_UNAVAILABLE
	var available := false
	for group: Dictionary in test_destinations().values():
		if group.has(map_id):
			available = true
			break
	if not available:
		return ERR_INVALID_PARAMETER
	if map_id == DUNGEON_MAP_ID:
		return _visit_dungeon(tree, progress)
	if map_id == DEFAULT_MAP_ID:
		return visit_story_island(tree, progress)
	if has_dungeon_return(tree):
		return return_from_dungeon(tree, progress, map_id)
	var was_testing := test_mode(progress)
	var old_persistence := progress.persistence_enabled
	var old_restore := progress.restore_enabled
	enable_test_mode(progress)
	var destination: Array = TEST_ARRIVALS.get(map_id, [map_id, ""])
	var result := _change_scene(tree, scene_path(map_id), destination[0], destination[1])
	if result != OK:
		if not was_testing:
			progress.remove_meta(LOCATION_TEST_MODE)
			progress.remove_meta(STORY_BEFORE_TEST)
		progress.persistence_enabled = old_persistence
		progress.restore_enabled = old_restore
	return result


static func can_resume_story(progress: EmberExploreState) -> bool:
	return progress != null and progress.has_meta(STORY_BEFORE_TEST)


static func visit_story_island(tree: SceneTree, progress: EmberExploreState) -> Error:
	if tree == null or progress == null or progress.combat_party_locked:
		return ERR_UNAVAILABLE
	var entry: String = TEST_ARRIVALS[DEFAULT_MAP_ID][1]
	if not test_mode(progress):
		return change_scene(tree, DEFAULT_MAP_ID, entry)
	if not can_resume_story(progress):
		return ERR_UNAVAILABLE
	var resume: Dictionary = progress.get_meta(STORY_BEFORE_TEST)
	var story: Dictionary = resume.save
	var path := scene_path(DEFAULT_MAP_ID)
	if not ResourceLoader.exists(path):
		return ERR_FILE_NOT_FOUND
	# The outgoing test scene is removed while persistence is still disabled.
	var error := tree.change_scene_to_file(path)
	if error != OK:
		return error
	finish_story_load(progress)
	var restore_position: bool = story.mapId == DEFAULT_MAP_ID
	progress.restore_location_snapshot(story, resume.leader, resume.followMode, restore_position)
	if not restore_position:
		prepare(DEFAULT_MAP_ID, entry)
	_dungeon_return_leader_map = DEFAULT_MAP_ID
	return OK


static func finish_story_load(progress: EmberExploreState) -> void:
	# Only a session that entered the laboratory from a writable story gets
	# story writes back. Dedicated isolated editor instances stay isolated.
	if can_resume_story(progress):
		progress.persistence_enabled = true
	progress.restore_enabled = true
	progress.remove_meta(LOCATION_TEST_MODE)
	progress.remove_meta(STORY_BEFORE_TEST)
	_dungeon_return = {}
	_clear_pending()

static func has_dungeon_return(tree: SceneTree) -> bool:
	return tree != null and tree.current_scene != null and not _dungeon_return.is_empty() \
		and tree.current_scene.scene_file_path == scene_path(DUNGEON_MAP_ID)


static func _visit_dungeon(tree: SceneTree, progress: EmberExploreState) -> Error:
	return int(start_dungeon(tree, progress).get("code", ERR_UNAVAILABLE))


static func start_dungeon(
	tree: SceneTree, progress: EmberExploreState, seed := 0, replace := false, continue_saved := false,
	expedition := false,
) -> Dictionary:
	if tree == null or tree.current_scene == null or not progress.can_interrupt_companion_hold():
		return {"code": ERR_BUSY, "message": "Сейчас нельзя сменить карту. Заверши действие спутника."}
	if progress.combat_party_locked or tree.current_scene.scene_file_path == scene_path(DUNGEON_MAP_ID):
		return {"code": ERR_BUSY, "message": "Текущий забег уже открыт."}
	var slot := progress.read_dungeon_run()
	if not continue_saved and slot.present and not replace:
		return {"code": ERR_ALREADY_IN_USE, "message": "В слоте уже есть забег."}
	var saved: Dictionary = slot.get("data", {}) if continue_saved else {}
	if continue_saved and saved.is_empty():
		return {"code": ERR_INVALID_DATA, "message": slot.get("error", "Сохранённого забега нет.")}
	var packed := load(scene_path(DUNGEON_MAP_ID)) as PackedScene
	if packed == null or not packed.can_instantiate():
		return {"code": ERR_CANT_CREATE, "message": "Карта подземелья недоступна."}
	var dungeon := packed.instantiate()
	var diagnostic: String = dungeon.prepare_dungeon(progress, seed, saved, expedition)
	if not diagnostic.is_empty():
		dungeon.free()
		return {"code": ERR_INVALID_DATA, "message": diagnostic}
	var story := progress.capture_save()
	var resume := {
		"path": tree.current_scene.scene_file_path,
		"save": story,
		"leader": progress.exploration_leader_id,
		"followMode": progress.party_follow_mode,
		"testing": test_mode(progress),
		"persistence": progress.persistence_enabled,
		"restore": progress.restore_enabled,
		"origin": saved.origin if continue_saved else _location_from(story),
	}
	# Disable the outgoing scene's autosave before requesting its removal.
	enable_test_mode(progress, story)
	_dungeon_return = resume
	var error := tree.change_scene_to_node(dungeon)
	if error != OK:
		_dungeon_return = {}
		dungeon.free()
		if not resume.testing:
			progress.remove_meta(LOCATION_TEST_MODE)
			progress.remove_meta(STORY_BEFORE_TEST)
		progress.persistence_enabled = resume.persistence
		progress.restore_enabled = resume.restore
		return {"code": error, "message": "Не удалось открыть подземелье."}
	_clear_pending()
	return {"code": OK}


static func _location_from(data: Dictionary) -> Dictionary:
	return {
		"mapId": data.mapId, "tile": data.tile.duplicate(), "x": data.x, "y": data.y, "elev": data.elev,
	}


static func dungeon_origin(tree: SceneTree) -> Dictionary:
	return _dungeon_return.origin.duplicate(true) if has_dungeon_return(tree) else {}


static func return_from_dungeon(tree: SceneTree, progress: EmberExploreState, next_map_id := "") -> Error:
	if progress == null or progress.combat_party_locked or not has_dungeon_return(tree):
		return ERR_UNAVAILABLE
	if next_map_id == DEFAULT_MAP_ID and can_resume_story(progress):
		return visit_story_island(tree, progress)
	var resume := _dungeon_return
	var origin: Dictionary = resume.origin
	var original: bool = next_map_id.is_empty() or next_map_id == origin.mapId
	var path := scene_path(next_map_id)
	if original:
		var destination := saved_destination(origin.mapId)
		path = str(resume.path) if origin.mapId == resume.save.mapId and origin.mapId not in RETIRED_MAP_IDS else scene_path(destination.map_id)
	if path.is_empty() or not ResourceLoader.exists(path):
		return ERR_FILE_NOT_FOUND
	var error := tree.change_scene_to_file(path)
	if error != OK:
		return error
	_dungeon_return = {}
	_clear_pending()
	var story: Dictionary = resume.save
	if original:
		story.merge(origin, true)
	progress.restore_location_snapshot(story, resume.leader, resume.followMode, original)
	if original:
		if not resume.testing:
			progress.remove_meta(LOCATION_TEST_MODE)
			progress.remove_meta(STORY_BEFORE_TEST)
		progress.persistence_enabled = resume.persistence
		# The old map consumes exactly one restored spawn even if it was itself
		# a test location with subsequent save restoration disabled.
		progress.restore_enabled = true
		_dungeon_return_leader_map = saved_destination(origin.mapId).map_id
		tree.scene_changed.connect(func() -> void: progress.restore_enabled = resume.restore, CONNECT_ONE_SHOT)
	else:
		enable_test_mode(progress)
		var destination: Array = TEST_ARRIVALS.get(next_map_id, [next_map_id, ""])
		prepare(destination[0], destination[1])
	return OK


static func consume_dungeon_return_leader(map_id: String) -> bool:
	if _dungeon_return_leader_map.is_empty() or map_id != _dungeon_return_leader_map:
		return false
	_dungeon_return_leader_map = ""
	return true


static func consume_cargo(map_id: String) -> Array[Dictionary]:
	if _cargo_map_id != map_id: return []
	var result := _pending_cargo.duplicate(true)
	_pending_cargo.clear(); _cargo_map_id = ""
	return result


static func consume_spawn_region(map_id: String, now_ms := -1) -> String:
	if _pending_map_id != map_id:
		return ""
	var region_id := _pending_region_id
	_pending_map_id = ""
	_pending_region_id = ""
	if not region_id.is_empty():
		guard_arrival(region_id, now_ms)
	return region_id


static func guard_arrival(region_id: String, now_ms := -1) -> void:
	_blocked_region_id = region_id.strip_edges()
	_blocked_until_ms = _now_ms(now_ms) + RETURN_TRIGGER_GUARD_MS
	# A large Surface can make the first rendered frame longer than the wall-time
	# guard. Keep a tiny frame floor as well so loading work can never consume the
	# whole protection window before the player sees the destination.
	_blocked_until_frame = Engine.get_process_frames() + 3 if now_ms < 0 else 0


static func trigger_allowed(region_id: String, now_ms := -1) -> bool:
	if region_id != _blocked_region_id:
		return true
	if now_ms < 0 and Engine.get_process_frames() < _blocked_until_frame:
		return false
	return _now_ms(now_ms) >= _blocked_until_ms


static func clear_for_test() -> void:
	_dungeon_return = {}
	_clear_pending()
	_blocked_region_id = ""
	_blocked_until_ms = 0
	_blocked_until_frame = 0


static func _clear_pending() -> void:
	_dungeon_return_leader_map = ""
	_pending_map_id = ""
	_pending_region_id = ""
	_pending_cargo.clear(); _cargo_map_id = ""


static func _now_ms(override_ms: int) -> int:
	return override_ms if override_ms >= 0 else Time.get_ticks_msec()
