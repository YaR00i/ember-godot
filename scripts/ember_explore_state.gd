class_name EmberExploreState
extends Node
## Single process-wide owner of exploration progress and persistent party save v2.
## `hp/max_hp/equipment` are a temporary compatibility projection of protagonist;
## they are never serialized beside the canonical `party` payload.

const QuestCatalog = preload("res://scripts/ember_quest_catalog.gd")
const PartyState = preload("res://scripts/ember_party_state.gd")
const Abilities := preload("res://scripts/ember_ability_rules.gd")
const AbilityConditions := preload("res://scripts/prototypes/ember_combat_action_conditions.gd")
const GameStart = preload("res://scripts/ember_game_start_resource.gd")
const WorldItems = preload("res://scripts/ember_world_items.gd")

signal economy_changed
signal progress_changed
signal saved(path: String)
signal party_follow_mode_changed(mode: String)
signal exploration_leader_changed(hero_id: String)
signal chest_rewards_granted(map_id: String, region_id: String, rewards: Dictionary)
signal world_items_received(rewards: Dictionary)
signal test_autosave_requested

const SAVE_VERSION := 2
const LEGACY_SAVE_VERSION := 1
# These two weapons existed as visible equipment before saves recorded them.
const HISTORICAL_STARTING_WEAPONS := {"mira": "staff", "protagonist": "sword"}
const LOADOUT_REVISION := 1
const PACK_ID := "ember_p1"
const DEFAULT_SLOT := 0
const MANUAL_SLOT_COUNT := 3
const DEFAULT_MAX_HP := 100.0
const DEFAULT_STORAGE_ROOT := "user://ember-save-v2"
const DEFAULT_LEGACY_STORAGE_ROOT := "user://ember-save-v1"

var active_slot := DEFAULT_SLOT
var storage_root := DEFAULT_STORAGE_ROOT
var legacy_storage_root := DEFAULT_LEGACY_STORAGE_ROOT
var ui_preferences_path := "user://ember-play-settings.cfg"
var persistence_enabled := true
var restore_enabled := true
var inventory: Dictionary = {}
var world_items: Dictionary = {}
var shop_stock: Dictionary = {}
var party: Dictionary = {}
var active_hero_ids: Array[String] = PartyState.STARTING_HERO_IDS.duplicate()
var party_slot_order: Array[String] = PartyState.HERO_IDS.duplicate()
# Process-local transaction guard, owned/cleared by CombatTransition.
var combat_party_locked := false
var battle_strategy: Array[String] = []
var equipment: Dictionary = {}
var opened_chests: Array = []
var flags: Dictionary = {}
var hp := DEFAULT_MAX_HP
var max_hp := DEFAULT_MAX_HP
var playtime_seconds := 0.0
# Session preference, intentionally excluded from gameplay save v2.
var party_follow_mode := "formation"
var exploration_leader_id := PartyState.LEADER_ID

var _map_id := EmberMapTransition.DEFAULT_MAP_ID
var _player: Node3D
var _tile_size := 16.0
var _restore_pending := false
var _saved_spawn_at_entry := false
var _saved_map_id := ""
var _saved_x: Variant = null
var _saved_y: Variant = null
var _saved_elev: Variant = null
var _saved_tile := {"tx": 0, "ty": 0}
var _item_definitions_cache: Dictionary = {}
var _item_definitions_cache_ready := false
var build_description := "Версия сборки неизвестна"


func _ready() -> void:
	build_description = _local_build_description()
	print("Ember build: ", build_description)
	if not Engine.is_editor_hint() and (
		EmberCombatTransition.isolated_editor_process_requested()
		or "--actor-animation-review" in OS.get_cmdline_user_args()
		or "--mira-slots-review" in OS.get_cmdline_user_args()
	):
		persistence_enabled = false
		restore_enabled = false
		storage_root = "user://ember-library-lab/%d/saves" % OS.get_process_id()
		legacy_storage_root = "user://ember-library-lab/%d/legacy" % OS.get_process_id()
		_boot_new_game()
		return
	active_slot = _manual_slot(ProjectSettings.get_setting("ember/save_slot", DEFAULT_SLOT))
	if not load_latest_available():
		_boot_new_game()


## Capture the source snapshot once per game process, before any map can open.
func _local_build_description() -> String:
	var project := ProjectSettings.globalize_path("res://")
	if not FileAccess.file_exists("res://.git") and not DirAccess.dir_exists_absolute("res://.git"):
		return "Версия сборки неизвестна · нет данных Git"
	var output: Array = []
	var status := OS.execute("git", ["--no-optional-locks", "-C", project, "status",
		"--porcelain=v2", "--branch", "--untracked-files=normal"], output)
	if status != 0 or output.is_empty():
		return "Версия сборки неизвестна · Git недоступен"
	var commit := ""
	var branch := ""
	var dirty := false
	for line in str(output[0]).split("\n", false):
		line = line.strip_edges()
		if line.begins_with("# branch.oid "):
			commit = line.trim_prefix("# branch.oid ")
		elif line.begins_with("# branch.head "):
			branch = line.trim_prefix("# branch.head ")
		elif not line.is_empty() and not line.begins_with("#"):
			dirty = true
	if not commit.is_valid_hex_number() or branch.is_empty():
		return "Версия сборки неизвестна · коммит не определён"
	if branch == "(detached)":
		branch = "без ветки"
	return "%s · %s · %s" % [branch, commit.left(8),
		"есть локальные изменения" if dirty else "чистый снимок"]


func _process(delta: float) -> void:
	if not Engine.is_editor_hint() and delta > 0.0 and is_finite(delta):
		playtime_seconds += delta


func ui_preference(key: String, fallback: Variant) -> Variant:
	var config := ConfigFile.new()
	if config.load(ui_preferences_path) != OK:
		return fallback
	return config.get_value("interface", key, fallback)


func set_ui_preference(key: String, value: Variant) -> Error:
	var config := ConfigFile.new()
	var loaded := config.load(ui_preferences_path)
	if loaded != OK and loaded != ERR_FILE_NOT_FOUND and loaded != ERR_CANT_OPEN:
		return loaded
	config.set_value("interface", key, value)
	var temporary := "%s.%d.tmp" % [ui_preferences_path, OS.get_process_id()]
	var result := config.save(temporary)
	if result == OK:
		result = DirAccess.rename_absolute(temporary, ui_preferences_path)
	if result != OK and FileAccess.file_exists(temporary):
		DirAccess.remove_absolute(temporary)
	return result


func reset_new_game() -> bool:
	# Validate the complete saved recipe before replacing any existing progress.
	var config := GameStart.saved()
	var recipe := config.prepare(_items()) if config != null else {"ok": false, "error": "Нет записи Старт игры: " + GameStart.DEFAULT_PATH}
	if not recipe.ok:
		push_warning("Ember: новая игра не создана. " + str(recipe.error))
		return false
	_initialize_new_game(recipe)
	return true


func _boot_new_game() -> void:
	if reset_new_game(): return
	# No save could be loaded. Keep a playable neutral session, but prevent an
	# invalid/missing author recipe from overwriting the user's persistent saves.
	persistence_enabled = false
	_initialize_new_game({"party": PartyState.new_game(_items()), "inventory": {EmberEconomy.WALLET_ITEM_ID: 20} if _items().has(EmberEconomy.WALLET_ITEM_ID) else {}})
	push_warning("Ember: временная сессия со стандартным стартом; сохранение отключено до исправления Старт игры.")


func _initialize_new_game(recipe: Dictionary) -> void:
	inventory = recipe.inventory
	world_items = {}
	shop_stock = {}
	party = recipe.party
	active_hero_ids = PartyState.STARTING_HERO_IDS.duplicate()
	party_slot_order = PartyState.HERO_IDS.duplicate()
	battle_strategy = PartyState.normalize_battle_strategy([])
	_sync_compatibility_from_party()
	opened_chests = []
	flags = {}
	playtime_seconds = 0.0
	_restore_pending = false
	_saved_spawn_at_entry = false
	_saved_map_id = ""
	_saved_x = null
	_saved_y = null
	_saved_elev = null
	_saved_tile = {"tx": 0, "ty": 0}
	exploration_leader_id = PartyState.LEADER_ID
	economy_changed.emit()
	progress_changed.emit()
	exploration_leader_changed.emit(exploration_leader_id)


func set_party_follow_mode(value: String) -> void:
	var normalized := "train" if value == "train" else "formation"
	if party_follow_mode == normalized:
		return
	party_follow_mode = normalized
	party_follow_mode_changed.emit(party_follow_mode)


func set_exploration_leader(hero_id: String) -> bool:
	var clean_id := hero_id.strip_edges()
	if clean_id not in active_hero_ids:
		return false
	if exploration_leader_id == clean_id:
		return true
	if exploration_leader_id in active_hero_ids and not can_interrupt_companion_hold():
		return false
	exploration_leader_id = clean_id
	exploration_leader_changed.emit(exploration_leader_id)
	return true


func next_exploration_leader() -> String:
	var index := active_hero_ids.find(exploration_leader_id)
	if index < 0:
		index = 0
	set_exploration_leader(active_hero_ids[(index + 1) % active_hero_ids.size()])
	return exploration_leader_id


func set_active_hero_ids(raw: Variant, autosave := true) -> bool:
	if not PartyState.valid_active_hero_ids(raw):
		return false
	var next := PartyState.normalize_active_hero_ids(raw)
	return set_party_slots(PartyState.normalize_slot_order(party_slot_order, next), next, autosave)


func set_party_slots(order: Array[String], enabled_heroes: Array[String], autosave := true) -> bool:
	if combat_party_locked or not PartyState.valid_active_hero_ids(enabled_heroes):
		return false
	if not PartyState.valid_active_hero_ids(order) or order.size() != PartyState.HERO_IDS.size():
		return false
	var next := order.filter(func(hero_id: String) -> bool: return hero_id in enabled_heroes)
	if (active_hero_ids != next or party_slot_order != order) and not can_interrupt_companion_hold():
		return false
	party_slot_order = order.duplicate()
	active_hero_ids = next
	_ensure_active_leader()
	progress_changed.emit()
	if autosave:
		save_autosave()
	return true


func can_interrupt_companion_hold() -> bool:
	if _restore_pending or not is_instance_valid(_player) or not _player.has_method("can_interrupt_companion_hold"):
		return true
	return _player.can_interrupt_companion_hold()


