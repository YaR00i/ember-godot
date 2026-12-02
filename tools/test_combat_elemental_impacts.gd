extends SceneTree
## Elemental aim, state and presentation through the regular resolver and HUD.

const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")
const Rules := preload("res://scripts/prototypes/ember_combat_effect_rules.gd")
const Lab := preload("res://scenes/combat_lab.tscn")
const CELL := Vector2i(3, 2)
const NEXT := Vector2i(4, 2)
const RAW := Vector2i(5, 2)
var _failures := PackedStringArray()


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_status_and_resistance()
	_surface_chain_and_prepare()
	_area_and_ai()
	_contact_boundaries()
	_benchmark()
	if DisplayServer.get_name() != "headless":
		await _native()
	for failure in _failures: printerr("ELEMENTAL FAIL ", failure)
	if _failures.is_empty(): print("ELEMENTAL PASS normal actions, status resistance, surfaces, prepared aim, area and AI")
	quit(0 if _failures.is_empty() else 1)


func _field() -> Dictionary:
	var state := Grid.initial_state()
	state.grid.focus = {}
	if not state.units.has("protagonist"):
		state.units.protagonist = preload("res://content/combat/units/protagonist.tres").to_definition()
	for tile: Dictionary in state.grid.cells.values():
		tile.merge({"blocked": false, "elevation": 0, "tags": [], "group": ""}, true)
	for id in state.units:
		if id not in ["mira", "protagonist", "sena", "wisp", "raider"]:
			state.units[id].hp = 0
	state.units.mira.cell = Vector2i(1, 2)
	state.units.protagonist.cell = Vector2i(2, 1)
	state.units.sena.cell = Vector2i(1, 1)
	state.units.wisp.cell = NEXT
	state.units.raider.cell = Vector2i(5, 3)
	_turn(state, "mira", ["douse"])
	return state


func _turn(state: Dictionary, id: String, actions: Array) -> void:
	for key in state.units:
		state.units[key].nextAt = 0.0 if key == id else 10000.0
	state.units[id].actions = actions
	state.units[id].mp = state.units[id].maxMp
	state.units[id].moveRange = 1


func _tile(state: Dictionary, cell: Vector2i, tags: Array) -> void:
	state.grid.cells[Grid.cell_key(cell)].tags = tags


func _status_and_resistance() -> void:
	for id in ["douse", "reed_fox_splash"]:
		var state := _field()
		_turn(state, "mira", [id])
		state.units.wisp.cell = CELL
		state.units.wisp.statuses = {"burning": 1}
		_tile(state, CELL, ["burning_leaves"])
		var plan := _direct_hit(state, id)
		var after := Combat.commit(state, plan.get("resolved", {}))
		_check(after.units.wisp.statuses.has("wet") and not after.units.wisp.statuses.has("burning"), id + " shares soak and extinguish")
		_check(_has(after, CELL, "wet") and not _has(after, CELL, "burning_leaves"), id + " extinguishes the actual contacted cell")
		_check("Тушение" in plan.get("elementalIntent", {}).get("labels", []), id + " exposes safe intent")
	var dry := _field()
	_turn(dry, "mira", ["chill"])
	dry.units.wisp.cell = CELL
	var strike := _direct_hit(dry, "chill")
	_check(not strike.get("resolved", {}).get("setStatuses", {}).has("wisp"), "cold damage on dry target preserves no freeze")
	dry.units.wisp.statuses = {"wet": 2}
	dry.units.wisp.statusResistances.frozen = 1
	_tile(dry, CELL, ["wet"])
	strike = _direct_hit(dry, "chill")
	var cold := Combat.commit(dry, strike.get("resolved", {}))
	_check(Terrain.is_ice(cold, CELL) and not cold.units.wisp.statuses.has("frozen"), "unit immunity preserves independent surface effect")
	var fire := _field()
	_turn(fire, "mira", ["kindle", "overheat", "forge_leap"])
	fire.units.wisp.cell = CELL
	fire.units.wisp.resistances.fire = 100
	fire.units.wisp.statusResistances.burning = 2
	_tile(fire, CELL, ["oil"])
	var hit := _direct_hit(fire, "kindle")
	var burned := Combat.commit(fire, hit.get("resolved", {}))
	_check(burned.units.wisp.hp == fire.units.wisp.hp and not burned.units.wisp.statuses.has("burning"), "elemental immunity and status resistance still apply")
	_check(_has(burned, CELL, "burning_oil"), "immune unit does not shield independent oil")
	_check(Rules.impacts(Combat.command_definition(fire, "overheat")) == 0 and Rules.impacts(Combat.command_definition(fire, "forge_leap")) == 0, "fire element does not grant heat or ignition")


