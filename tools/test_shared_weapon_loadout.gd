extends SceneTree
## Canonical inventory, saved equipment, and the weapon the studio binds to it.
const Profile = preload("res://addons/animation_workshop/profile.gd")
const Store = preload("res://addons/ember_import/ember_item_store.gd")
const LIBRARY := "res://content/animation_workshop/hoshi.tres"

var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition: failures.append(message)

func _run() -> void:
	var state := EmberExploreState.new()
	state.storage_root = "user://ember-tests/shared-weapon-loadout/%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	state.legacy_storage_root = state.storage_root.path_join("old")
	check(state.reset_new_game(), "canonical recipe failed validation")
	var profile := Profile.read(load(LIBRARY))
	for hero: String in ["protagonist", "mira"]:
		var weapon := "sword" if hero == "protagonist" else "staff"
		var definition := EmberItemCatalog.definition(weapon)
		check(Store.validation_errors(definition).is_empty(), weapon + " rejected by the item editor")
		check(state.inventory_view_for_member(hero).equipment.weapon == weapon, hero + " HUD loadout")
		check(profile.items[weapon].get("equipment_item", "") == weapon, weapon + " studio ownership")
		check(not state.inventory.has(weapon), weapon + " duplicated in bag")
	var legacy := state.capture_save()
	legacy.erase("loadoutRevision")
	for member: Dictionary in legacy.party.values():
		member.equipment.weapon = null
	state._apply_v2_payload(legacy, false)
	check(state.party.protagonist.equipment.weapon == "sword" and state.party.mira.equipment.weapon == "staff", "legacy visual weapons missing")
	check(state.unequip_slot_for_member("protagonist", "weapon").ok, "unequip sword")
	check(state.save_slot(0), "write isolated save")
	check(state.reset_new_game() and state.load_slot(0), "load saved slot")
	var saved := state.capture_save()
	check(state.party.protagonist.equipment.weapon == null and state.inventory.get("sword", 0) == 1, "unequipped sword restored on reload")
	saved.inventory.erase("sword")
	state._apply_v2_payload(saved, false)
	check(state.party.protagonist.equipment.weapon == null, "discarded weapon restored on reload")
	legacy.party.protagonist.equipment.weapon = "staff"
	legacy.inventory.sword = 1
	state._apply_v2_payload(legacy, false)
	check(state.party.mira.equipment.weapon == null and state.party.protagonist.equipment.weapon == "staff" and state.inventory.get("sword", 0) == 1, "legacy migration overrode another owner")
	_check_v1_slot(state, 1, {}, {"coin": 5}, "sword", "staff")
	_check_v1_slot(state, 2, {"weapon": "staff", "body": "traveler_tunic"}, {"coin": 9, "sword": 1}, "staff", null)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(state.save_path(0)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(state.autosave_path()))
	state.free()
	for message in failures: push_error(message)
	print("SHARED_WEAPON_LOADOUT ", "PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)

func _check_v1_slot(state: EmberExploreState, slot: int, gear: Dictionary, bag: Dictionary, kai_weapon: String, mira_weapon: Variant) -> void:
	var path := state.legacy_save_path(slot)
	var payload := {"version": 1, "packId": EmberExploreState.PACK_ID, "slot": slot, "equipment": gear, "inventory": bag, "hp": 10, "maxHp": 20}
	var original := JSON.stringify(payload)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		failures.append("could not write v1 fixture")
		return
	file.store_string(original)
	file.close()
	check(state.load_slot(slot), "open untouched v1 slot %d" % slot)
	check(FileAccess.get_file_as_string(state.migration_backup_path(slot)) == original, "v1 backup mismatch")
	check(state.load_slot(slot), "reopen converted v1 slot")
	check(state.party.protagonist.equipment.weapon == kai_weapon and state.party.mira.equipment.weapon == mira_weapon, "v1 starter ownership")
	check(state.inventory == bag and state.party.protagonist.equipment.armor == gear.get("body"), "v1 bag or armor changed")
	for saved_path: String in [path, state.migration_backup_path(slot), state.save_path(slot)]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(saved_path))
