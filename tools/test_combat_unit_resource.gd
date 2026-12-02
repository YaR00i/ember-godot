extends SceneTree
## D2.2d gate: combatants are authored Resources shared by Encounter Inspector
## and the existing pure combat snapshot/resolver.

const Catalog := preload("res://scripts/prototypes/ember_combat_unit_catalog.gd")
const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const UnitPanel := preload("res://addons/ember_import/ember_combat_unit_inspector_panel.gd")
const EncounterPanel := preload("res://addons/ember_import/ember_encounter_inspector_panel.gd")
const EncounterCatalog := preload("res://scripts/prototypes/ember_encounter_catalog.gd")
const ActorAnimations := preload("res://scripts/ember_actor_animations.gd")


func _init() -> void:
	quit(_run())


func _run() -> int:
	var errors: Array[String] = []
	_test_catalog(errors)
	_test_runtime_projection(errors)
	_test_unit_inspector(errors)
	_test_consumables_roundtrip(errors)
	_test_field_profiles(errors)
	_test_encounter_roster_undo(errors)
	if not errors.is_empty():
		printerr("FAIL combat unit Resource")
		for error in errors:
			printerr(" - ", error)
		return 1
	print("PASS combat unit Resource")
	print("  the shared roster includes the prototype party and the current encounter enemies")
	print("  runtime snapshots copy movement/Jump/weight/actions without mutating content")
	print("  unit and encounter Inspectors expose visual roster authoring with Undo/Redo")
	print("  enemy AI reads its authored reusable profile")
	print("  field profiles keep appearance and patrol outside battle stats; use the existing Inspector and save/reopen")
	return 0


func _test_catalog(errors: Array[String]) -> void:
	var expected := PackedStringArray(["mira", "orik", "protagonist", "raider", "sena", "warden", "wisp"])
	var ids := PackedStringArray(Catalog.ids())
	for unit_id in expected:
		if unit_id not in ids:
			errors.append("combat unit catalog lost %s" % unit_id)
	for unit in Catalog.resources():
		var validation := unit.validation_errors(Combat.action_ids())
		if not validation.is_empty():
			errors.append("unit %s is invalid: %s" % [unit.unit_id, " | ".join(validation)])
	var prototype := ["mira", "orik", "sena", "protagonist", "wisp", "raider", "warden"]
	var ordered := Catalog.definitions().keys().filter(func(id: String) -> bool: return id in prototype)
	if ordered != prototype:
		errors.append("authored prototype roster order was not preserved")
	var heroes := Catalog.ids("hero")
	var enemies := Catalog.ids("enemy")
	if heroes.size() + enemies.size() != ids.size() or heroes.any(func(id: String) -> bool: return id in enemies) \
			or "protagonist" not in heroes or "wisp" not in enemies or "lake_marksman" not in enemies:
		errors.append("team-filtered combat unit catalog is incorrect")
	var archer := Catalog.definition("lake_marksman")
	if "kindle" not in archer.get("actions", []) or int(archer.get("mp", 0)) < int(Combat.action_definition("kindle").mpCost):
		errors.append("the shared archer card cannot pay for a surface ignition")
	var source := Catalog.resource("mira")
	var path := "user://combat_unit_roundtrip.tres"
	if source == null or ResourceSaver.save(source, path) != OK:
		errors.append("combat unit Resource could not be saved")
	else:
		var reopened := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as EmberCombatUnitResource
		if reopened == null or reopened.content_signature() != source.content_signature():
			errors.append("combat unit Resource changed after save/reopen")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_runtime_projection(errors: Array[String]) -> void:
	var mira_resource := Catalog.resource("mira")
	var wisp_resource := Catalog.resource("wisp")
	var state := Combat.initial_state()
	var mira := Combat.unit_definition(state, "mira")
	var wisp := Combat.unit_definition(state, "wisp")
	if mira_resource == null or wisp_resource == null:
		return
	if (
		int(mira.get("maxHp", 0)) != mira_resource.max_hp
		or int(mira.get("maxMp", -1)) != mira_resource.max_mp
		or int(mira.get("speed", 0)) != mira_resource.speed
		or int(mira.get("str", 0)) != mira_resource.strength
		or int(mira.get("mag", 0)) != mira_resource.magic
		or int(mira.get("def", -1)) != mira_resource.defense
		or int(mira.get("res", -1)) != mira_resource.resistance
		or int(mira.get("acc", 0)) != mira_resource.accuracy
		or int(mira.get("luck", -1)) != mira_resource.luck
		or int((mira.get("resistances", {}) as Dictionary).get("water", 0)) != mira_resource.water_resistance
		or int((mira.get("resistances", {}) as Dictionary).get("air", 0)) != mira_resource.air_resistance
		or int((mira.get("resistances", {}) as Dictionary).get("earth", 0)) != mira_resource.earth_resistance
		or int(mira.get("jumpHeight", -1)) != mira_resource.jump_height
		or int(mira.get("weightClass", -1)) != mira_resource.weight_class
		or int(mira.get("level", -1)) != mira_resource.combat_level
		or str(mira.get("creatureType", "")) != mira_resource.creature_type_id()
		or str(mira.get("sizeLabel", "")) != mira_resource.size_label()
		or int(mira.get("pushResistance", -1)) != mira_resource.push_resistance
		or mira.get("battleColor", Color.BLACK) != mira_resource.battle_color
		or (mira.get("actions", []) as Array) != Array(mira_resource.action_ids)
	):
		errors.append("runtime unit snapshot drifted from authored Resource")
	if str(wisp.get("aiProfileId", "")) != wisp_resource.ai_profile_id:
		errors.append("enemy snapshot lost its authored AI profile")
	if (
		str(wisp.get("creatureType", "")) != "spirit"
		or int((wisp.get("statusResistances", {}) as Dictionary).get("frozen", 0)) != 1
	):
		errors.append("enemy snapshot lost study type or deterministic effect resistance")
	if str(wisp.get("lootTableId", "")) != wisp_resource.loot_table.table_id:
		errors.append("enemy snapshot lost its authored loot table")
	var units: Dictionary = state.get("units", {})
	mira["hp"] = 1
	units["mira"] = mira
	state["units"] = units
	if mira_resource.max_hp != 18:
		errors.append("mutable battle snapshot changed the authored unit Resource")
	_force_turn(state, "wisp")
	var command := Combat.enemy_command(state)
	if (
		str(command.get("aiProfileId", "")) != wisp_resource.ai_profile_id
		or str(command.get("actionId", "")) != "enemy_strike"
	):
		errors.append("enemy command ignored the Resource AI profile")