func _ensure_active_leader() -> void:
	if exploration_leader_id not in active_hero_ids:
		set_exploration_leader(active_hero_ids[0])


func set_world_context(map_id: String, player: Node3D, tile_size: float) -> void:
	_map_id = map_id.strip_edges()
	_player = player
	_tile_size = maxf(1.0, tile_size)


func start_scene_path_for(current_scene_path: String) -> String:
	if not restore_enabled or not _restore_pending or _saved_map_id.is_empty():
		return ""
	var main_scene := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if current_scene_path != main_scene:
		return ""
	var target := EmberMapTransition.scene_path(_saved_map_id)
	if not ResourceLoader.exists(target):
		_restore_pending = false
		_saved_spawn_at_entry = false
		return ""
	if target == current_scene_path:
		return ""
	return target


func consume_saved_spawn(map_id: String, tile_size: float) -> Variant:
	if not restore_enabled or not _restore_pending or map_id != _saved_map_id:
		return null
	if _saved_spawn_at_entry:
		_restore_pending = false
		_saved_spawn_at_entry = false
		return null # ExploreScene uses its authored native entry.
	var ts := maxf(1.0, tile_size)
	var x := (
		float(_saved_x)
		if _is_number(_saved_x)
		else float(_saved_tile.get("tx", 0)) * ts + ts * 0.5
	)
	var y := (
		float(_saved_y)
		if _is_number(_saved_y)
		else float(_saved_tile.get("ty", 0)) * ts + ts * 0.5
	)
	var elev := float(_saved_elev) if _is_number(_saved_elev) else 0.0
	_restore_pending = false
	return Vector3(x, elev, y)


func has_pending_spawn_restore() -> bool:
	## A loaded save has not reached its scene/player yet. The outgoing scene
	## must not autosave its old world position over this pending restore.
	return _restore_pending


func arm_saved_spawn_restore() -> void:
	## Battle return reloads the authored map scene. Reuse the same saved-position
	## contract as startup restore so the player returns beside the source object.
	_restore_pending = not _saved_map_id.is_empty()
	_resolve_saved_location()


func chest_is_opened(map_id: String, region_id: String) -> bool:
	return _chest_key(map_id, region_id) in opened_chests


func open_chest(
	map_id: String,
	region_id: String,
	loot_ids: Array,
	repeatable: bool,
) -> Dictionary:
	var key := _chest_key(map_id, region_id)
	var already_open := key in opened_chests
	if not already_open:
		opened_chests.append(key)
	if already_open and not repeatable:
		return {
			"ok": false,
			"reason": "already_open",
			"loot": [],
			"names": [],
		}
	var unique_loot: Array = []
	for raw_id in loot_ids:
		var item_id := str(raw_id).strip_edges()
		if not item_id.is_empty() and item_id not in unique_loot:
			unique_loot.append(item_id)
	var items := _items()
	var before := inventory
	inventory = EmberEconomy.grant_items(inventory, unique_loot, items)
	var names: Array[String] = []
	var granted := {}
	for item_id in unique_loot:
		var item: Dictionary = items.get(item_id, {})
		names.append(str(item.get("nameRu", item.get("name", item_id))))
		var added := int(inventory.get(item_id, 0)) - int(before.get(item_id, 0))
		if added > 0:
			granted[item_id] = added
	chest_rewards_granted.emit(map_id, region_id, granted)
	economy_changed.emit()
	progress_changed.emit()
	save_autosave()
	return {
		"ok": true,
		"reason": "",
		"loot": unique_loot,
		"names": names,
		"alreadyOpen": already_open,
		"repeatable": repeatable,
	}


func set_flag(flag_id: String, value: Variant, autosave := true) -> bool:
	var clean_id := flag_id.strip_edges()
	if clean_id.is_empty() or not _is_flag_value(value):
		return false
	flags[clean_id] = value
	progress_changed.emit()
	if autosave:
		save_autosave()
	return true


func set_flags_batch(updates: Dictionary, autosave := true) -> bool:
	## Commit a circuit's memory changes before observers/save can see them.
	var clean := {}
	for raw_id in updates:
		var id := str(raw_id).strip_edges()
		if id.is_empty() or clean.has(id) or not _is_flag_value(updates[raw_id]): return false
		clean[id] = updates[raw_id]
	var changed := false
	for id in clean:
		if not flags.has(id) or flags[id] != clean[id]: changed = true; break
	if not changed: return true
	flags.merge(clean, true)
	progress_changed.emit()
	if autosave: save_autosave()
	return true

func increment_flag(flag_id: String, amount: int, autosave := true) -> bool:
	## Numeric world/quest progress uses the same typed flag owner and save file.
	## A non-numeric value is rejected instead of being silently overwritten.
	var clean_id := flag_id.strip_edges()
	if clean_id.is_empty() or amount == 0:
		return false
	var current: Variant = flags.get(clean_id, 0)
	if typeof(current) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	return set_flag(clean_id, int(current) + amount, autosave)


func apply_combat_counters(counter_deltas: Dictionary, autosave := true) -> int:
	## Keep global statistics and route each fact into available quest objectives.
	## Objective flags are distinct, so sequential quests cannot complete early.
	var changed := 0
	for raw_event in counter_deltas:
		var event_id := str(raw_event).strip_edges()
		var amount := int(counter_deltas[raw_event])
		if event_id.is_empty() or amount <= 0:
			continue
		if increment_flag(event_id, amount, false):
			changed += 1
		for update in QuestCatalog.counter_objective_updates(event_id, amount, flags):
			if increment_flag(str(update.get("flagId", "")), int(update.get("amount", 0)), false):
				changed += 1
	if autosave and changed > 0:
		save_autosave()
	return changed


func apply_authored_flag(flag_id: String, value: Variant, autosave := true) -> Dictionary:
	## Action/dialogue authoring enters through this gate. Debug restore and
	## explicit state repair may still use set_flag directly.
	var transition := QuestCatalog.authored_flag_transition(flag_id, value, flags)
	if not bool(transition.get("allowed", false)):
		transition["changed"] = false
		return transition
	transition["changed"] = set_flag(flag_id, value, autosave)
	return transition


func complete_mechanism_objective(quest_id: String, objective_id: String) -> bool:
	var objective := QuestCatalog.objective_state(quest_id, objective_id, flags, inventory)
	if not objective.get("available", false) or str(objective.get("progressMode", "flag")) != "flag":
		return false
	return bool(apply_authored_flag(str(objective.get("flagId", "")), true).get("changed", false))


func notify_world_item_state_changed() -> void:
	progress_changed.emit()
	save_autosave()


func clear_flags(flag_ids: Array[String], autosave := true) -> int:
	var removed := 0
	for raw_id in flag_ids:
		var flag_id := str(raw_id).strip_edges()
		if not flag_id.is_empty() and flags.erase(flag_id):
			removed += 1
	if removed > 0:
		progress_changed.emit()
		if autosave:
			save_autosave()
	return removed


func grant_item(item_id: String, count := 1, autosave := true) -> Dictionary:
	var clean_id := item_id.strip_edges()
	if clean_id.is_empty():
		return {"ok": false, "reason": "missing_item", "count": 0}
	var items := _items()
	if not items.has(clean_id):
		return {"ok": false, "reason": "missing_item", "count": 0}
	var repeats := maxi(1, int(count))
	var grants: Array = []
	grants.resize(repeats)
	grants.fill(clean_id)
	inventory = EmberEconomy.grant_items(inventory, grants, items)
	economy_changed.emit()
	progress_changed.emit()
	if autosave:
		save_autosave()
	return {
		"ok": true,
		"reason": "",
		"count": repeats,
		"itemId": clean_id,
		"nameRu": str((items[clean_id] as Dictionary).get("nameRu", clean_id)),
	}


func open_container(item_id: String, autosave := true) -> Dictionary:
	var items := _items()
	var item: Dictionary = items.get(item_id,{})
	var contents: Variant = item.get("openContents",{})
	if combat_party_locked or int(inventory.get(item_id,0)) < 1: return {"ok":false,"reason":"missing_item"}
	if not contents is Dictionary or contents.is_empty(): return {"ok":false,"reason":"not_container"}
	var result := exchange_items({item_id:1},contents,autosave)
	if result.ok: result["contents"] = contents.duplicate()
	return result


func preview_exchange(costs: Dictionary, rewards: Dictionary) -> Dictionary:
	## Same calculation for transaction UI and commit; returned inventory is a copy.
	if combat_party_locked: return {"ok":false,"reason":"locked"}
	if costs.is_empty() and rewards.is_empty(): return {"ok":false,"reason":"empty_exchange"}
	var items := _items()
	var next := inventory.duplicate(true)
	for quantities in [costs,rewards]:
		for id in quantities:
			var count: Variant = quantities[id]
			if not items.has(id) or typeof(count) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(count)) or count < 1 or count > 999 or count != floor(float(count)):
				return {"ok":false,"reason":"invalid_contents"}
	for id in costs:
		if int(next.get(id,0)) < int(costs[id]): return {"ok":false,"reason":"missing_items","itemId":id,"required":int(costs[id]),"owned":int(next.get(id,0))}
		next[id] = int(next[id])-int(costs[id])
		if next[id] == 0: next.erase(id)
	for id in rewards:
		var total := int(next.get(id,0))+int(rewards[id])
		if total > int(items[id].get("stackMax",99)): return {"ok":false,"reason":"stack_full"}
		next[id] = total
	return {"ok":true,"inventory":next}


func exchange_items(costs: Dictionary, rewards: Dictionary, autosave := true, _handover_flag := "") -> Dictionary:
	var preview := preview_exchange(costs, rewards)
	if not preview.ok: return preview
	return _commit_item_exchange(preview, _handover_flag, [], autosave)


func ensure_fishing_starter(rod: String, bread: String, count: int) -> bool:
	const FLAG := "fishing_starter_received"
	if flags.get(FLAG, false): return int(inventory.get(rod, 0)) > 0
	var rewards := {}
	if int(inventory.get(rod, 0)) == 0: rewards[rod] = 1
	var missing := count - int(inventory.get(bread, 0))
	if missing > 0: rewards[bread] = missing
	if rewards.is_empty():
		set_flag(FLAG, true)
		return true
	return bool(exchange_items({}, rewards, true, FLAG).ok)


