extends "res://tools/test_combat_playtest.gd"
## Native actions and world interactions with a second process for continuation.

const BOOK := "cold_current_manual"
const SOURCE := "ability:response_stance"
var _chill_used := false
var _story_bytes := PackedByteArray()
var _phase := "record"
var _defense_impacts: Array[Dictionary] = []


func _fixture_directory() -> String:
	var args := OS.get_cmdline_user_args()
	var phase := "resume" if "--resume-training" in args else "retry" if "--retry-training" in args else "record"
	if "--cover-training" in args:
		phase = "cover"
	return "user://ember-tests/training-" + phase


func _run() -> void:
	_phase = "resume" if "--resume-training" in OS.get_cmdline_user_args() else "record"
	if "--125-training" in OS.get_cmdline_user_args():
		root.content_scale_factor = 1.25
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	if _phase == "record":
		_progress.persistence_enabled = true
		_progress.set_flag("training_story_guard", true, false)
		_progress.save_autosave()
		_story_bytes = FileAccess.get_file_as_bytes(_progress.autosave_path())
		await super._run()
		return
	if not _check(_setup.progress_isolated and RenderingServer.get_current_rendering_method() == "forward_plus", "isolated Forward+ resume"):
		return
	create_timer(120.0, true).timeout.connect(func(): _check(false, "training resume time limit"))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	root.size = Vector2i(1920, 1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	# The new process must read the exact slot and the original story bytes.
	var source_dir := "user://ember-tests/training-record"
	_progress.storage_root = source_dir.path_join("save-v2")
	_progress.persistence_enabled = true
	var saved: Dictionary = _progress.read_dungeon_run().get("data", {})
	_story_bytes = FileAccess.get_file_as_bytes(_progress.autosave_path())
	if not _check(not saved.is_empty() and not _story_bytes.is_empty() and _progress.load_autosave(),
			"previous process left a real checkpoint and story save"):
		return
	change_scene_to_file(START)
	await scene_changed
	await _escape()
	current_scene.find_child("ExploreMaps", true, false).pressed.emit()
	var picker := current_scene.find_child("ExploreTestLocations", true, false) as OptionButton
	for index in picker.item_count:
		if picker.get_item_metadata(index) == MapId:
			picker.select(index)
			picker.item_selected.emit(index)
			break
	current_scene.find_child("ExploreDungeonContinue", true, false).pressed.emit()
	await scene_changed
	_dungeon = current_scene
	var after := _progress.combat_party_snapshot()
	var canonical: Dictionary = JSON.parse_string(JSON.stringify(after))
	print("NATIVE_TRAINING_RESUME ", {"cleared": _dungeon.cleared_count,
		"partyMatches": canonical == saved.explore.party, "mira": after.mira.get("abilities", {}),
		"orik": after.orik.get("abilities", {}), "storyMatches": _story_unchanged()})
	if not _check(_dungeon.cleared_count == 2 and canonical == saved.explore.party
			and "chill" in after.mira.abilities.ready_active
			and "response_stance" in after.orik.abilities.ready_passive and _story_unchanged(),
			"cold Continue restores techniques, readiness, equipment, resources and story bytes"):
		return
	await _capture("08-cold-continue")
	var host: Node = _dungeon.hosts[_dungeon._fight_slots.find(Layout.FINAL_SLOT)]
	_place_for_field_contact(_dungeon, host)
	if await _attach(host):
		var state: Dictionary = _hud.state_snapshot()
		if _check("chill" in state.units.mira.actions and state.units.orik.reactionState[SOURCE].remaining == 1,
				"cold Continue rebuilds the next encounter from saved abilities"):
			print("NATIVE_TRAINING PASS cold Continue, combat snapshot and unchanged story save")
			quit()


func _opening_seed(encounter_id: String) -> int:
	var template := DUNGEON_SCENE.instantiate()
	var recipes: Array = template.battle_room_types
	var sides: Array = template.side_room_types
	var tiers: Array[int] = []
	for recipe in recipes:
		tiers.append(recipe.difficulty)
	template.free()
	for seed in range(1, 200):
		var draw := Layout.choose_room_types(seed, tiers, sides.size())
		if str(recipes[draw.battles[0]].encounters[0].encounter_id) == encounter_id and not sides[draw.side].pressure_cache:
			return seed
	return 0


func _before_dungeon_contact() -> bool:
	var leader := _progress.exploration_leader_id
	var world_actor: String = _dungeon._player.controlled_hero_id
	await _escape()
	var tools := _dungeon.find_child("JourneyMaps", true, false) as Button
	await _click(tools.get_global_rect().get_center())
	var toggle := _dungeon.find_child("DungeonTrainingTrial", true, false) as CheckButton
	if not _check(toggle != null and not toggle.button_pressed, "test training starts opt-in"):
		return false
	await _reveal_and_click(toggle)
	if not _check(toggle.button_pressed, "existing tools enable training"):
		return false
	await _escape()
	var chest := _dungeon.get_node_or_null("Map/Regions/RunChest") as EmberRegion
	if not _check(chest != null and chest.chest_is_accessible(), "published cache is accessible"):
		return false
	_dungeon._player.global_position = chest.global_position + Vector3(0, 0.1, 1)
	chest.activate()
	if not _check(_progress.inventory.get(BOOK, 0) == 1, "actual chest grants the manual"):
		return false
	await _key(KEY_I)
	var list := _dungeon.find_child("JourneyItems", true, false) as ItemList
	for index in list.item_count:
		if list.get_item_metadata(index) == BOOK:
			list.select(index)
			list.item_selected.emit(index)
			break
	var read := _dungeon.find_child("JourneyItemAction", true, false) as Button
	await _click(read.get_global_rect().get_center())
	var popup := _dungeon.find_child("JourneyRecipients", true, false) as PopupMenu
	for index in popup.item_count:
		var recipient: Dictionary = popup.get_item_metadata(index)
		if recipient.hero == "mira" and not popup.is_item_disabled(index):
			popup.id_pressed.emit(index)
			popup.hide()
			break
	if not _check(not _progress.inventory.has(BOOK) and "chill" in _progress.party_member_view("mira").abilities.known_active, "read the book in Airy Journey"):
		return false
	await _capture("01-book-learned")
	var tab := _dungeon.find_child("JourneyTab_abilities", true, false) as Button
	await _click(tab.get_global_rect().get_center())
	_select_hero("mira")
	if not await _pick_ability("gust"):
		return false
	var prepare := _dungeon.find_child("JourneyAbilityPrepare", true, false) as Button
	await _click(prepare.get_global_rect().get_center())
	if not await _pick_ability("chill"):
		return false
	await _click(prepare.get_global_rect().get_center())
	await _capture("02-mira-techniques")
	await _escape()
	if paused:
		await _escape()
	await _escape()
	await _click(tools.get_global_rect().get_center())
	var library := _dungeon.find_child("DungeonTrainingLibrary", true, false) as Button
	await _reveal_and_click(library)
	await _escape()
	if paused:
		await _escape()
	await _key(KEY_U)
	await _click(tab.get_global_rect().get_center())
	_select_hero("orik")
	var mastery := _dungeon.find_child("JourneyAbility_passive", true, false) as Button
	await _click(mastery.get_global_rect().get_center())
	if not await _pick_ability("response_stance"):
		return false
	prepare.grab_focus()
	await _key(KEY_ENTER)
	await _pad(JOY_BUTTON_A)
	if not _check(not "response_stance" in _progress.party_member_view("orik").abilities.ready_passive,
			"focused action accepts gamepad input"):
		return false
	await _pad(JOY_BUTTON_A)
	await _capture("03-orik-mastery")
	if not _check(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(prepare.get_global_rect()),
			"focused preparation action fits the visible menu"):
		return false
	var after := _progress.combat_party_snapshot()
	print("NATIVE_TRAINING_MENU ", {"mira": after.mira.abilities.ready_active, "orik": after.orik.abilities.ready_passive,
		"leader": [_progress.exploration_leader_id, leader], "actor": [_dungeon._player.controlled_hero_id, world_actor]})
	if not _check("chill" in after.mira.abilities.ready_active and "gust" not in after.mira.abilities.ready_active
			and "response_stance" in after.orik.abilities.ready_passive and _progress.exploration_leader_id == leader
			and _dungeon._player.controlled_hero_id == world_actor,
			"mouse, keyboard and viewed hero do not change the exploration leader"):
		return false
	await _escape()
	if paused:
		await _escape()
	return _check(not paused, "Airy Journey returns control to the dungeon")


func _reveal_and_click(button: Button) -> void:
	var ancestor := button.get_parent()
	while ancestor != null and not ancestor is ScrollContainer:
		ancestor = ancestor.get_parent()
	if ancestor != null:
		ancestor.ensure_control_visible(button)
		await process_frame
	await _click(button.get_global_rect().get_center())


func _select_hero(id: String) -> void:
	var option := _dungeon.find_child("JourneyHero", true, false) as OptionButton
	for index in option.item_count:
		if option.get_item_metadata(index) == id:
			option.select(index)
			option.item_selected.emit(index)
			return


func _pick_ability(id: String) -> bool:
	var list := _dungeon.find_child("JourneyAbilityList", true, false) as ItemList
	for index in list.item_count:
		if list.get_item_metadata(index) == id:
			list.select(index)
			list.item_selected.emit(index)
			await process_frame
			return true
	return _check(false, "ability in the real menu: " + id)


func _pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame
	var released := event.duplicate() as InputEventJoypadButton
	released.pressed = false
	Input.parse_input_event(released)
	Input.flush_buffered_events()
	await process_frame


func _pick(state: Dictionary) -> Dictionary:
	if not _chill_used and Combat.current_unit_id(state) == "mira":
		for target in Grid.approach_target_ids(state, "chill"):
			return {"action": "chill", "target": target, "basic": false, "capture": true}
	return super._pick(state)


func _record_contact(phase: StringName, solved: Dictionary) -> void:
	super._record_contact(phase, solved)
	if phase == &"impact" and solved.get("actionId") == "chill" and solved.get("actorId") == "mira":
		_chill_used = true


func _probe_timing() -> bool:
	var state: Dictionary = _hud.state_snapshot()
	var foe := ""
	for unit: Dictionary in state.units.values():
		if unit.team == "enemy" and int(unit.hp) > 0:
			foe = unit.id
			break
	if not _check(not foe.is_empty() and _reaction_positions(state, foe), "real room provides a lane for an interception"):
		return false
	state.units.protagonist.hp = 1
	for unit: Dictionary in state.units.values():
		unit.nextAt = 400.0
	state.units.orik.nextAt = 0.0
	_hud._state = state
	_hud._refresh()
	await _settle()
	await _play(state, {"action": "orik_barrier", "target": "orik", "basic": false})
	await _settle()
	state = _hud.state_snapshot()
	if not _check(state.turn > 1 and Status.has(state.units.orik, "ward_barrier"), "real Compass command supplies the barrier"):
		return false
	for unit: Dictionary in state.units.values():
		unit.nextAt = 400.0
	state.units.orik.nextAt = 0.0
	_hud._state = state
	_hud._refresh()
	await _settle()
	await _play(state, {"action": "orik_intercept", "target": "protagonist", "basic": false})
	await _settle()
	state = _hud.state_snapshot()
	if not _check(Status.has(state.units.orik, "warden_cover"), "real Compass command provides the chosen cover"):
		return false
	for unit: Dictionary in state.units.values():
		unit.nextAt = 130.0
	state.units.sena.nextAt = 60.0
	state.units[foe].nextAt = 0.0
	state.units[foe].actions = ["enemy_strike"]
	var exposed := state.duplicate(true)
	exposed.units.orik.statuses.erase("warden_cover")
	exposed.units.orik.reactionState.erase("warden_cover")
	var packet := {}
	var unprotected_damage := 0
	for seed in range(1, 150):
		state.rngSeed = seed
		exposed.rngSeed = seed
		packet = Grid.command_preview(state, "enemy_strike", "protagonist", state.units[foe].cell)
		var direct := Grid.command_preview(exposed, "enemy_strike", "protagonist", exposed.units[foe].cell)
		unprotected_damage = int(direct.get("damage", {}).get("protagonist", 0))
		if packet.get("targetId") == "orik" and packet.has("counter") and unprotected_damage >= exposed.units.protagonist.hp:
			break
	if not _check(packet.has("counter") and unprotected_damage >= exposed.units.protagonist.hp
			and packet.counter.reactionEvents[0].get("abilityId") == "response_stance"
			and packet.get("reactionEvents", []).any(func(row: Dictionary) -> bool: return row.kind == "barrier" and row.amount > 0),
			"normal resolver chooses a single passive response on the covered hit"):
		return false
	var after := Combat.commit(state, packet)
	_world.action_phase.connect(_record_defense_impact)
	_hud._queue_world_animation(state, packet, after)
	_hud._state = after
	_hud._refresh()
	await _settle()
	await _capture("09-cover-barrier-and-passive")
	print("NATIVE_TRAINING COVER ", JSON.stringify({"impacts": _defense_impacts,
		"orikMp": [state.units.orik.mp, after.units.orik.mp], "orikReactsAt": [state.units.orik.nextAt, after.units.orik.nextAt],
		"withoutCoverDamage": unprotected_damage, "kaiHp": after.units.protagonist.hp}))
	if not _check(_defense_impacts.size() == 2 and after.units.orik.reactionState[SOURCE].remaining == 0
			and after.units.orik.mp == state.units.orik.mp - 2 and after.units.orik.nextAt == state.units.orik.nextAt
			and after.units.protagonist.hp == state.units.protagonist.hp,
			"Forward+ presents cover, absorption and a single reply without a new turn"):
		return false
	print("NATIVE_TRAINING PASS controlled cover, barrier and one passive response")
	return true


func _reaction_positions(state: Dictionary, foe: String) -> bool:
	var occupied := {}
	for unit: Dictionary in state.units.values():
		if unit.id not in [foe, "orik", "protagonist"]:
			occupied[unit.cell] = true
	var width := int(state.grid.width)
	for index in width * int(state.grid.height):
		var center := Vector2i(index % width, floori(float(index) / width))
		var tile := Terrain.cell_definition(state, center)
		var cells := [center, center + Vector2i.LEFT, center + Vector2i.UP]
		if cells.any(func(cell: Vector2i) -> bool:
			var data := Terrain.cell_definition(state, cell)
			return (data.is_empty() or data.get("blocked", false) or occupied.has(cell)
				or data.get("elevation") != tile.get("elevation"))):
			continue
		state.units[foe].cell = cells[0]
		state.units.orik.cell = cells[1]
		state.units.protagonist.cell = cells[2]
		return true
	return false


func _record_defense_impact(phase: StringName, solved: Dictionary) -> void:
	if phase == &"impact":
		_defense_impacts.append({"action": solved.actionId, "events": solved.get("reactionEvents", [])})


func _win_and_return(host: Node, label: String) -> bool:
	if _strategy == "defeat":
		if not await super._win_and_return(host, label):
			return false
		var retry: Dictionary = _hud.state_snapshot()
		if not _check("chill" in retry.units.mira.actions and retry.units.orik.reactionState[SOURCE].remaining == 1
				and _story_unchanged(), "Retry restores prepared actions and the passive charge"):
			return false
		print("NATIVE_TRAINING PASS genuine defeat, Retry and unchanged story save")
		return true
	for step in range(2):
		var start: Dictionary = _hud.state_snapshot()
		if not _check("chill" in start.units.mira.actions and start.units.orik.reactionState[SOURCE].remaining == 1,
				"normal encounter reads both loadouts"):
			return false
		if not await super._win_and_return(host, label + "-" + str(step + 1)):
			return false
		if step == 1:
			break
		_metrics = Economy.new_metrics()
		_rounds.clear()
		host = _dungeon.hosts[_dungeon._fight_slots.find(Layout.HARD_SLOT)]
		label = str(host.encounter_id)
		_place_for_field_contact(_dungeon, host)
		if not await _attach(host):
			return false
	var mira := _progress.party_member_view("mira")
	if not _check(_chill_used and _dungeon.cleared_count == 2 and (mira.xp > 0 or mira.level > 1)
			and _dungeon.save_run_checkpoint() and _story_unchanged(), "normal victories, XP and same checkpoint without touching main progress"):
		return false
	print("NATIVE_TRAINING PASS manual, Airy Journey, new combat action, victory, next room and checkpoint")
	return true


func _story_unchanged() -> bool:
	return not _story_bytes.is_empty() and FileAccess.get_file_as_bytes(_progress.autosave_path()) == _story_bytes