func _test_unit_inspector(errors: Array[String]) -> void:
	var unit := Catalog.resource("warden")
	var panel := UnitPanel.new() as EmberCombatUnitInspectorPanel
	panel.setup(unit)
	if (
		panel.find_child("CombatUnitSwatch", true, false) == null
		or panel.find_child("CombatUnitSummary", true, false) == null
		or panel.find_child("CombatUnitValidation", true, false) == null
		or panel.find_child("CombatUnitLootTablePicker", true, false) == null
	):
		errors.append("combat unit Inspector lost visual summary, validation or loot picker")
	var summary := panel.find_child("CombatUnitSummary", true, false) as Label
	if summary == null or "MP " not in summary.text or "Тип Конструкт" not in summary.text or "стойкость 1" not in summary.text:
		errors.append("combat unit Inspector does not expose MP and authored study data")
	panel.free()


func _test_consumables_roundtrip(errors: Array[String]) -> void:
	var archer := Catalog.resource("lake_marksman")
	if archer == null or archer.combat_consumables.get("rain_flask") != 1:
		errors.append("the shared archer card lacks its flask")
		return
	var kit := archer.duplicate(true) as EmberCombatUnitResource
	kit.combat_consumables = {"lamp_oil": 2}
	var path := "user://combat_unit_kit_roundtrip.tres"
	if not kit.validation_errors(Combat.action_ids()).is_empty() or ResourceSaver.save(kit, path) != OK:
		errors.append("an authored oil kit could not be saved")
		return
	var reopened := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as EmberCombatUnitResource
	if reopened == null or reopened.content_signature() != kit.content_signature() or reopened.to_definition().carriedItems.get("lamp_oil") != 2:
		errors.append("enemy item quantities did not survive save and reopen")
	var panel := UnitPanel.new() as EmberCombatUnitInspectorPanel
	panel.setup(kit)
	if not str(panel.find_child("CombatUnitSummary", true, false).text).contains("Ламповое масло ×2"):
		errors.append("enemy supplies are missing from the Unit Inspector summary")
	panel.free()
	kit.combat_consumables = {"unknown_item": 1}
	if kit.validation_errors(Combat.action_ids()).is_empty():
		errors.append("an unknown enemy consumable passed validation")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_encounter_roster_undo(errors: Array[String]) -> void:
	var source := EncounterCatalog.definition("colored_crossing_demo")
	if source == null:
		errors.append("encounter fixture unavailable for roster authoring")
		return
	var encounter := source.duplicate(true) as EmberEncounterResource
	var history := UndoRedo.new()
	var panel := EncounterPanel.new() as EmberEncounterInspectorPanel
	panel.setup(encounter, null, history)
	if (
		panel.find_child("EncounterRoster_hero_0", true, false) == null
		or panel.find_child("EncounterRoster_enemy_0", true, false) == null
		or panel.find_child("EncounterUnitPicker_hero", true, false) == null
	):
		errors.append("Encounter Inspector lost visual roster controls")
	var before := encounter.party_unit_ids.duplicate()
	panel.call("_move_unit", "hero", 0, 1)
	if encounter.party_unit_ids.size() < 2 or encounter.party_unit_ids[0] != before[1]:
		errors.append("Encounter visual roster did not change deployment order")
	else:
		history.undo()
		if encounter.party_unit_ids != before:
			errors.append("Encounter roster Undo did not restore order")
		history.redo()
		if encounter.party_unit_ids[0] != before[1]:
			errors.append("Encounter roster Redo did not restore authored order")
	history.clear_history(false)
	history.free()
	panel.free()