func commit_fishing_catch(item: String, weight: float, length: float, bonus: String, fishing_flag: String) -> Dictionary:
	if not is_finite(weight) or not is_finite(length) or weight <= 0.0 or length <= 0.0:
		return {"ok": false, "reason": "invalid_fish"}
	var rewards := {item: 1}
	if not bonus.is_empty(): rewards[bonus] = 1
	var preview := preview_exchange({}, rewards)
	if not preview.ok and preview.reason == "stack_full" and not bonus.is_empty():
		preview = preview_exchange({}, {item: 1})
	if not preview.ok: return preview
	var record_key := "fishing_record_" + item
	var length_key := record_key + "_length_m"
	var heaviest := float(flags.get(record_key, 0.0))
	var longest := float(flags.get(length_key, 0.0))
	var first := not flags.has(record_key)
	var record := weight > heaviest or length > longest
	if not fishing_flag.is_empty(): flags[fishing_flag] = true
	flags[length_key] = maxf(length, longest)
	_commit_item_exchange(preview, record_key, [], true, maxf(weight, heaviest))
	return {"ok": true, "new": first, "record": record and not first}


func install_socket_item(flag: String, item_id: String) -> bool:
	if not flag.begins_with("mechanism_socket_") or flags.has(flag) or combat_party_locked:
		return false
	var preview := preview_exchange({item_id: 1}, {})
	if not preview.ok:
		return false
	_commit_item_exchange(preview, flag, [], true, item_id)
	return true


func _commit_item_exchange(preview: Dictionary, completion_flag: String, updates: Array[Dictionary], autosave: bool, completion_value: Variant = true) -> Dictionary:
	var received := {}
	for item_id in preview.inventory:
		var added := int(preview.inventory[item_id]) - int(inventory.get(item_id, 0))
		if added > 0:
			received[item_id] = added
	inventory = preview.inventory
	if not completion_flag.is_empty(): flags[completion_flag] = completion_value
	_apply_world_action_updates(updates)
	economy_changed.emit()
	progress_changed.emit()
	if not received.is_empty():
		world_items_received.emit(received)
	if autosave: save_autosave()
	return {"ok":true}


func _apply_world_action_updates(updates: Array[Dictionary]) -> void:
	# No signals or save mid-transaction: observers see inventory/world and goals together.
	for update in updates:
		var key := str(update.flagId)
		flags[key] = int(flags.get(key, 0)) + int(update.amount)


func harvest_world_items(item_id: String, count: int, completion_flag: String) -> Dictionary:
	if completion_flag.is_empty() or flags.get(completion_flag, false) == true:
		return {"ok":false,"reason":"already_harvested"}
	var permission := QuestCatalog.authored_flag_transition(completion_flag, true, flags)
	if not permission.allowed: return {"ok":false,"reason":"objective_unavailable"}
	var preview := preview_exchange({}, {item_id:count})
	if not preview.ok: return preview
	return _commit_item_exchange(preview, completion_flag, QuestCatalog.world_action_updates("collect", item_id, count, flags), true)


func reveal_world_cover(completion_flag: String, action: String) -> Dictionary:
	if combat_party_locked or completion_flag.is_empty() or action not in ["reveal_leaves", "cut_grass"]:
		return {"changed":false}
	if flags.get(completion_flag, false) == true: return {"changed":false}
	var permission := QuestCatalog.authored_flag_transition(completion_flag, true, flags)
	if not permission.allowed: return {"changed":false}
	var updates := QuestCatalog.world_action_updates(action, "", 1, flags)
	flags[completion_flag] = true
	_apply_world_action_updates(updates)
	progress_changed.emit()
	save_autosave()
	return {"changed":true}


func preview_recipe(recipe: Resource) -> Dictionary:
	if not recipe is EmberCraftRecipeResource:
		return {"ok":false,"reason":"invalid_recipe"}
	if not recipe.validation_errors(_items()).is_empty():
		return {"ok":false,"reason":"invalid_recipe"}
	return preview_exchange(recipe.ingredients, recipe.results)


func craft_recipe(recipe: Resource) -> Dictionary:
	var preview := preview_recipe(recipe)
	if not preview.ok: return preview
	return _commit_item_exchange(preview, "", QuestCatalog.world_action_updates("craft", recipe.recipe_id, 1, flags), true)


func handover_quest_items(quest_id: String, objective_id: String, rewards: Dictionary = {}, autosave := true) -> Dictionary:
	var quest := QuestCatalog.projection(QuestCatalog.definition(quest_id), flags, inventory)
	if str(quest.get("status", "")) != "active":
		return {"ok": false, "reason": "quest_unavailable"}
	for objective in quest.get("objectives", []):
		if str(objective.get("id", "")) != objective_id:
			continue
		if str(objective.get("progressMode", "")) != "handover" or not bool(objective.get("available", false)):
			return {"ok": false, "reason": "objective_unavailable"}
		var item_id := str(objective.get("handoverItemId", ""))
		if str(objective.get("flagId", "")).strip_edges().is_empty():
			return {"ok": false, "reason": "invalid_objective"}
		return exchange_items({item_id: maxi(1, int(objective.get("requiredCount", 1)))}, rewards, autosave, str(objective.get("flagId", "")))
	return {"ok": false, "reason": "missing_objective"}


func ensure_authored_item(id: String, item_id: String, map_id: String, placement: Transform3D) -> void:
	if world_items.has(id) or id.is_empty() or world_items.size() >= WorldItems.MAX_RECORDS: return
	var records := WorldItems.normalize({id:{"itemId":item_id,"mapId":map_id,"count":1,
		"position":WorldItems.packed(placement.origin),"rotation":WorldItems.packed(placement.basis.get_euler())}})
	if records.has(id): world_items[id] = records[id]

func adopt_carried_items(cargo: Array[Dictionary], destination: String, at: Vector3) -> void:
	if combat_party_locked or destination.is_empty() or not at.is_finite(): return
	for entry in cargo:
		var id := str(entry.get("id", ""))
		var row: Dictionary = world_items.get(id, {})
		if int(row.get("count", 0)) <= 0 or str(row.get("mapId", "")) != str(entry.get("sourceMapId", "")): continue
		var physical := WorldItems.normalized_physical(row.get("physical", {}))
		if physical.is_empty() or not physical.carryable: continue
		row.mapId = destination; row.position = WorldItems.packed(at); row.rotation = [0.0,0.0,0.0]
		physical.returnOrigin = WorldItems.packed(at); row.physical = physical
		row["carrierHeroId"] = str(entry.get("heroId", ""))


func drop_inventory_item(item_id: String, map_id: String, at: Vector3, autosave := true) -> Dictionary:
	var item: Dictionary = _items().get(item_id,{})
	if combat_party_locked or int(inventory.get(item_id,0)) < 1: return {"ok":false,"reason":"missing_item"}
	if str(item.get("worldScene","")).is_empty(): return {"ok":false,"reason":"not_droppable"}
	if world_items.size() >= WorldItems.MAX_RECORDS: return {"ok":false,"reason":"world_full"}
	var id := "drop_" + Crypto.new().generate_random_bytes(12).hex_encode()
	var records := WorldItems.normalize({id:{"itemId":item_id,"mapId":map_id,"count":1,
		"position":WorldItems.packed(at),"rotation":[0.0,0.0,0.0]}})
	if records.is_empty(): return {"ok":false,"reason":"invalid_position"}
	# Validate the visual before removing anything from the bag.
	if not load(str(item.worldScene)) is PackedScene: return {"ok":false,"reason":"missing_visual"}
	world_items[id] = records[id]
	inventory[item_id] = int(inventory[item_id])-1
	if inventory[item_id] == 0: inventory.erase(item_id)
	economy_changed.emit()
	progress_changed.emit()
	if autosave: save_autosave()
	return {"ok":true,"id":id}


func destroy_world_item(id: String) -> bool:
	if combat_party_locked or not world_items.has(id) or int(world_items[id].get("count", 0)) <= 0: return false
	var item_id := str(world_items[id].get("itemId", ""))
	var updates := QuestCatalog.world_action_updates("destroy", item_id, 1, flags)
	world_items[id].count = 0
	if id.begins_with("drop_"): world_items.erase(id)
	_apply_world_action_updates(updates)
	progress_changed.emit()
	save_autosave()
	return true

func deliver_quest_world_item(pickup_id: String, completion_flag: String) -> bool:
	if combat_party_locked or flags.get(completion_flag, false) == true:
		return false
	var row: Dictionary = world_items.get(pickup_id, {})
	if int(row.get("count", 0)) <= 0 or row.has("carrierHeroId"):
		return false
	var permission := QuestCatalog.authored_flag_transition(completion_flag, true, flags)
	if not permission.get("quest", false) or not permission.allowed:
		return false
	# Save the consumed record and completed objective together.
	row.count = 0
	return set_flag(completion_flag, true)


func pickup_world_item(id: String, autosave := true) -> Dictionary:
	if combat_party_locked or not world_items.has(id): return {"ok":false,"reason":"missing_item"}
	var row: Dictionary = world_items[id]
	var count := int(row.get("count",0))
	var item_id := str(row.get("itemId",""))
	var item: Dictionary = _items().get(item_id,{})
	if count < 1 or item.is_empty(): return {"ok":false,"reason":"missing_item"}
	if int(inventory.get(item_id,0))+count > int(item.get("stackMax",99)): return {"ok":false,"reason":"stack_full"}
	# Inventory drops are withdrawals of already owned items, not new gathering.
	var updates: Array[Dictionary] = []
	if not id.begins_with("drop_"): updates = QuestCatalog.world_action_updates("collect", item_id, count, flags)
	inventory[item_id] = int(inventory.get(item_id,0))+count
	row.count = 0
	# Only authored placements need tombstones. A consumed dynamic drop has
	# no authored source to respawn and must not accumulate forever.
	if id.begins_with("drop_"): world_items.erase(id)
	_apply_world_action_updates(updates)
	economy_changed.emit()
	progress_changed.emit()
	world_items_received.emit({item_id: count})
	if autosave: save_autosave()
	return {"ok":true,"nameRu":str(item.get("nameRu",item_id)),"count":count}


func inventory_view() -> Dictionary:
	return inventory_view_for_member(PartyState.LEADER_ID)


func menu_item_catalog() -> Dictionary:
	return _items().duplicate(true)