func _surface_chain_and_prepare() -> void:
	var state := _field()
	_tile(state, CELL, ["wet"])
	_tile(state, NEXT, ["wet"])
	_tile(state, RAW, ["wet"])
	_turn(state, "mira", ["chill"])
	var before := state.duplicate(true)
	var freeze := Grid.action_plan(state, "chill", CELL)
	var ice := Combat.commit(state, freeze.get("resolved", {}))
	_check(freeze.get("aimMode") == "cell" and freeze.get("ok", false) and state == before, "ordinary Chill can aim at empty water without mutation")
	_check(Terrain.is_ice(ice, CELL) and Terrain.is_ice(ice, RAW), "linked water freezes once")
	_turn(ice, "mira", ["kindle", "test_heat"])
	var custom := Combat.action_definition("kindle").duplicate(true)
	custom.merge({"id": "test_heat", "name": "Проверка нагрева", "effect": "damage", "element": "physical", "elementalImpacts": Rules.Impact.HEAT}, true)
	ice.authoringActions = {"test_heat": custom}
	for id in ["kindle", "test_heat"]:
		var thaw := Grid.action_plan(ice, id, CELL)
		var wet := Combat.commit(ice, thaw.get("resolved", {}))
		_check("thaw" in thaw.get("elementalIntent", {}).get("kinds", []) and _has(wet, RAW, "wet"), id + " shares connected thaw")
		_check(Combat.commit(wet, thaw.get("resolved", {})) == wet, "consumed plan cannot apply twice")
	custom.windup = 25
	var armed := Grid.action_plan(ice, "test_heat", CELL)
	var waiting := Combat.commit(ice, armed.get("resolved", {}))
	var release := Combat.prepared_action(waiting)
	var wet := Combat.commit(waiting, release)
	_check(armed.get("resolved", {}).get("prepareCharge", {}).get("aimMode") == "cell" and Terrain.is_ice(waiting, CELL) and _has(wet, RAW, "wet"), "prepared action preserves ground aim until release")
	_turn(wet, "sena", ["spark"])
	var ground := Grid.action_plan(wet, "spark", CELL)
	_check(ground.get("ok", false) and ground.get("aimMode") == "cell" and "wisp" in ground.get("elementalIntent", {}).get("targets", []), "Spark previews wet conduct from empty cell")
	_check("wisp" in ground.get("resolved", {}).get("damage", {}), "Spark reaches the wet participant")
	_check(not Grid.action_plan(wet, "spark", Vector2i(0, 4), Combat.INVALID_CELL, Combat.INVALID_CELL, "hold", {}, "", "cell").get("ok", true), "dry ground cleanly refuses conduct")
	_turn(state, "mira", ["douse", "chill", "spark", "kindle"])
	for old_id in ["ignite_leaves", "quench_leaves", "freeze_surface", Combat.SURFACE_SPARK]:
		_check(old_id not in Combat.command_ids_for_current_actor(state), "legacy alias absent from action menu " + old_id)


func _area_and_ai() -> void:
	var state := _field()
	var action := Combat.action_definition("spark").duplicate(true)
	action.merge({"id": "test_area", "name": "Проводимая область", "areaShape": "radius", "areaSize": 1, "target": "cell"}, true)
	state.authoringActions = {"test_area": action}
	_turn(state, "sena", ["test_area"])
	state.units.sena.cell = Vector2i(2, 2)
	_tile(state, CELL, ["wet"])
	_tile(state, NEXT, ["wet"])
	_tile(state, RAW, ["wet"])
	state.units.raider.cell = RAW
	var resolved := Combat.preview(state, "test_area", "", Combat.INVALID_CELL, CELL)
	var after := Combat.commit(state, resolved)
	_check(resolved.get("reaction") == "Проводящая цепь" and resolved.get("damage", {}).has("raider"), "area intent combines conduct from the actual zone")
	for id in resolved.get("damage", {}):
		_check(after.units[id].hp == maxi(0, int(state.units[id].hp) - int(resolved.damage[id])), "area pays one damage packet to " + id)
	_turn(state, "wisp", ["spark", "defend"])
	state.units.wisp.cell = Vector2i(3, 1)
	state.units.wisp.maxMp = 18
	state.units.wisp.mp = 18
	state.units.raider.cell = Vector2i(5, 4)
	state.units.mira.cell = NEXT
	state.units.protagonist.cell = RAW
	var ai := Grid.enemy_command(state, true)
	_check(ai.get("ok", false) and ai.get("actionId") == "spark", "AI uses the ordinary conductive action: " + str(ai.get("summary", "")))
	_turn(state, "wisp", ["test_area", "defend"])
	state.units.wisp.moveRange = 0
	state.units.raider.cell = RAW
	state.units.protagonist.cell = Vector2i(1, 0)
	action.range = 1
	var unsafe := Combat.preview(state, "test_area", "", Combat.INVALID_CELL, CELL)
	_check(unsafe.get("damage", {}).has("raider") and "raider" not in unsafe.get("areaTargets", []), "area can conduct to an ally outside its direct footprint")
	var safe := Grid.enemy_command(state)
	_check(not safe.get("damage", {}).has("raider"), "AI accounts for the off-area conductive ally")