func _test_field_profiles(errors: Array[String]) -> void:
	var units: Dictionary = {}
	for unit in Catalog.resources("enemy"):
		units[unit.unit_id] = unit
	for unit_id in [
		"shore_boar", "lake_forest_fox", "lake_reed_fox", "lake_armored_beetle",
		"lake_bank_beaver", "lake_marksman", "lake_storm_wisp",
	]:
		var unit := units.get(unit_id) as EmberCombatUnitResource
		if unit == null or unit.field_profile == null:
			errors.append("%s has no profile for a live field encounter" % unit_id)
			continue
		var profile := unit.field_profile
		if profile.visual_scene != null:
			var visual := profile.visual_scene.instantiate()
			var player := ActorAnimations.player_in(visual)
			for clip in [profile.idle_animation, profile.walk_animation, profile.run_animation, profile.attack_animation]:
				if not clip.is_empty() and (player == null or not player.has_animation(clip)):
					errors.append("%s assigns missing field animation %s" % [unit_id, clip])
			visual.free()
		elif not profile.use_combat_marker or unit_id not in ["lake_marksman", "lake_storm_wisp"]:
			errors.append("%s is missing its authored presentation" % unit_id)
	var source := units.get("shore_boar") as EmberCombatUnitResource
	if source == null or source.field_profile == null:
		return
	var unit := source.duplicate() as EmberCombatUnitResource
	var original := unit.field_profile
	var edited := original.duplicate() as EmberFieldEnemyProfile
	edited.search_seconds = 1.7
	var history := UndoRedo.new()
	var panel := UnitPanel.new() as EmberCombatUnitInspectorPanel
	panel.setup(unit, null, history)
	if panel.find_child("CombatUnitFieldProfileEditor", true, false) == null:
		errors.append("the existing Unit Inspector is missing the field profile")
	panel.call("_commit_field_profile", edited)
	if unit.field_profile != edited:
		errors.append("editing the field profile did not update the Unit")
	history.undo()
	if unit.field_profile != original:
		errors.append("field profile Undo did not restore the former Resource")
	history.redo()
	if unit.field_profile != edited:
		errors.append("field profile Redo did not restore the selected Resource")
	if source.to_definition() != unit.to_definition():
		errors.append("exploration settings changed the combat snapshot")
	var saved := "user://combat_unit_field_profile_roundtrip.tres"
	if ResourceSaver.save(unit, saved) != OK:
		errors.append("the Unit and its edited field profile cannot be saved")
	else:
		var reopened := ResourceLoader.load(saved, "", ResourceLoader.CACHE_MODE_IGNORE) as EmberCombatUnitResource
		if reopened == null or reopened.field_profile == null:
			errors.append("the Unit lost its field profile after reopening")
		elif (
			not is_equal_approx(reopened.field_profile.search_seconds, edited.search_seconds)
			or reopened.field_profile.visual_scene.resource_path != original.visual_scene.resource_path
		):
			errors.append("the edited behavior or the shared visual changed after reopening")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(saved))
	edited.visual_scene = null
	if unit.validation_errors(Combat.action_ids()).is_empty():
		errors.append("an empty presentation passed field profile validation")
	history.clear_history(false)
	history.free()
	panel.free()


func _force_turn(state: Dictionary, active_id: String) -> void:
	var units: Dictionary = state.get("units", {})
	for raw_id in units:
		var unit: Dictionary = units[raw_id]
		unit["nextAt"] = 0.0 if str(raw_id) == active_id else 100.0
		units[raw_id] = unit
	state["units"] = units