func inventory_view_for_member(hero_id: String) -> Dictionary:
	if hero_id not in active_hero_ids:
		return {}
	_sync_party_from_compatibility()
	var items := _items()
	var member := PartyState.member_view(party, hero_id, items)
	if member.is_empty():
		return {}
	member["items"] = EmberEquipment.inventory_views(inventory, items)
	return member


func party_view() -> Array[Dictionary]:
	_sync_party_from_compatibility()
	return PartyState.views(party, _items(), active_hero_ids)


func party_member_view(hero_id: String) -> Dictionary:
	_sync_party_from_compatibility()
	if hero_id not in PartyState.HERO_IDS:
		return {}
	# The compatibility sync already normalized the entire party, including
	# retired equipment recovery. HUD reads must not repeat that work.
	return PartyState._member_view_from_normalized(party, hero_id, _items())


func ability_learning_reason(hero_id: String, kind: String, id: String) -> String:
	if combat_party_locked:
		return "Набор закрыт до конца боя."
	if hero_id not in active_hero_ids:
		return "Герой не участвует в отряде."
	var member: Dictionary = party.get(hero_id, {})
	var roster := PartyState.ability_roster(hero_id)
	var loadout := Abilities.enabled_loadout(member.get("abilities", {}), hero_id, roster, false)
	return Abilities.valid_knowledge(loadout, hero_id, roster, kind, id)


func learn_ability(hero_id: String, kind: String, id: String, autosave := true) -> Dictionary:
	var reason := ability_learning_reason(hero_id, kind, id)
	if not reason.is_empty():
		return {"ok": false, "reason": reason}
	var member: Dictionary = party[hero_id]
	var existing: Dictionary = member.get("abilities", {})
	var loadout := Abilities.enabled_loadout(existing, hero_id, PartyState.ability_roster(hero_id), existing.get("enabled", false))
	loadout["known_" + kind].append(id)
	member["abilities"] = loadout
	if autosave:
		_publish_ability_change()
	return {"ok": true, "learned": id, "kind": kind}


func ability_prepare_reason(hero_id: String, kind: String, id: String) -> String:
	if combat_party_locked:
		return "Набор закрыт до конца боя."
	var member: Dictionary = party.get(hero_id, {})
	if hero_id not in active_hero_ids or member.is_empty():
		return "Герой не участвует в отряде."
	var reason := Abilities.readiness(member.get("abilities", {}), hero_id, PartyState.ability_roster(hero_id), kind, id)
	if reason.is_empty() and kind == "active":
		reason = ability_actor_reason(hero_id, id, true)
	return reason


func ability_actor_reason(hero_id: String, id: String, gear_only := false) -> String:
	var definition := Abilities.Actions.definition(id)
	var rules: Dictionary = definition.get("applicationConditions", {})
	if gear_only:
		rules = {AbilityConditions.EQUIPMENT_FIELD: rules.get(AbilityConditions.EQUIPMENT_FIELD, [])}
	var actor := PartyState._member_view_from_normalized(party, hero_id, _items())
	actor["name"] = actor.get("nameRu", hero_id)
	return AbilityConditions.unit_reason(actor, rules, "actor")


func set_ability_prepared(hero_id: String, kind: String, id: String, prepared: bool) -> Dictionary:
	if combat_party_locked or hero_id not in active_hero_ids or kind not in ["active", "passive"]:
		return {"ok": false, "reason": "Сейчас набор недоступен."}
	var member: Dictionary = party.get(hero_id, {})
	var loadout: Dictionary = member.get("abilities", {})
	var ids: Array = loadout.get("ready_" + kind, [])
	var reason := ability_prepare_reason(hero_id, kind, id) if prepared else ""
	if not reason.is_empty():
		return {"ok": false, "reason": reason}
	if not prepared and (not loadout.get("enabled", false) or id not in ids):
		return {"ok": false, "reason": "Способность не подготовлена."}
	if prepared:
		ids.append(id)
	else:
		ids.erase(id)
	loadout["ready_" + kind] = ids
	_publish_ability_change()
	return {"ok": true}


func set_training_trial(enabled: bool, unlock_library := false, starter_knowledge_only := false) -> bool:
	if combat_party_locked or persistence_enabled or not EmberMapTransition.test_mode(self):
		return false
	_sync_party_from_compatibility()
	for hero: String in PartyState.HERO_IDS:
		var member: Dictionary = party[hero]
		var roster := PartyState.ability_roster(hero)
		var existing: Dictionary = member.get("abilities", {})
		if not enabled and existing.is_empty():
			continue
		var loadout := Abilities.enabled_loadout(existing, hero, roster, enabled)
		if starter_knowledge_only and existing.is_empty():
			loadout.known_active = loadout.ready_active.duplicate()
		if unlock_library:
			for id in Abilities.passive_ids(hero):
				if id not in loadout.known_passive:
					loadout.known_passive.append(id)
			for id in roster + Abilities.Library.additional_active.keys():
				if Abilities.allowed("active", id, hero, roster) and id not in loadout.known_active:
					loadout.known_active.append(id)
		member["abilities"] = loadout
	_publish_ability_change()
	return true


func recover_party_resources(hp_fraction: float, mp_fraction: float) -> Vector2i:
	if combat_party_locked:
		return Vector2i.ZERO
	_sync_party_from_compatibility()
	var recovered := Vector2i.ZERO
	var items := _items()
	for hero: String in active_hero_ids:
		var member: Dictionary = party[hero]
		if int(member.hp) <= 0:
			continue
		var stats := PartyState.derived_stats(hero, member, items)
		var hp_gain := clampi(ceili(float(stats.maxHp) * hp_fraction), 0, maxi(0, int(stats.maxHp) - int(member.hp)))
		var mp_gain := clampi(ceili(float(stats.maxMp) * mp_fraction), 0, maxi(0, int(stats.maxMp) - int(member.mp)))
		member.hp += hp_gain
		member.mp += mp_gain
		recovered += Vector2i(hp_gain, mp_gain)
	if recovered != Vector2i.ZERO:
		_sync_compatibility_from_party()
		progress_changed.emit()
	return recovered


func _publish_ability_change() -> void:
	progress_changed.emit()
	save_autosave()


func equip_item(item_id: String, slot := "") -> Dictionary:
	return equip_item_for_member(PartyState.LEADER_ID, item_id, slot)


func equip_item_for_member(hero_id: String, item_id: String, slot := "", source_hero := "", source_slot := "") -> Dictionary:
	_sync_party_from_compatibility()
	var result := _equipment_proposal(hero_id, item_id, slot, source_hero, source_slot)
	if result.ok and not source_hero.is_empty():
		# Apply both loadouts before signals/autosave can observe them.
		party[source_hero]["equipment"] = result.source_equipment
	_apply_equipment_result(hero_id, result)
	return result


func preview_equipment_for_member(hero_id: String, item_id: String, slot: String, source_hero := "", source_slot := "") -> Dictionary:
	var result := _equipment_proposal(hero_id, item_id, slot, source_hero, source_slot)
	if not result.ok:
		return result
	var member: Dictionary = party[hero_id].duplicate()
	member["equipment"] = result.equipment
	var after := PartyState.derived_stats(hero_id, member, _items())
	after["hp"] = clampi(int(member.get("hp", 0)), 0, after.maxHp)
	after["mp"] = clampi(int(member.get("mp", 0)), 0, after.maxMp)
	result["after"] = after
	return result


func _equipment_proposal(hero_id: String, item_id: String, slot: String, source_hero: String, source_slot: String) -> Dictionary:
	if hero_id not in active_hero_ids or hero_id not in PartyState.HERO_IDS:
		return {"ok": false, "reason": "missing_hero", "inventory": inventory.duplicate(true)}
	item_id = item_id.strip_edges()
	var items := _items()
	var item: Dictionary = items.get(item_id, {})
	if not item.is_empty() and not PartyState.equipment_allowed(item, hero_id):
		return {"ok": false, "reason": "wrong_hero", "inventory": inventory.duplicate(true)}
	var member: Dictionary = party.get(hero_id, {})
	if source_hero.is_empty():
		return EmberEquipment.equip(inventory, member.get("equipment", {}), item_id, items, slot)
	if (combat_party_locked or source_hero not in PartyState.HERO_IDS or source_hero == hero_id
			or party.get(source_hero, {}).get("equipment", {}).get(source_slot) != item_id):
		return {"ok": false, "reason": "not_in_bag", "inventory": inventory.duplicate(true)}
	var removed := EmberEquipment.unequip(inventory, party[source_hero].equipment, source_slot, items)
	if not removed.ok:
		return removed
	var result := EmberEquipment.equip(removed.inventory, member.get("equipment", {}), item_id, items, slot)
	if result.ok:
		result["source_equipment"] = removed.equipment
	return result


func unequip_slot(slot: String) -> Dictionary:
	return unequip_slot_for_member(PartyState.LEADER_ID, slot)


func unequip_slot_for_member(hero_id: String, slot: String) -> Dictionary:
	if hero_id not in active_hero_ids:
		return {"ok": false, "reason": "missing_hero", "inventory": inventory.duplicate(true)}
	_sync_party_from_compatibility()
	if hero_id not in PartyState.HERO_IDS:
		return {"ok": false, "reason": "missing_hero", "inventory": inventory.duplicate(true)}
	var member: Dictionary = party.get(hero_id, {})
	var result := EmberEquipment.unequip(
		inventory,
		member.get("equipment", {}),
		slot.strip_edges(),
		_items(),
	)
	_apply_equipment_result(hero_id, result)
	return result


func use_item(item_id: String, autosave := true) -> Dictionary:
	return use_item_on_member(PartyState.LEADER_ID, item_id, autosave)