func _contact_boundaries() -> void:
	var state := _field()
	_turn(state, "mira", ["spark", "test_cooling", "test_impossible_wall"])
	_tile(state, CELL, ["wet"])
	_tile(state, NEXT, ["wet"])
	state.grid.cells[Grid.cell_key(CELL)].blocked = true
	_check(not Combat.can_target_cell(state, "spark", CELL), "blocked Wet is unavailable as a conductive source")
	state.grid.cells[Grid.cell_key(CELL)].blocked = false
	var direct := Combat.action_definition("spark")
	direct.merge({"id": "test_cooling", "power": 0, "effect": "damage"}, true)
	state.authoringActions = {"test_cooling": direct}
	_check(not Combat.can_target_cell(state, "test_cooling", CELL), "zero-power Conduct cannot spend a turn on a wet tile")
	var heat := Combat.action_definition("kindle")
	heat.merge({"id": "test_impossible_wall", "effect": "effect_chain", "target": "cell",
		"effects": [{"operation": "cell_patch", "blockMode": "block", "addCellTags": [], "removeCellTags": []}]}, true)
	state.authoringActions.test_impossible_wall = heat
	state.units.wisp.cell = CELL
	_tile(state, CELL, ["frozen"])
	var thaw := Grid.action_plan(state, "test_impossible_wall", CELL)
	var after := Combat.commit(state, thaw.get("resolved", {}))
	_check(_has(after, CELL, "wet") and not Terrain.cell_definition(after, CELL).get("blocked", true), "valid heat cannot bypass blocked-cell effect geometry")
	_tile(state, CELL, ["wet", "oil"])
	_tile(state, NEXT, ["wet"])
	_turn(state, "mira", ["kindle"])
	var ignite := Grid.approach_cell_command_preview(state, "kindle", CELL)
	after = Combat.commit(state, ignite)
	_check(_has(after, CELL, "burning_oil") and not _has(after, NEXT, "burning_oil"), "mixed cell does not spread oil fire to a Wet-only group")

	var resource := EmberCombatActionResource.new()
	resource.action_id = "test_authored_heat"
	resource.display_name = "Нагрев"
	resource.hint = "Нагревает поверхность."
	resource.requirements_text = "Требуется лёд."
	resource.target = EmberCombatActionResource.Target.CELL
	resource.scaling = EmberCombatActionResource.Scaling.NONE
	resource.elemental_impacts = Rules.Impact.HEAT
	_check(resource.validation_errors().is_empty(), "impact-only terrain cards are valid authoring data")


