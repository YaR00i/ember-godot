extends "res://tools/test_combat_compass.gd"
## Native playtest from existing field encounters. No combat state injection.

const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const Party := preload("res://scripts/ember_party_state.gd")
const Policy := preload("res://tools/fixtures/ember_combat_economy_policy.gd")
const Economy := preload("res://tools/test_combat_economy.gd")
const DUNGEON_SCENE := preload("res://scenes/ember_dungeon/ember_dungeon.tscn")
const MATCHES := {"beetle": "lake_beetle_pass", "guard": "lake_fox_copse", "dam": "lake_beaver_dam", "gallery": "lake_tactics"}
const PRINCIPAL := {"beetle": "lake_armored_beetle", "guard": "lake_forest_fox", "dam": "lake_bank_beaver"}

var _match := "island"
var _strategy := "basic"
var _rounds: Array[Dictionary] = []
var _before_contact := {}
var _seed := 0
var _full_party := false
var _metrics := Economy.new_metrics()
var _first_at := 0.0
var _last_at := 0.0


func _run() -> void:
	if not _check(_setup.progress_isolated and RenderingServer.get_current_rendering_method() == "forward_plus", "isolated Forward+"):
		return
	for token in OS.get_cmdline_user_args():
		if token.begins_with("--match="):
			_match = token.trim_prefix("--match=")
		elif token.begins_with("--strategy="):
			_strategy = token.trim_prefix("--strategy=")
		elif token == "--full-party":
			_full_party = true
	root.size = Vector2i(1920, 1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	create_timer(240.0, true).timeout.connect(func(): _check(false, "playtest time limit"))
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	_progress.persistence_enabled = true
	change_scene_to_file(START)
	await scene_changed
	if _match == "island":
		if await _island():
			quit()
		return
	if not _check(MATCHES.has(_match), "known playtest room"):
		return
	_seed = _opening_seed(str(MATCHES[_match]))
	if not _check(_seed > 0, "room reachable as a normal first encounter"):
		return
	if _full_party and not _check(_progress.set_active_hero_ids(Party.HERO_IDS, false), "select four heroes on island"):
		return
	await _escape()
	current_scene.find_child("ExploreMaps", true, false).pressed.emit()
	var picker := current_scene.find_child("ExploreTestLocations", true, false) as OptionButton
	for index in picker.item_count:
		if picker.get_item_metadata(index) == MapId:
			picker.select(index)
			picker.item_selected.emit(index)
			break
	(current_scene.find_child("ExploreDungeonSeed", true, false) as LineEdit).text = str(_seed)
	current_scene.find_child("ExploreDungeonStartSeed", true, false).pressed.emit()
	await scene_changed
	_dungeon = current_scene
	await physics_frame
	if _full_party and not _check(_progress.active_hero_ids == Party.HERO_IDS, "normal dungeon start preserves four heroes"):
		return
	var host: Node = _dungeon.hosts[_dungeon._fight_slots.find(1)]
	if not _check(host.encounter_id == MATCHES[_match], "real first encounter " + host.encounter_id):
		return
	_place_for_field_contact(_dungeon, host)
	if await _attach(host) and await _win_and_return(host, _match):
		quit()


func _opening_seed(encounter_id: String) -> int:
	var template := DUNGEON_SCENE.instantiate()
	var recipes: Array = template.battle_room_types
	var tiers: Array[int] = []
	for recipe in recipes:
		tiers.append(recipe.difficulty)
	template.free()
	for seed in range(1, 200):
		var draw := Layout.choose_room_types(seed, tiers, 2)
		var recipe: Resource = recipes[draw.battles[0]]
		if recipe.encounters[0].encounter_id == encounter_id:
			return seed
	return 0


func _win_and_return(host: Node, label: String) -> bool:
	var initial: Dictionary = _hud.state_snapshot()
	if _full_party and not _check(Party.HERO_IDS.all(func(id: String) -> bool: return initial.units.has(id)),
			"all four selected heroes are deployed"):
		return false
	_first_at = float(initial.units[Combat.current_unit_id(initial)].nextAt)
	_world.action_phase.connect(_record_contact)
	await _capture(label + "-opening")
	for step in range(72):
		var state: Dictionary = _hud.state_snapshot()
		if Combat.outcome(state) != "active":
			break
		var choice := _pick(state)
		if _strategy == "defeat":
			await _key(KEY_G)
		elif choice.is_empty():
			await _approach(state)
		else:
			await _play(state, choice)
		await _settle()
		if _hud._state.turn == state.turn:
			print("TACTICS_INPUT ", choice, " selected=", _hud._selected_action, " page=", _hud._radial_page,
				" aiming=", _hud._radial_targeting, " hover=", _hud._hover_cell, " plan=", _hud._action_plan.get("reason", ""))
		if not _check(_hud._state.turn > state.turn, "native command advances " + str(choice)):
			return false
		if step == 1:
			await _capture(label + "-exchange")
	var end := _hud.state_snapshot() as Dictionary
	var outcome := Combat.outcome(end)
	var report := {"match": label, "strategy": _strategy, "seed": _seed, "battleSeed": initial.rngSeed,
		"turns": end.turn - initial.turn, "outcome": outcome, "combatants": initial.units.keys(), "rounds": _rounds,
		"initiative": snappedf(_last_at - _first_at, 0.01), "metrics": _metrics, "hpLeft": 0, "mpLeft": 0}
	for unit: Dictionary in end.units.values():
		if unit.team == "hero":
			report.hpLeft += int(unit.hp)
			report.mpLeft += int(unit.mp)
	print("TACTICS_RUN ", JSON.stringify(report))
	if outcome == "defeat":
		await _capture(label + "-defeat")
		var retry := _hud.find_child("CombatResultRetry", true, false) as Button
		if not _check(retry != null and retry.is_visible_in_tree(), "genuine defeat offers Retry"):
			return false
		await _click(retry.get_global_rect().get_center())
		await _settle()
		await _capture(label + "-retry")
		return _check(Combat.outcome(_hud.state_snapshot()) == "active" and _hud.state_snapshot().units == initial.units,
			"Retry restores initial units, formation, HP, MP and initiative")
	if _strategy == "defeat":
		return _check(false, "defeat strategy reaches a genuine defeat")
	if not _check(outcome == "victory", "live combat resolves"):
		return false
	for frame in range(360):
		if host.battle == null and not _progress.combat_party_locked:
			break
		await physics_frame
	await _capture(label + "-return")
	return _check(host.battle == null and not _progress.combat_party_locked, "victory returns to exploration")


func _record_contact(phase: StringName, solved: Dictionary) -> void:
	if phase == &"prepare":
		_before_contact = _world.projected_state().duplicate(true)
		return
	if phase != &"impact":
		return
	var snapshot: Dictionary = _before_contact.get("units", {})
	var damage := 0
	for id in solved.get("damage", {}):
		var unit: Dictionary = snapshot.get(id, {})
		if unit.get("team") == "hero":
			damage += mini(int(unit.hp), int(solved.damage[id]))
	var actor := str(solved.get("actorId", ""))
	var hero: bool = snapshot.get(actor, {}).get("team") == "hero"
	if snapshot.has(actor):
		_last_at = float(snapshot[actor].nextAt)
		Economy.record(_metrics, _before_contact, solved, hero)
	if hero and not solved.get("releaseAuthored", false):
		var ticks := Combat.turn_end_preview(_before_contact, solved)
		damage += int(ticks.get("damage", 0)) + int(ticks.get("surfaceDamage", 0))
	_rounds.append({"actor": actor, "action": solved.get("actionId", ""), "target": solved.get("targetId", ""),
		"partyDamage": damage, "partyMp": int(solved.get("mpCost", 0)) if hero else 0,
		"partyItem": solved.get("inventoryCost", {}) if hero else {}, "status": solved.get("setStatuses", {}),
		"reaction": solved.get("reaction", ""), "terrain": solved.get("cellChanges", {}).size(),
		"movedCells": maxi(0, solved.get("movementPath", []).size() - 1)})


func _pick(state: Dictionary) -> Dictionary:
	if _strategy.begins_with("economy-"):
		return Policy.choice(state, _strategy.trim_prefix("economy-"))
	if _strategy == "defeat":
		return {}
	var actor := Combat.current_unit_id(state)
	var basic := "mira_water_shot" if actor == MIRA else "strike"
	var candidates: Array[String] = [basic]
	if _strategy == "tactical":
		candidates.assign(["mira_cleanse", "mira_mend", "mira_regen", "douse", basic] if actor == MIRA else ["kai_armor_break", "kindle", basic])
		if actor == MIRA and state.inventory.has("field_dressing"):
			candidates.insert(1, "item:field_dressing")
	for action in candidates:
		var targets := Grid.approach_target_ids(state, action)
		var chosen := ""
		var score := -INF
		for id in targets:
			var target: Dictionary = state.units[id]
			var same: bool = target.team == "hero"
			var hp := int(target.hp)
			var fraction := float(hp) / float(target.maxHp)
			var rank := 50.0 - hp
			match action:
				"mira_cleanse":
					if not same or (not Status.has(target, "poison") and not Status.has(target, "burning") and not Status.has(target, "blind")):
						continue
				"mira_mend", "item:field_dressing":
					if not same or fraction > (0.32 if action.begins_with("item:") else 0.53):
						continue
				"mira_regen":
					if not same or fraction > 0.75 or Status.has(target, "regeneration") or _rounds.size() > 8:
						continue
				"douse":
					if same or (not Status.has(target, "burning") and (Status.has(target, "wet") or _rounds.size() > 5 or hp < 10)):
						continue
				"kai_armor_break":
					if same or hp < 10 or int(target.def) < 6 or Status.has(target, "physical_defense_down"):
						continue
				"kindle":
					if same or Status.has(target, "burning") or hp < 5:
						continue
				_:
					if same:
						continue
			if id == PRINCIPAL.get(_match, "") and action == "kai_armor_break":
				rank += 20
			if rank > score:
				chosen = id
				score = rank
		if not chosen.is_empty():
			return {"action": action, "target": chosen, "basic": action == basic}
	return {}


func _play(state: Dictionary, choice: Dictionary) -> void:
	if choice.basic:
		await _key(KEY_1)
	else:
		var item: bool = str(choice.action).begins_with("item:")
		await _key(KEY_3 if item else KEY_2)
		var button := _hud.find_child("CombatRadial_" + str(choice.action).replace(":", "_"), true, false) as Button
		if button == null:
			button = _hud.find_child("CombatCommand_" + str(choice.action).replace(":", "_"), true, false) as Button
		if not _check(button != null and not button.disabled, "real command button " + choice.action):
			return
		var ancestor := button.get_parent()
		while ancestor != null and not ancestor is ScrollContainer:
			ancestor = ancestor.get_parent()
		if ancestor != null:
			ancestor.ensure_control_visible(button)
			await process_frame
		await _click(button.get_global_rect().get_center())
		if is_instance_valid(button) and _hud._selected_action != choice.action and _hud._state.turn == state.turn:
			button.grab_focus()
			await _key(KEY_ENTER)
	if _hud._state.turn != state.turn:
		return
	var cell: Vector2i = state.units[choice.target].cell
	await _hover_cell(cell)
	if _hud._selected_target != choice.target:
		for _index in state.units.size():
			await _key(KEY_TAB)
			if _hud._selected_target == choice.target:
				break
	if choice.action == "mira_cleanse" and _hud.has_method("_planned_timeline_action"):
		var timeline := Combat.timeline(state, 7, choice.action)
		var next_mira := timeline.filter(func(entry: Dictionary) -> bool: return entry.unitId == MIRA)
		var queue_matches: bool = not next_mira.is_empty() and _hud._compass._queue_keys.any(
			func(key: String) -> bool: return key.begins_with("mira::" + str(next_mira[0].at) + ":"))
		if not _check(_hud._planned_timeline_action() == choice.action and queue_matches, "Compass shows the actual cleanse recovery"):
			return
		await _key(KEY_I)
		if not _check(_hud._compass_details and _hud._state.turn == state.turn, "recovery details open without committing the action"):
			return
		await create_timer(0.9).timeout
		await _capture(_match + "-cleanse-forecast")
	await _key(KEY_ENTER)
	if _hud._state.turn == state.turn:
		await _click(_world.screen_position_for_cell(cell))


func _approach(state: Dictionary) -> void:
	var cells: Array[Vector2i] = []
	for unit in state.units.values():
		if unit.team == "enemy" and unit.hp > 0:
			cells.append(unit.cell)
	var stop := _closer_position(state, cells)
	if stop != Combat.INVALID_CELL:
		await _key(KEY_M)
		await _hover_cell(stop)
		await _click(_world.screen_position_for_cell(stop))
	await _key(KEY_G)