func use_item_on_member(hero_id: String, item_id: String, autosave := true) -> Dictionary:
	if hero_id not in active_hero_ids:
		return {"ok": false, "reason": "missing_hero", "inventory": inventory.duplicate(true)}
	_sync_party_from_compatibility()
	if hero_id not in PartyState.HERO_IDS:
		return {"ok": false, "reason": "missing_hero", "inventory": inventory.duplicate(true)}
	var member: Dictionary = party.get(hero_id, {})
	var item := (_items().get(item_id.strip_edges(), {}) as Dictionary)
	var lesson: Dictionary = item.get("teachesAbility", {})
	if not lesson.is_empty():
		var kind := str(lesson.get("kind", ""))
		var id := str(lesson.get("id", ""))
		var reason := ability_learning_reason(hero_id, kind, id)
		if not reason.is_empty():
			return {"ok": false, "reason": "cannot_use", "message": reason}
		var consumption := EmberEquipment.use_item(inventory, member.get("equipment", {}), item_id.strip_edges(), _items())
		if not consumption.ok:
			return consumption
		var learned := learn_ability(hero_id, kind, id, false)
		if not learned.ok:
			return {"ok": false, "reason": "cannot_use", "message": learned.reason}
		inventory = consumption.inventory
		economy_changed.emit()
		if autosave:
			_publish_ability_change()
		else:
			progress_changed.emit()
		return learned
	if int(item.get("reviveHp", 0)) > 0 and int(member.get("hp", 0)) > 0:
		return {"ok": false, "reason": "target_alive", "inventory": inventory.duplicate(true)}
	var result := EmberEquipment.use_item(
		inventory,
		member.get("equipment", {}),
		item_id.strip_edges(),
		_items(),
	)
	if not bool(result.get("ok", false)):
		return result
	inventory = result.get("inventory", {}).duplicate(true)
	member["equipment"] = EmberEquipment.normalize(result.get("equipment", {}))
	var derived := PartyState.derived_stats(hero_id, member, _items())
	var before := int(member.get("hp", 0))
	var before_mp := int(member.get("mp", 0))
	if before <= 0 and int(result.get("reviveHp", 0)) > 0:
		member["hp"] = clampi(int(result.get("reviveHp", 0)), 1, int(derived.get("maxHp", 1)))
	else:
		member["hp"] = clampi(before + int(result.get("heal", 0)), 0, int(derived.get("maxHp", 1)))
	member["mp"] = clampi(before_mp + int(result.get("mana", 0)), 0, int(derived.get("maxMp", 0)))
	party[hero_id] = member
	_sync_compatibility_from_party()
	result["gained"] = maxi(0, int(member["hp"]) - before)
	result["gainedMp"] = maxi(0, int(member["mp"]) - before_mp)
	result["hp"] = int(member["hp"])
	result["maxHp"] = int(derived.get("maxHp", 1))
	result["mp"] = int(member["mp"])
	result["maxMp"] = int(derived.get("maxMp", 0))
	economy_changed.emit()
	progress_changed.emit()
	if autosave:
		save_autosave()
	return result


func apply_damage(raw_damage: float, autosave := true) -> Dictionary:
	return apply_damage_to_member(PartyState.LEADER_ID, raw_damage, autosave)


func apply_damage_to_member(hero_id: String, raw_damage: float, autosave := true) -> Dictionary:
	if hero_id not in PartyState.HERO_IDS:
		return {"ok": false, "reason": "missing_hero"}
	if hero_id == PartyState.LEADER_ID:
		_sync_party_from_compatibility()
	var member: Dictionary = party.get(hero_id, {})
	var derived := PartyState.derived_stats(hero_id, member, _items())
	var member_hp := float(member.get("hp", 0.0))
	var member_max_hp := float(derived.get("maxHp", 1.0))
	var raw := raw_damage if is_finite(raw_damage) else 0.0
	if raw <= 0.0:
		return {
			"ok": false,
			"reason": "no_damage",
			"raw": raw,
			"damage": 0.0,
			"hp": member_hp,
			"maxHp": member_max_hp,
			"dead": member_hp <= 0.0,
		}
	var stats := EmberEquipment.combat_stats(
		EmberEquipment.normalize(member.get("equipment", {})),
		_items(),
	)
	var damage := maxf(1.0, raw - maxf(0.0, float(stats.get("def", 0))))
	member_hp = clampf(member_hp - damage, 0.0, member_max_hp)
	member["hp"] = roundi(member_hp)
	party[hero_id] = member
	_sync_compatibility_from_party()
	progress_changed.emit()
	if autosave:
		save_autosave()
	return {
		"ok": true,
		"reason": "",
		"raw": raw,
		"damage": damage,
		"hp": member_hp,
		"maxHp": member_max_hp,
		"dead": member_hp <= 0.0,
	}


func respawn(autosave := true) -> Dictionary:
	return respawn_member(PartyState.LEADER_ID, autosave)


func respawn_member(hero_id: String, autosave := true) -> Dictionary:
	if hero_id not in PartyState.HERO_IDS:
		return {"ok": false, "reason": "missing_hero"}
	if hero_id == PartyState.LEADER_ID:
		_sync_party_from_compatibility()
	var member: Dictionary = party.get(hero_id, {})
	var derived := PartyState.derived_stats(hero_id, member, _items())
	var member_hp := float(member.get("hp", 0.0))
	var member_max_hp := float(derived.get("maxHp", 1.0))
	if member_hp > 0.0:
		return {
			"ok": false,
			"reason": "not_defeated",
			"hp": member_hp,
			"maxHp": member_max_hp,
		}
	member["hp"] = roundi(member_max_hp)
	party[hero_id] = member
	_sync_compatibility_from_party()
	progress_changed.emit()
	if autosave:
		save_autosave()
	return {
		"ok": true,
		"reason": "",
		"hp": member_max_hp,
		"maxHp": member_max_hp,
	}


func _available_shop(shop_id: String) -> Dictionary:
	var shop := EmberInteractionContent.shop_definition(shop_id)
	if shop.is_empty():
		return shop
	var listings: Array = shop.get("listings", [])
	shop["listings"] = listings.filter(func(listing: Variant) -> bool:
		if not listing is Dictionary:
			return false
		var required_flag := str(listing.get("requiredFlagId", ""))
		return required_flag.is_empty() or flags.get(required_flag, false) == true
	)
	return shop


func shop_view(shop_id: String) -> Dictionary:
	var shop := _available_shop(shop_id)
	if shop.is_empty():
		return {}
	var remaining := _remaining_for_shop(shop)
	return {
		"id": str(shop.get("id", shop_id)),
		"nameRu": str(shop.get("nameRu", shop_id)),
		"wallet": EmberEconomy.wallet_count(inventory),
		"listings": EmberEconomy.listing_views(
			shop,
			remaining,
			_items(),
		),
		"sellable": EmberEconomy.sellable_views(
			shop,
			inventory,
			_items(),
		),
	}


func buy(shop_id: String, item_id: String) -> Dictionary:
	var shop := _available_shop(shop_id)
	var result := EmberEconomy.buy(
		shop,
		item_id,
		inventory,
		_remaining_for_shop(shop),
		_items(),
	)
	_apply_economy_result(shop_id, result, item_id)
	return result


func sell(shop_id: String, item_id: String) -> Dictionary:
	var shop := _available_shop(shop_id)
	var result := EmberEconomy.sell(
		shop,
		item_id,
		inventory,
		_remaining_for_shop(shop),
		_items(),
	)
	_apply_economy_result(shop_id, result)
	return result


func combat_party_snapshot() -> Dictionary:
	_sync_party_from_compatibility()
	return PartyState.battle_snapshot(party, _items())


func combat_inventory_snapshot() -> Dictionary:
	return EmberEconomy.compact_counts(inventory)


func combat_strategy_snapshot() -> Array[String]:
	return PartyState.normalize_battle_strategy(battle_strategy).duplicate()


func set_battle_strategy(raw: Variant) -> Array[String]:
	battle_strategy = PartyState.normalize_battle_strategy(raw)
	progress_changed.emit()
	return battle_strategy.duplicate()


func apply_combat_result(
	combat_state: Dictionary,
	autosave := true,
	xp_reward := 0,
	victory := false,
) -> Array[Dictionary]:
	var result_rows: Array[Dictionary] = []
	_sync_party_from_compatibility()
	party = PartyState.apply_combat_result(
		party,
		combat_state,
		_items(),
		maxi(0, int(xp_reward)),
		victory,
		result_rows if victory else null,
	)
	if combat_state.has("inventory"):
		inventory = EmberEconomy.compact_counts(combat_state.get("inventory", {}))
		economy_changed.emit()
	if victory:
		for unit: Dictionary in combat_state.get("units",{}).values():
			var id:=str(unit.get("worldItemId",""))
			if id.is_empty() or not world_items.has(id):continue
			var row: Dictionary=world_items[id].duplicate(true)
			if int(unit.get("hp",0))<=0:
				if id.begins_with("drop_"):
					world_items.erase(id);continue
				row.count=0
			elif unit.has("worldItemPosition"):
				row.position=unit.worldItemPosition
			if unit.has("worldItemProperties"):
				row.properties = WorldItems.Parameters.normalize(unit.worldItemProperties)
			var valid:=WorldItems.normalize({id:row})
			if valid.has(id):world_items[id]=valid[id]
	_sync_compatibility_from_party()
	progress_changed.emit()
	if autosave:
		save_autosave()
	return result_rows


func save_slot(slot := active_slot) -> bool:
	if not persistence_enabled:
		return true
	active_slot = _manual_slot(slot)
	var path := save_path(active_slot)
	var payload := capture_save("manual", active_slot)
	if not _write_payload(path, payload):
		return false
	_remember_saved_payload(payload, false)
	saved.emit(path)
	return true


func save_autosave() -> bool:
	if not persistence_enabled:
		if EmberMapTransition.test_mode(self):
			test_autosave_requested.emit()
		return true
	var path := autosave_path()
	var payload := capture_save("autosave", active_slot)
	if not _write_payload(path, payload):
		return false
	_remember_saved_payload(payload, false)
	saved.emit(path)
	return true


func delete_slot(slot := active_slot) -> Dictionary:
	var clean_slot := _manual_slot(slot)
	return _archive_and_remove_saves(
		[save_path(clean_slot), legacy_save_path(clean_slot), save_path(clean_slot) + ".previous"],
		"manual_%d" % clean_slot,
	)


func delete_autosave() -> Dictionary:
	return _archive_and_remove_saves([autosave_path(), autosave_path() + ".previous"], "autosave")


func load_slot(slot := active_slot) -> bool:
	active_slot = _manual_slot(slot)
	var path := save_path(active_slot)
	if FileAccess.file_exists(path + ".previous") and not _recover_save_file(path):
		return false
	if not FileAccess.file_exists(path):
		return _migrate_legacy_slot(active_slot)
	return _load_v2_path(path, "manual", active_slot)


func load_autosave() -> bool:
	return _load_v2_path(autosave_path(), "autosave", -1)