func _benchmark() -> void:
	var state := _field()
	_turn(state, "mira", ["chill"])
	for cell in [CELL, NEXT, RAW]: _tile(state, cell, ["wet"])
	state.units.mira.moveRange = 3
	var context := Grid.action_plan_context(state, "chill")
	var durations: Array[float] = []
	for index in 120:
		var aim: Vector2i = [CELL, NEXT, RAW][index % 3]
		var started := Time.get_ticks_usec()
		Grid.action_plan(state, "chill", aim, Combat.INVALID_CELL, Combat.INVALID_CELL, "hold", context)
		durations.append(float(Time.get_ticks_usec() - started) / 1000.0)
	durations.sort()
	print("ELEMENTAL HOVER n=120 p50_ms=%.3f p95_ms=%.3f max_ms=%.3f" % [durations[60], durations[114], durations[-1]])
	var wide := Grid.initial_state(Grid.STRESS_16X12_FIELD)
	wide.grid.focus = {}
	for tile: Dictionary in wide.grid.cells.values():
		tile.merge({"blocked": false, "elevation": 0, "tags": []}, true)
	for id in wide.units:
		if id not in ["sena", "wisp", "raider"]: wide.units[id].hp = 0
	_turn(wide, "sena", ["spark"])
	wide.units.sena.moveRange = 3
	wide.units.sena.cell = Vector2i(2, 4)
	wide.units.wisp.cell = Vector2i(6, 4)
	wide.units.raider.cell = Vector2i(7, 5)
	for x in range(3, 10):
		for y in range(3, 9):
			_tile(wide, Vector2i(x, y), ["wet"])
	var wide_context := Grid.action_plan_context(wide, "spark")
	durations.clear()
	for index in 120:
		var aim := Vector2i(3 + index % 3, 4 + index % 2)
		var started := Time.get_ticks_usec()
		Grid.action_plan(wide, "spark", aim, Combat.INVALID_CELL, Combat.INVALID_CELL, "hold", wide_context)
		durations.append(float(Time.get_ticks_usec() - started) / 1000.0)
	durations.sort()
	print("ELEMENTAL WIDE HOVER n=120 p50_ms=%.3f p95_ms=%.3f max_ms=%.3f" % [durations[60], durations[114], durations[-1]])


func _native() -> void:
	root.size = Vector2i(2560, 1440)
	var lab := Lab.instantiate()
	var hud: Control = lab.get_node("CombatHUDLayer/CombatHUD")
	hud.request_fullscreen = false
	root.add_child(lab)
	current_scene = lab
	await process_frame
	var state := _field()
	_turn(state, "protagonist", ["kindle", "defend"])
	state.units.mira.nextAt = 30.0
	state.units.sena.nextAt = 50.0
	_tile(state, CELL, ["oil"])
	_tile(state, NEXT, ["oil"])
	state.units.wisp.cell = RAW
	hud._state = state
	hud._pending_actor_id = ""
	hud._refresh()
	await create_timer(0.5).timeout
	var world := lab.get_node("Arena")
	hud._select_action("kindle")
	var point: Vector2 = world.screen_position_for_cell(CELL)
	var alternate: Vector2 = world.screen_position_for_cell(NEXT)
	var samples: Array[float] = []
	for index in 60:
		await process_frame
		var started := Time.get_ticks_usec()
		world.hover_cell_at(alternate if index % 2 == 0 else point)
		samples.append(float(Time.get_ticks_usec() - started) / 1000.0)
	samples.sort()
	print("ELEMENTAL HUD HOVER n=60 p50_ms=%.3f p95_ms=%.3f max_ms=%.3f" % [samples[30], samples[57], samples[-1]])
	world.hover_cell_at(point)
	_check("ignite_oil" in hud._action_plan.get("elementalIntent", {}).get("kinds", []), "Forward+ ordinary Kindle shows planned oil ignition")
	_check(hud.state_snapshot() == state and "Масло загорится" in hud._target_hint.text, "hover shows intent and does not commit")
	var output := "user://ember-tests/elemental-impact-captures"
	DirAccess.make_dir_recursive_absolute(output)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join("01-kindling-preview.png"))
	hud._cancel_radial_targeting()
	_check(hud.state_snapshot() == state, "cancel leaves both oil cells intact")
	hud._select_action("kindle")
	world.choose_cell_at(point)
	var after: Dictionary = hud.state_snapshot()
	_check(after.turn == state.turn + 1 and _has(after, NEXT, "burning_oil"), "click applies previewed surface once")
	await create_timer(0.55).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join("02-oil-burning.png"))
	print("ELEMENTAL NATIVE ", ProjectSettings.globalize_path(output))


func _direct_hit(state: Dictionary, id: String) -> Dictionary:
	var plan := {}
	for seed in range(1, 32):
		state.rngSeed = seed
		plan = Grid.action_plan(state, id, CELL, Combat.INVALID_CELL, Combat.INVALID_CELL, "hold", {}, "wisp", "unit")
		if plan.get("resolved", {}).get("hit", false): break
	_check(plan.get("resolved", {}).get("hit", false), id + " direct hit fixture")
	return plan


func _has(state: Dictionary, cell: Vector2i, tag: String) -> bool:
	return tag in Terrain.cell_definition(state, cell).get("tags", [])


func _check(ok: bool, label: String) -> void:
	if not ok: _failures.append(label)