func adopt_loaded_save(source: EmberExploreState) -> void:
	## Commit a save that was already parsed and normalized by another instance of
	## this owner. Combat transitions use this as the second phase of loading so a
	## corrupt save or rejected scene change cannot partially mutate live progress.
	if source == null:
		return
	active_slot = source.active_slot
	inventory = source.inventory.duplicate(true)
	world_items = source.world_items.duplicate(true)
	shop_stock = source.shop_stock.duplicate(true)
	party = source.party.duplicate(true)
	active_hero_ids = source.active_hero_ids.duplicate()
	party_slot_order = source.party_slot_order.duplicate()
	battle_strategy = source.battle_strategy.duplicate()
	equipment = source.equipment.duplicate(true)
	opened_chests = source.opened_chests.duplicate(true)
	flags = source.flags.duplicate(true)
	hp = source.hp
	max_hp = source.max_hp
	playtime_seconds = source.playtime_seconds
	_map_id = source._map_id
	_restore_pending = source._restore_pending
	_saved_spawn_at_entry = source._saved_spawn_at_entry
	_saved_map_id = source._saved_map_id
	_saved_x = source._saved_x
	_saved_y = source._saved_y
	_saved_elev = source._saved_elev
	_saved_tile = source._saved_tile.duplicate(true)
	_ensure_active_leader()
	economy_changed.emit()
	progress_changed.emit()


func load_latest_available() -> bool:
	var newest := {"savedAtMs": -1, "kind": "", "slot": active_slot}
	var auto_meta := autosave_metadata()
	if bool(auto_meta.get("exists", false)) and int(auto_meta.get("version", -1)) == SAVE_VERSION:
		newest = {
			"savedAtMs": int(auto_meta.get("savedAtMs", 0)),
			"kind": "autosave",
			"slot": int(auto_meta.get("activeManualSlot", active_slot)),
		}
	for slot in MANUAL_SLOT_COUNT:
		var meta := slot_metadata(slot)
		if (
			bool(meta.get("exists", false))
			and int(meta.get("version", -1)) == SAVE_VERSION
			and int(meta.get("savedAtMs", 0)) > int(newest.get("savedAtMs", -1))
		):
			newest = {"savedAtMs": int(meta.get("savedAtMs", 0)), "kind": "manual", "slot": slot}
	if str(newest.get("kind", "")) == "autosave":
		active_slot = _manual_slot(newest.get("slot", active_slot))
		return load_autosave()
	if str(newest.get("kind", "")) == "manual":
		return load_slot(int(newest.get("slot", active_slot)))
	return load_slot(active_slot)


func _load_v2_path(path: String, expected_kind: String, expected_slot: int) -> bool:
	if not _recover_save_file(path):
		return false
	var raw: Variant = EmberPack.parse_json_file(path)
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = raw
	if int(data.get("version", -1)) != SAVE_VERSION:
		return false
	if str(data.get("packId", "")) != PACK_ID or str(data.get("saveKind", "")) != expected_kind:
		return false
	if expected_kind == "manual" and int(data.get("slot", -1)) != expected_slot:
		return false
	if expected_kind == "autosave":
		active_slot = _manual_slot(data.get("activeManualSlot", active_slot))
	else:
		active_slot = _manual_slot(expected_slot)
	_apply_v2_payload(data, true)
	return true


func _apply_v2_payload(data: Dictionary, pending_restore: bool) -> void:
	var items := _items()
	inventory = EmberEconomy.compact_counts(data.get("inventory", {}))
	world_items = WorldItems.normalize(data.get("worldItems",{}))
	# The coast scene will register uncollected quest pickups at their new positions.
	for id in ["shore_message_bottle", "shore_shell_1", "shore_shell_2", "shore_shell_3"]:
		var item: Dictionary = world_items.get(id, {})
		if item.get("mapId") == "landscape_compact" and int(item.get("count", 0)) > 0 \
				and not item.has("physical"):
			world_items.erase(id)
	shop_stock = _parse_shop_stock(data.get("shopStock", {}))
	opened_chests = _parse_string_array(data.get("openedChests", []))
	flags = _parse_flags(data.get("flags", {}))
	var normalized := PartyState.normalize(data.get("party", {}), items)
	party = normalized.get("party", {}).duplicate(true)
	battle_strategy = PartyState.normalize_battle_strategy(data.get("battleStrategy", []))
	active_hero_ids = PartyState.normalize_active_hero_ids(data.get("activeHeroIds", null))
	party_slot_order = PartyState.normalize_slot_order(data.get("partySlotOrder", null), active_hero_ids)
	_return_unequipped_items(normalized.get("returnedItems", []), items)
	if int(data.get("loadoutRevision", 0)) < LOADOUT_REVISION:
		_restore_historical_weapons(items)
	playtime_seconds = maxf(0.0, float(data.get("playtimeSeconds", 0.0)))
	_sync_compatibility_from_party()
	_remember_saved_payload(data, pending_restore)
	_ensure_active_leader()
	economy_changed.emit()
	progress_changed.emit()


func restore_location_snapshot(data: Dictionary, leader: String, follow_mode: String, restore_position: bool) -> void:
	_apply_v2_payload(data, restore_position)
	set_exploration_leader(leader)
	set_party_follow_mode(follow_mode)


func valid_location_snapshot(data: Dictionary, map_id: String) -> bool:
	if data.get("version") != SAVE_VERSION or data.get("packId") != PACK_ID or data.get("mapId") != map_id:
		return false
	for field in ["x", "y", "elev", "playtimeSeconds"]:
		if not _is_finite_number(data.get(field)):
			return false
	for field in ["inventory", "worldItems", "party", "flags", "tile", "shopStock"]:
		if not data.get(field) is Dictionary:
			return false
	for field in ["openedChests", "partySlotOrder", "battleStrategy"]:
		if not data.get(field) is Array:
			return false
	if not PartyState.valid_active_hero_ids(data.get("activeHeroIds")):
		return false
	for id in PartyState.HERO_IDS:
		var member: Variant = data.party.get(id)
		if not member is Dictionary or not member.get("equipment") is Dictionary:
			return false
		for field in ["level", "xp", "hp", "mp"]:
			if not _is_finite_number(member.get(field)) or float(member[field]) < 0:
				return false
	return true


func dungeon_run_path() -> String:
	return storage_root.path_join(PACK_ID).path_join("dungeon_run.json")


func read_dungeon_run() -> Dictionary:
	var path := dungeon_run_path()
	var present := FileAccess.file_exists(path) or FileAccess.file_exists(path + ".previous")
	if not present:
		return {"present": false}
	if not _recover_save_file(path):
		return {"present": true, "error": "Не удалось восстановить файл забега."}
	var data: Variant = EmberPack.parse_json_file(path)
	if not data is Dictionary:
		return {"present": true, "error": "Файл забега повреждён."}
	return {"present": true, "data": data}


func write_dungeon_run(data: Dictionary, validate: Callable) -> bool:
	return EmberMapTransition.test_mode(self) and not persistence_enabled and not combat_party_locked \
		and str(validate.call(data)).is_empty() and _write_payload(dungeon_run_path(), data)


func archive_dungeon_run() -> bool:
	var path := dungeon_run_path()
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".previous"):
		return true
	return bool(_archive_and_remove_saves([path + ".previous", path], "dungeon_run", true).ok)


func capture_world_items() -> void:
	if is_inside_tree():
		for body in get_tree().get_nodes_in_group("ember_world_item_bodies"):
			if body.get("progress_state") == self:
				body.capture_progress()


func capture_save(save_kind := "manual", slot := active_slot) -> Dictionary:
	capture_world_items()
	_sync_party_from_compatibility()
	var pos := _current_save_position()
	var tx := floori(pos.x / _tile_size)
	var ty := floori(pos.z / _tile_size)
	var kind := "autosave" if save_kind == "autosave" else "manual"
	var payload := {
		"version": SAVE_VERSION,
		"loadoutRevision": LOADOUT_REVISION,
		"packId": PACK_ID,
		"saveKind": kind,
		"savedAtMs": int(Time.get_unix_time_from_system() * 1000.0),
		"timeZoneBiasMinutes": int(Time.get_time_zone_from_system().get("bias", 0)),
		"playtimeSeconds": maxf(0.0, playtime_seconds),
		"mapId": _map_id if not _map_id.is_empty() else EmberMapTransition.DEFAULT_MAP_ID,
		"tile": {"tx": tx, "ty": ty},
		"x": pos.x,
		"y": pos.z,
		"elev": pos.y,
		"inventory": EmberEconomy.compact_counts(inventory),
		"worldItems": WorldItems.normalize(world_items),
		"party": PartyState.serialize(party, _items()),
		"activeHeroIds": active_hero_ids.duplicate(),
		"partySlotOrder": party_slot_order.duplicate(),
		"battleStrategy": PartyState.normalize_battle_strategy(battle_strategy),
		"openedChests": _parse_string_array(opened_chests),
		"shopStock": _parse_shop_stock(shop_stock),
		"flags": _parse_flags(flags),
	}
	if kind == "manual":
		payload["slot"] = _manual_slot(slot)
	else:
		payload["activeManualSlot"] = active_slot
	return payload


func save_path(slot := active_slot) -> String:
	return storage_root.path_join(PACK_ID).path_join("manual_%d.json" % _manual_slot(slot))


func autosave_path() -> String:
	return storage_root.path_join(PACK_ID).path_join("autosave.json")


func legacy_save_path(slot := active_slot) -> String:
	return legacy_storage_root.path_join(PACK_ID).path_join("%d.json" % _manual_slot(slot))


func migration_backup_path(slot := active_slot) -> String:
	return storage_root.path_join(PACK_ID).path_join("migration_backups").path_join(
		"manual_%d_v1.json" % _manual_slot(slot)
	)


func slot_metadata(slot: int) -> Dictionary:
	var clean_slot := _manual_slot(slot)
	var result := _metadata_for_path(save_path(clean_slot), "manual", clean_slot)
	if not bool(result.get("exists", false)) and FileAccess.file_exists(legacy_save_path(clean_slot)):
		var legacy: Variant = EmberPack.parse_json_file(legacy_save_path(clean_slot))
		if typeof(legacy) == TYPE_DICTIONARY and int(legacy.get("version", -1)) == LEGACY_SAVE_VERSION:
			result = _metadata_from_payload(legacy, "manual", clean_slot)
			result["migrationPending"] = true
	return result


func autosave_metadata() -> Dictionary:
	return _metadata_for_path(autosave_path(), "autosave", -1)


func all_slot_metadata() -> Dictionary:
	var manual: Array[Dictionary] = []
	for slot in MANUAL_SLOT_COUNT:
		manual.append(slot_metadata(slot))
	return {"manual": manual, "autosave": autosave_metadata()}


func resume_scene_path() -> String:
	if _saved_map_id.is_empty():
		return ""
	return EmberMapTransition.scene_path(_saved_map_id)


func _remaining_for_shop(shop: Dictionary) -> Dictionary:
	var shop_id := str(shop.get("id", ""))
	if shop_id.is_empty():
		return {}
	if not shop_stock.has(shop_id):
		shop_stock[shop_id] = EmberEconomy.seed_shop_remaining(shop)
	return shop_stock[shop_id]


func _apply_economy_result(shop_id: String, result: Dictionary, purchased_item_id := "") -> void:
	if not bool(result.get("ok", false)):
		return
	inventory = result.get("inventory", {}).duplicate(true)
	shop_stock[shop_id] = result.get("remaining", {}).duplicate(true)
	if not purchased_item_id.is_empty():
		for update in QuestCatalog.purchase_objective_updates(shop_id, purchased_item_id, flags):
			increment_flag(str(update.flagId), int(update.amount), false)
	economy_changed.emit()
	progress_changed.emit()
	save_autosave()


func _apply_equipment_result(hero_id: String, result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		return
	inventory = result.get("inventory", {}).duplicate(true)
	var member: Dictionary = party.get(hero_id, {})
	member["equipment"] = EmberEquipment.normalize(result.get("equipment", {}))
	party[hero_id] = member
	_sync_compatibility_from_party()
	economy_changed.emit()
	progress_changed.emit()
	save_autosave()


func _write_payload(path: String, payload: Dictionary) -> bool:
	if not _preserve_equipment_migration_source(path): return false
	if not _ensure_parent_directory(path):
		return false
	if FileAccess.file_exists(path + ".previous") and not _recover_save_file(path):
		return false
	var staged := "%s.%d-%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var bytes := JSON.stringify(payload, "  ").to_utf8_buffer()
	var error := _store_staged_save(staged, bytes)
	if error == OK:
		var check := FileAccess.open(staged, FileAccess.READ)
		if check == null:
			error = FileAccess.get_open_error()
		else:
			if check.get_buffer(check.get_length()) != bytes:
				error = ERR_FILE_CORRUPT
			check.close()
	if error == OK:
		error = _publish_staged_save(staged, path)
	if error != OK:
		if FileAccess.file_exists(staged):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(staged))
		push_error("ember save: cannot publish %s (%s)" % [path, error_string(error)])
		return false
	return true


func _store_staged_save(path: String, bytes: PackedByteArray) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_buffer(bytes)
	file.flush()
	var error := file.get_error()
	file.close()
	return error if stored else ERR_FILE_CANT_WRITE


func _rename_save_file(from: String, to: String) -> Error:
	# Callers never overwrite an existing destination: Windows DirAccess.rename
	# deletes that destination before moving, so the previous save lives beside it.
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))


func _publish_staged_save(staged: String, path: String) -> Error:
	var previous := path + ".previous"
	var had_previous := FileAccess.file_exists(path)
	if FileAccess.file_exists(previous):
		var cleanup_error := DirAccess.remove_absolute(ProjectSettings.globalize_path(previous))
		if cleanup_error != OK:
			return cleanup_error
	if had_previous:
		var preserve_error := _rename_save_file(path, previous)
		if preserve_error != OK:
			return preserve_error
	var publish_error := _rename_save_file(staged, path)
	if publish_error != OK:
		if had_previous:
			# If rollback also fails, retain .previous for the next read/restart.
			_recover_save_file(path)
		return publish_error
	if had_previous:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(previous))
	return OK


func _preserve_equipment_migration_source(path: String) -> bool:
	if not FileAccess.file_exists(path): return true
	var source: Variant = EmberPack.parse_json_file(path)
	if not source is Dictionary or not source.get("party", {}) is Dictionary: return true
	var old_layout := false
	for member in source.get("party", {}).values():
		if member is Dictionary and EmberEquipment.has_legacy_slots(member.get("equipment", {})):
			old_layout = true
			break
	if not old_layout: return true
	var sha := FileAccess.get_sha256(path)
	var backup := path.get_base_dir().path_join("equipment_migration_backups").path_join(path.get_file() + "-" + sha + ".json")
	if FileAccess.file_exists(backup): return FileAccess.get_sha256(backup) == sha
	if not _ensure_parent_directory(backup): return false
	var file := FileAccess.open(backup, FileAccess.WRITE)
	if file == null: return false
	file.store_buffer(FileAccess.get_file_as_bytes(path))
	var error := file.get_error()
	file.close()
	return error == OK and FileAccess.get_sha256(backup) == sha


func _recover_save_file(path: String) -> bool:
	if FileAccess.file_exists(path):
		return true
	var previous := path + ".previous"
	if not FileAccess.file_exists(previous):
		return false
	return _rename_save_file(previous, path) == OK


func _archive_and_remove_saves(paths: Array[String], archive_stem: String, isolated := false) -> Dictionary:
	if not persistence_enabled and not isolated:
		return {"ok": true, "deleted": 0, "archivedPaths": []}
	var existing: Array[String] = []
	for path in paths:
		if FileAccess.file_exists(path):
			existing.append(path)
	if existing.is_empty():
		return {"ok": false, "deleted": 0, "archivedPaths": [], "reason": "missing"}
	var archive_dir := storage_root.path_join(PACK_ID).path_join("deleted_saves")
	if not _ensure_parent_directory(archive_dir.path_join("placeholder")):
		return {"ok": false, "deleted": 0, "archivedPaths": [], "reason": "archive_directory"}
	var stamp := int(Time.get_unix_time_from_system() * 1000.0)
	var archived: Array[String] = []
	for index in existing.size():
		var source := existing[index]
		var suffix := "" if index == 0 else ("_recovery" if source.ends_with(".previous") else "_legacy")
		var archive_path := archive_dir.path_join("%s%s_%d.json" % [archive_stem, suffix, stamp])
		while FileAccess.file_exists(archive_path):
			stamp += 1
			archive_path = archive_dir.path_join("%s%s_%d.json" % [archive_stem, suffix, stamp])
		var source_file := FileAccess.open(source, FileAccess.READ)
		if source_file == null:
			return {"ok": false, "deleted": 0, "archivedPaths": archived, "reason": "read"}
		var bytes := source_file.get_buffer(source_file.get_length())
		source_file.close()
		var archive_file := FileAccess.open(archive_path, FileAccess.WRITE)
		if archive_file == null:
			return {"ok": false, "deleted": 0, "archivedPaths": archived, "reason": "archive_write"}
		archive_file.store_buffer(bytes)
		archive_file.close()
		archived.append(archive_path)
	for source in existing:
		var remove_error := DirAccess.remove_absolute(ProjectSettings.globalize_path(source))
		if remove_error != OK:
			return {
				"ok": false,
				"deleted": 0,
				"archivedPaths": archived,
				"reason": "remove",
			}
	return {"ok": true, "deleted": existing.size(), "archivedPaths": archived, "reason": ""}


func _ensure_parent_directory(path: String) -> bool:
	var absolute_dir := ProjectSettings.globalize_path(path.get_base_dir())
	var dir_error := DirAccess.make_dir_recursive_absolute(absolute_dir)
	if dir_error != OK and dir_error != ERR_ALREADY_EXISTS:
		push_error("ember save: cannot create %s" % absolute_dir)
		return false
	return true


func _migrate_legacy_slot(slot: int) -> bool:
	var clean_slot := _manual_slot(slot)
	var legacy_path := legacy_save_path(clean_slot)
	if not FileAccess.file_exists(legacy_path):
		return false
	var raw: Variant = EmberPack.parse_json_file(legacy_path)
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var legacy: Dictionary = raw
	if (
		int(legacy.get("version", -1)) != LEGACY_SAVE_VERSION
		or str(legacy.get("packId", "")) != PACK_ID
		or int(legacy.get("slot", -1)) != clean_slot
	):
		return false
	var backup_path := migration_backup_path(clean_slot)
	if not FileAccess.file_exists(backup_path):
		if not _ensure_parent_directory(backup_path):
			return false
		var backup := FileAccess.open(backup_path, FileAccess.WRITE)
		if backup == null:
			return false
		backup.store_string(FileAccess.get_file_as_string(legacy_path))
		backup.close()

	var items := _items()
	inventory = EmberEconomy.compact_counts(legacy.get("inventory", {}))
	world_items = {}
	shop_stock = _parse_shop_stock(legacy.get("shopStock", {}))
	opened_chests = _parse_string_array(legacy.get("openedChests", []))
	flags = _parse_flags(legacy.get("flags", {}))
	party = PartyState.new_game(items)
	battle_strategy = PartyState.normalize_battle_strategy([])
	active_hero_ids = PartyState.HERO_IDS.duplicate()
	party_slot_order = PartyState.HERO_IDS.duplicate()
	var leader: Dictionary = party.get(PartyState.LEADER_ID, {})
	leader["equipment"] = _parse_equipment(legacy.get("equipment", {}))
	party[PartyState.LEADER_ID] = leader
	var normalized := PartyState.normalize(party, items)
	party = normalized.get("party", {}).duplicate(true)
	_return_unequipped_items(normalized.get("returnedItems", []), items)
	_restore_historical_weapons(items)
	leader = party.get(PartyState.LEADER_ID, {})
	var old_max: float
	if _is_finite_number(legacy.get("maxHp", null)) and float(legacy.get("maxHp", 0.0)) > 0.0:
		old_max = float(legacy["maxHp"])
	else:
		old_max = _stage_player_hp(str(legacy.get("mapId", _map_id)))
	var old_hp := old_max
	if _is_finite_number(legacy.get("hp", null)):
		old_hp = clampf(float(legacy.get("hp", old_max)), 0.0, old_max)
	var leader_max := int(PartyState.derived_stats(PartyState.LEADER_ID, leader, items).get("maxHp", 1))
	leader["hp"] = clampi(roundi(float(leader_max) * old_hp / maxf(1.0, old_max)), 0, leader_max)
	party[PartyState.LEADER_ID] = leader
	playtime_seconds = maxf(0.0, float(legacy.get("playtimeSeconds", 0.0)))
	# Preserve the historical location in the converted file; relocation is a
	# runtime load decision applied below, never old coordinates on a new map.
	var migration_source := legacy.duplicate(true)
	if not migration_source.has("mapId"):
		migration_source.mapId = EmberMapTransition.RETIRED_MAP_IDS[0]
	_remember_saved_payload(migration_source, false)
	_sync_compatibility_from_party()
	var payload := capture_save("manual", clean_slot)
	payload["migratedFromVersion"] = LEGACY_SAVE_VERSION
	payload["migrationBackup"] = backup_path
	var target_path := save_path(clean_slot)
	if not _write_payload(target_path, payload):
		return false
	active_slot = clean_slot
	_apply_v2_payload(payload, true)
	saved.emit(target_path)
	return true


func _metadata_for_path(path: String, kind: String, slot: int) -> Dictionary:
	if not _recover_save_file(path):
		return _empty_metadata(kind, slot)
	var raw: Variant = EmberPack.parse_json_file(path)
	if typeof(raw) != TYPE_DICTIONARY:
		return _empty_metadata(kind, slot)
	var data: Dictionary = raw
	if str(data.get("packId", "")) != PACK_ID:
		return _empty_metadata(kind, slot)
	return _metadata_from_payload(data, kind, slot)


func _metadata_from_payload(data: Dictionary, kind: String, slot: int) -> Dictionary:
	var saved_at_ms := maxi(0, int(data.get("savedAtMs", 0)))
	var display_unix := floori(float(saved_at_ms) / 1000.0) + int(data.get("timeZoneBiasMinutes", 0)) * 60
	var party_raw: Variant = data.get("party", {})
	var party_count := 1 if int(data.get("version", -1)) == LEGACY_SAVE_VERSION else 0
	var alive_count := 1 if float(data.get("hp", 0.0)) > 0.0 else 0
	var leader_hp := int(data.get("hp", 0))
	if typeof(party_raw) == TYPE_DICTIONARY:
		party_count = 0
		alive_count = 0
		var saved_active := PartyState.normalize_active_hero_ids(data.get("activeHeroIds", null))
		for hero_id in saved_active:
			var raw_member: Variant = party_raw.get(hero_id, {})
			if typeof(raw_member) != TYPE_DICTIONARY:
				continue
			party_count += 1
			var member_hp := int(raw_member.get("hp", 0))
			if member_hp > 0:
				alive_count += 1
			if hero_id == saved_active[0]:
				leader_hp = member_hp
	return {
		"exists": true,
		"kind": kind,
		"slot": slot,
		"version": int(data.get("version", -1)),
		"savedAtMs": saved_at_ms,
		"savedAtText": Time.get_datetime_string_from_unix_time(display_unix, true) if saved_at_ms > 0 else "",
		"playtimeSeconds": maxf(0.0, float(data.get("playtimeSeconds", 0.0))),
		"mapId": str(data.get("mapId", EmberMapTransition.DEFAULT_MAP_ID)),
		"partyCount": party_count,
		"aliveCount": alive_count,
		"leaderHp": leader_hp,
		"activeManualSlot": _manual_slot(data.get("activeManualSlot", active_slot)),
		"migrationPending": false,
	}


func _empty_metadata(kind: String, slot: int) -> Dictionary:
	return {
		"exists": false,
		"kind": kind,
		"slot": slot,
		"version": -1,
		"savedAtMs": 0,
		"savedAtText": "",
		"playtimeSeconds": 0.0,
		"mapId": "",
		"partyCount": 0,
		"aliveCount": 0,
		"leaderHp": 0,
		"migrationPending": false,
	}


func _sync_party_from_compatibility() -> void:
	var items := _items()
	if party.is_empty():
		party = PartyState.new_game(items)
	var leader: Dictionary = party.get(PartyState.LEADER_ID, {})
	# Preserve raw legacy keys until Party normalization returns retired items.
	leader["equipment"] = equipment.duplicate(true)
	var derived := PartyState.derived_stats(PartyState.LEADER_ID, leader, items)
	leader["hp"] = clampi(roundi(hp), 0, int(derived.get("maxHp", 1)))
	party[PartyState.LEADER_ID] = leader
	var normalized := PartyState.normalize(party, items)
	party = normalized.get("party", {}).duplicate(true)
	_return_unequipped_items(normalized.get("returnedItems", []), items)
	_sync_compatibility_from_party(PartyState._member_view_from_normalized(party, PartyState.LEADER_ID, items))


func _restore_historical_weapons(items: Dictionary) -> void:
	# Use the historical grant, independent of subsequent edits to the new-game recipe.
	var owned := inventory.duplicate()
	for member: Dictionary in party.values():
		for item_id in member.equipment.values():
			if item_id != null: owned[item_id] = true
	for record: Dictionary in world_items.values():
		if int(record.count) > 0: owned[record.itemId] = true
	for hero: String in HISTORICAL_STARTING_WEAPONS:
		var item_id: String = HISTORICAL_STARTING_WEAPONS[hero]
		if not party.has(hero) or owned.has(item_id) or party[hero].equipment.weapon != null:
			continue
		var item: Dictionary = items.get(item_id, {})
		if "weapon" in EmberEquipment.slots_for_item(item) and PartyState.equipment_allowed(item, hero):
			party[hero].equipment.weapon = item_id


func _return_unequipped_items(item_ids: Array, _catalog: Dictionary) -> void:
	for raw_id in item_ids:
		var item_id := str(raw_id)
		# A recovery is not a loot grant. Stack caps cannot destroy owned instances.
		inventory[item_id] = int(inventory.get(item_id, 0)) + 1


func _sync_compatibility_from_party(view: Dictionary = {}) -> void:
	if party.is_empty():
		return
	# Mutating callers still use the validating path. A caller that just
	# normalized the party can pass its leader view without another full pass.
	if view.is_empty():
		view = PartyState.member_view(party, PartyState.LEADER_ID, _items())
	if view.is_empty():
		return
	equipment = EmberEquipment.normalize(view.get("equipment", {}))
	hp = float(view.get("hp", 0))
	max_hp = float(view.get("maxHp", 1))


func _items() -> Dictionary:
	if not _item_definitions_cache_ready:
		# Item definitions are read-only during a play session. Keeping one snapshot
		# avoids reparsing the legacy catalog and reloading every native item for a
		# label, Tab switch or follower refresh.
		_item_definitions_cache = EmberInteractionContent.item_definitions()
		_item_definitions_cache_ready = true
	return _item_definitions_cache


func _manual_slot(value: Variant) -> int:
	return clampi(int(value), 0, MANUAL_SLOT_COUNT - 1)


func _current_save_position() -> Vector3:
	if is_instance_valid(_player):
		return _player.global_position if _player.is_inside_tree() else _player.position
	if _saved_map_id == _map_id:
		var x := float(_saved_x) if _is_number(_saved_x) else 0.0
		var y := float(_saved_y) if _is_number(_saved_y) else 0.0
		var elev := float(_saved_elev) if _is_number(_saved_elev) else 0.0
		return Vector3(x, elev, y)
	return Vector3.ZERO


func _remember_saved_payload(data: Dictionary, pending: bool) -> void:
	_saved_map_id = str(data.get("mapId", _map_id)).strip_edges()
	_map_id = _saved_map_id if not _saved_map_id.is_empty() else _map_id
	_saved_x = data.get("x", null)
	_saved_y = data.get("y", null)
	_saved_elev = data.get("elev", null)
	var raw_tile: Variant = data.get("tile", {})
	_saved_tile = raw_tile.duplicate(true) if typeof(raw_tile) == TYPE_DICTIONARY else {"tx": 0, "ty": 0}
	_restore_pending = pending
	_saved_spawn_at_entry = false
	if pending: _resolve_saved_location()


func _resolve_saved_location() -> void:
	var destination := EmberMapTransition.saved_destination(_saved_map_id)
	if not bool(destination.at_entry): return
	_saved_map_id = str(destination.map_id)
	_map_id = _saved_map_id
	_saved_spawn_at_entry = true
	_saved_x = null
	_saved_y = null
	_saved_elev = null
	_saved_tile = {}



func _parse_shop_stock(raw: Variant) -> Dictionary:
	var result := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return result
	for raw_shop_id in raw:
		var shop_id := str(raw_shop_id).strip_edges()
		if not shop_id.is_empty():
			result[shop_id] = EmberEconomy.normalize_stock_counts(raw[raw_shop_id])
	return result


func _parse_string_array(raw: Variant) -> Array:
	var result: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return result
	for value in raw:
		var text := str(value).strip_edges()
		if not text.is_empty() and text not in result:
			result.append(text)
	return result


func _parse_equipment(raw: Variant) -> Dictionary:
	return raw.duplicate(true) if raw is Dictionary else {}


func _parse_flags(raw: Variant) -> Dictionary:
	var result := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return result
	for raw_id in raw:
		var flag_id := str(raw_id).strip_edges()
		var value: Variant = raw[raw_id]
		if not flag_id.is_empty() and _is_flag_value(value):
			result[flag_id] = _normalize_flag_value(value)
	return result


func _chest_key(map_id: String, region_id: String) -> String:
	return "%s:%s" % [map_id.strip_edges(), region_id.strip_edges()]


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


func _is_finite_number(value: Variant) -> bool:
	return _is_number(value) and is_finite(float(value))


func _is_flag_value(value: Variant) -> bool:
	return (
		typeof(value) == TYPE_BOOL
		or typeof(value) == TYPE_STRING
		or _is_number(value)
	)


func _normalize_flag_value(value: Variant) -> Variant:
	if typeof(value) == TYPE_FLOAT and is_finite(float(value)):
		var rounded := roundi(float(value))
		if is_equal_approx(float(value), float(rounded)):
			return rounded
	return value


func _stage_player_hp(map_id: String) -> float:
	var raw: Variant = EmberPack.parse_json_file(EmberPack.stage_path(map_id.strip_edges()))
	if typeof(raw) != TYPE_DICTIONARY:
		return DEFAULT_MAX_HP
	var value: Variant = raw.get("playerHp", DEFAULT_MAX_HP)
	if not _is_finite_number(value) or float(value) <= 0.0:
		return DEFAULT_MAX_HP
	return float(value)
