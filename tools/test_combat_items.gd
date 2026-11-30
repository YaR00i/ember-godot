extends SceneTree
## Shared-bag combat item contract: deterministic target/effect, full action,
## one inventory decrement and stale-preview protection in the existing resolver.

const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const Terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")
const Effects := preload("res://scripts/prototypes/ember_combat_effect_rules.gd")
const Actions := preload("res://scripts/prototypes/ember_combat_action_catalog.gd")
const FLASK := "item:rain_flask"
const CHARGE := "item:storm_charge"
const FROST_SALT := "item:frost_salt"
const LAMP_OIL := "item:lamp_oil"


func _init() -> void:
	var errors: Array[String] = []
	_test_restore_item(errors)
	_test_revive_item(errors)
	_test_native_bandage(errors)
	_test_tactical_items(errors)
	_test_prepared_flask(errors)
	_test_ice_and_oil(errors)
	_test_thaw_and_discharge(errors)
	if not errors.is_empty():
		printerr("FAIL combat items")
		for error in errors:
			printerr(" - ", error)
		quit(1)
		return
	print("PASS combat items")
	print("  shared HP/MP item is deterministic, consumes one stack and a full action")
	print("  revive targets only fallen allies; stale commit cannot consume twice")
	print("  terrain items spend once, use the existing wet/freeze rules and discharge across connected wet cells")
	print("  the same linked item prepares and releases after its only stack was spent, for heroes and enemies")
	print("  frost salt freezes a linked puddle; oil ignites through shared fire and deals normal ground-fire damage")
	print("  cell heat restores water, walking and a shared lightning chain to a linked patch")
	quit(0)


func _test_restore_item(errors: Array[String]) -> void:
	var state := Combat.initial_state(17)
	var actor_id := Combat.current_unit_id(state)
	var units := state.get("units", {}) as Dictionary
	var actor := units.get(actor_id, {}) as Dictionary
	actor["hp"] = maxi(1, int(actor.get("maxHp", 1)) - 5)
	actor["mp"] = maxi(0, int(actor.get("maxMp", 0)) - 6)
	units[actor_id] = actor
	state["units"] = units
	state = Combat.with_inventory(
		state,
		{"tea": 1, "explore_only": 4},
		{
			"tea": {
				"id": "tea", "nameRu": "Тестовый чай", "kind": "consumable",
				"useIn": "both", "hpRestore": 12, "mpRestore": 8, "combatRange": 2,
			},
			"explore_only": {
				"id": "explore_only", "nameRu": "Вне боя", "kind": "consumable",
				"useIn": "explore", "hpRestore": 99,
			},
		},
	)
	if Combat.combat_item_ids(state) != ["item:tea"]:
		errors.append("combat bag did not filter counts and explore-only items")
	if actor_id not in Combat.valid_target_ids(state, "item:tea"):
		errors.append("injured active ally is not a valid restorative item target")
	var before_next := float(Combat.unit_definition(state, actor_id).get("nextAt", 0.0))
	var preview := Combat.preview(state, "item:tea", actor_id)
	if (
		not bool(preview.get("ok", false))
		or bool(preview.get("hostile", true))
		or (preview.get("inventoryCost", {}) as Dictionary).get("itemId", "") != "tea"
	):
		errors.append("restorative item preview is not a deterministic shared-bag command")
		return
	var committed := Combat.commit(state, preview)
	var restored := Combat.unit_definition(committed, actor_id)
	if (
		int(restored.get("hp", 0)) != int(restored.get("maxHp", 1))
		or int(restored.get("mp", 0)) != int(restored.get("maxMp", 0))
	):
		errors.append("combat item did not clamp HP/MP restoration to the target maxima")
	if (committed.get("inventory", {}) as Dictionary).has("tea"):
		errors.append("combat item did not consume exactly one final stack")
	if (
		int(committed.get("turn", 0)) != int(state.get("turn", 0)) + 1
		or float(restored.get("nextAt", 0.0)) <= before_next
	):
		errors.append("combat item did not consume the actor's full action")
	var repeated := Combat.commit(committed, preview)
	if repeated != committed:
		errors.append("stale item preview changed state or consumed inventory twice")
	if int(Combat.unit_definition(state, actor_id).get("hp", 0)) == int(restored.get("hp", 0)):
		errors.append("item preview/commit mutated the source snapshot")


func _test_native_bandage(errors: Array[String]) -> void:
	var state := Combat.initial_state(17)
	var actor_id := Combat.current_unit_id(state)
	for unit: Dictionary in state.units.values():
		if unit.team == "hero":
			unit.hp = 3
	state = Combat.with_inventory(state, {"linen_bandage": 1}, EmberItemCatalog.definitions())
	if Combat.valid_target_ids(state, "item:linen_bandage") != [actor_id]:
		errors.append("the authored zero-range bandage must only target its user")
		return
	var preview := Combat.preview(state, "item:linen_bandage", actor_id)
	var after := Combat.commit(state, preview)
	if not preview.get("ok", false) or after.units[actor_id].hp != 11 or after.inventory.has("linen_bandage"):
		errors.append("the native bandage did not restore eight HP and consume one item")


func _test_revive_item(errors: Array[String]) -> void:
	var state := Combat.initial_state(29)
	var units := state.get("units", {}) as Dictionary
	var fallen := units.get("orik", {}) as Dictionary
	fallen["hp"] = 0
	units["orik"] = fallen
	state["units"] = units
	state = Combat.with_inventory(
		state,
		{"spark": 1},
		{
			"spark": {
				"id": "spark", "nameRu": "Искра", "kind": "consumable",
				"useIn": "arena", "reviveHp": 1, "combatRange": 1,
			},
		},
	)
	var targets := Combat.valid_target_ids(state, "item:spark")
	if targets != ["orik"]:
		errors.append("revive item did not select only the fallen ally: %s" % [targets])
		return
	var preview := Combat.preview(state, "item:spark", "orik")
	var committed := Combat.commit(state, preview)
	if int(Combat.unit_definition(committed, "orik").get("hp", 0)) != 1:
		errors.append("revive item did not return the fallen ally with authored HP")


func _test_prepared_flask(errors: Array[String]) -> void:
	var action := Actions.resource("rain_flask_splash") as EmberCombatActionResource
	var saved := action.windup
	action.windup = 30
	for caster in ["mira", "raider"]:
		var state := Grid.initial_state(null, 29)
		for tile: Dictionary in state.grid.cells.values():
			tile.merge({"elevation": 0, "blocked": false, "tags": []}, true)
		state.grid.focus = {}
		for id in state.units:
			state.units[id].nextAt = 500.0
		state.units[caster].merge({"cell": Vector2i(1, 2), "nextAt": 0.0, "speed": 10, "moveRange": 0}, true)
		var answer := "raider" if caster == "mira" else "mira"
		state.units[answer].merge({"cell": Vector2i(3, 2), "nextAt": 5.0, "speed": 8}, true)
		if caster == "raider":
			state.units.raider.actions = []
			state.units.raider.carriedItems = {"rain_flask": 1}
			state.units.wisp.merge({"cell": Vector2i(4, 2), "nextAt": 500.0, "mp": 12, "actions": ["spark"]}, true)
		state = Combat.with_inventory(state, {"rain_flask": 1}, EmberItemCatalog.definitions())
		var announced := Grid.enemy_command(state) if caster == "raider" else Combat.preview(
			state, FLASK, "", Combat.INVALID_CELL, Vector2i(3, 2),
		)
		var declared := Combat.commit(state, announced)
		var zone := Combat.charge_cells(declared)
		var stock: Dictionary = declared.inventory if caster == "mira" else declared.units.raider.carriedItems
		if announced.get("actionId") != FLASK or zone.is_empty() or stock.has("rain_flask") \
				or "wet" in Terrain.cell_definition(declared, announced.get("targetCell", Vector2i(3, 2))).tags:
			errors.append("prepared %s flask did not warn, spend once, or wait for release" % caster)
			continue
		# Advance the answering fighter without changing the announced footprint.
		var response := Combat.preview(declared, "defend", answer) if caster == "raider" else {}
		var ready := Combat.commit(declared, response)
		if caster == "mira":
			ready.units[answer].nextAt = 500.0
		var release := Combat.prepared_action(ready) if caster == "mira" else Grid.enemy_command(ready)
		var after := Combat.commit(ready, release)
		if not release.get("releaseAuthored", false) or not release.get("inventoryCost", {}).is_empty() \
				or after.inventory != declared.inventory or after.units.raider.get("carriedItems") != declared.units.raider.get("carriedItems") \
				or not Combat.charge_cells(after).is_empty() or "wet" not in Terrain.cell_definition(after, announced.targetCell).tags:
			errors.append("prepared %s flask did not land after its last stack was spent" % caster)
	action.windup = saved


func _test_tactical_items(errors: Array[String]) -> void:
	var state := Grid.initial_state(null, 1)
	state.units.erase("sena")
	state.units.erase("orik")
	state.grid.focus = {}
	for cell: Dictionary in state.grid.cells.values():
		cell["elevation"] = 0
		cell["blocked"] = false
		cell["tags"] = []
		cell["group"] = ""
	var aim := Vector2i(3, 2)
	var enemy_cell := Vector2i(4, 2)
	var ally_cell := Vector2i(3, 1)
	var isolated := Vector2i(6, 2)
	state.units.mira.cell = Vector2i(1, 2)
	state.units.protagonist.cell = ally_cell
	state.units.raider.cell = enemy_cell
	state.units.wisp.cell = isolated
	state.units.warden.cell = Vector2i(6, 4)
	state.units.mira.nextAt = 0.0
	state.units.protagonist.nextAt = 1.0
	state.units.raider.nextAt = 500.0
	state.units.wisp.nextAt = 500.0
	state.units.warden.nextAt = 500.0
	state.grid.cells["6:2"].tags = ["wet"]
	var items := EmberItemCatalog.definitions()
	var linked := items.storm_charge.duplicate(true) as Dictionary
	linked.combatActionId = "spark"
	var projected := Combat.with_inventory(state, {"storm_charge": 1}, {"storm_charge": linked})
	if Combat.command_definition(projected, CHARGE).get("mpCost", -1) != 0 \
			or Combat.action_definition("spark").get("mpCost", 0) <= 0:
		errors.append("an item must spend its own stack rather than the original spell's MP")
	state = Combat.with_inventory(state, {"rain_flask": 1, "storm_charge": 1}, items)
	if aim not in Combat.valid_target_cells(state, FLASK) or aim in Combat.valid_target_cells(state, CHARGE):
		errors.append("only the flask accepts the dry empty tile")
		return
	var blocked := state.duplicate(true)
	blocked.grid.cells["2:2"].blocked = true
	if aim in Combat.valid_target_cells(blocked, FLASK) or Vector2i(5, 2) in Combat.valid_target_cells(state, FLASK) \
			or Vector2i(2, 2) in Combat.valid_target_cells(blocked, FLASK):
		errors.append("surface item bypassed line of sight, range or blocked target")
	var wall := state.duplicate(true)
	wall["fieldGeometry"] = {"edges": {Terrain.world_edge_key(aim, enemy_cell): true}}
	var walled := Combat.preview(wall, FLASK, "", Combat.INVALID_CELL, aim)
	if walled.get("cellChanges", {}).has(Terrain.cell_key(enemy_cell)):
		errors.append("the puddle spread through a wall")
	var poured := Combat.preview(state, FLASK, "", Combat.INVALID_CELL, aim)
	if not poured.get("ok", false) or poured.get("cellChanges", {}).size() != 5 or not poured.get("damage", {}).is_empty():
		errors.append("an empty cell should preview a five-cell puddle without impact damage: " + str(poured.get("error", "")))
		return
	if "wet" in Terrain.cell_definition(state, aim).tags or state.inventory.get("rain_flask", 0) != 1:
		errors.append("preview changed the battlefield or inventory")
	var after_flask := Combat.commit(state, poured)
	if after_flask.inventory.has("rain_flask") or after_flask.turn != state.turn + 1 \
			or after_flask.units.mira.mp != state.units.mira.mp or "wet" not in Terrain.cell_definition(after_flask, aim).tags:
		errors.append("one confirmed flask must spend one item and action and write its surface")
	if not Effects.shares_conduction_area(after_flask, {"cell": aim}, {"cell": enemy_cell}) \
			or Effects.shares_conduction_area(after_flask, {"cell": aim}, {"cell": isolated}):
		errors.append("fresh water must conduct locally, with a dry gap isolating the other pool")
	var split := after_flask.duplicate(true)
	split["fieldGeometry"] = {"edges": {Terrain.world_edge_key(aim, enemy_cell): true}}
	if Effects.shares_conduction_area(split, {"cell": aim}, {"cell": enemy_cell}):
		errors.append("a wall must also split water that was laid earlier")
	var missed := false
	var missed_state := state.duplicate(true)
	for seed_value in range(1, 513):
		missed_state.rngSeed = seed_value
		var attempt := Combat.preview(missed_state, FLASK, "", Combat.INVALID_CELL, aim)
		if "промах" not in " ".join(attempt.get("notes", [])):
			continue
		missed = true
		if "wet" not in attempt.get("cellChanges", {}).get(Terrain.cell_key(enemy_cell), {}).get("tags", []):
			errors.append("missing a fighter still leaves water on their cell")
		break
	if not missed:
		errors.append("the fixture did not cover an occupied tile on a miss")
	var dry_wet_enemy := state.duplicate(true)
	dry_wet_enemy.units.raider.statuses = {"wet": 2}
	if enemy_cell not in Combat.valid_target_cells(dry_wet_enemy, CHARGE):
		errors.append("an already wet enemy is still a legal charge target away from puddles")
	var raised := after_flask.duplicate(true)
	raised.grid.cells[Terrain.cell_key(enemy_cell)].elevation = 1
	if Effects.shares_conduction_area(raised, {"cell": aim}, {"cell": enemy_cell}):
		errors.append("separate water levels must not conduct without an authored link")
	var zap := Combat.preview(after_flask, CHARGE, "", Combat.INVALID_CELL, aim)
	var damage: Dictionary = zap.get("damage", {})
	if not zap.get("ok", false) or not damage.has("raider") or not damage.has("protagonist") \
			or damage.has("wisp") or damage.has("warden") or damage.has("mira"):
		errors.append("aiming the charge at the empty puddle hit the wrong cells")
		return
	var after_charge := Combat.commit(after_flask, zap)
	if not after_charge.inventory.is_empty() or after_charge.turn != after_flask.turn + 1 \
			or after_charge.units.protagonist.mp != after_flask.units.protagonist.mp \
			or Combat.commit(after_charge, zap) != after_charge:
		errors.append("a discharge must spend one item and action and reject a stale replay")
	var freezing := after_flask.duplicate(true)
	freezing.units.protagonist.actions.append("chill")
	var freeze := Combat.preview(freezing, "freeze_surface", "", Combat.INVALID_CELL, aim)
	if not freeze.get("ok", false) or freeze.get("cellChanges", {}).size() != 5 \
			or "frozen" not in freeze.get("cellChanges", {}).get(Terrain.cell_key(enemy_cell), {}).get("tags", []):
		errors.append("the existing freeze action should affect the new connected pool")

func _test_ice_and_oil(errors: Array[String]) -> void:
	var state := Grid.initial_state(null, 1)
	state.units = {
		"mira": state.units.mira, "protagonist": state.units.protagonist, "raider": state.units.raider,
	}
	state.grid.focus = {}
	for cell: Dictionary in state.grid.cells.values():
		cell["elevation"] = 0
		cell["blocked"] = false
		cell["tags"] = []
		cell["group"] = ""
	var water := Vector2i(2, 2)
	var linked_water := Vector2i(3, 2)
	var dry := Vector2i(4, 2)
	var second_oil := Vector2i(5, 2)
	state.units.mira.cell = Vector2i(1, 2)
	state.units.protagonist.cell = Vector2i(4, 1)
	state.units.raider.cell = dry
	state.units.mira.nextAt = 0.0
	state.units.protagonist.nextAt = 1.0
	state.units.raider.nextAt = 500.0
	for key in ["2:2", "3:2", "0:4"]:
		state.grid.cells[key].tags = ["wet"]
	state = Combat.with_inventory(state, {"frost_salt": 1, "lamp_oil": 2}, EmberItemCatalog.definitions())
	if dry in Combat.valid_target_cells(state, FROST_SALT) or water in Combat.valid_target_cells(state, LAMP_OIL):
		errors.append("frost salt accepted dry ground or oil accepted a puddle")
	var freezing := Combat.preview(state, FROST_SALT, "", Combat.INVALID_CELL, water)
	var frozen := Combat.commit(state, freezing)
	if not freezing.get("ok", false) or freezing.cellChanges.size() != 2 \
			or "frozen" not in Terrain.cell_definition(frozen, linked_water).tags \
			or "wet" in Terrain.cell_definition(frozen, linked_water).tags \
			or "wet" not in Terrain.cell_definition(frozen, Vector2i(0, 4)).tags \
			or frozen.inventory.has("frost_salt") or frozen.turn != state.turn + 1:
		errors.append("frost salt did not freeze just the connected puddle once")
		return
	if Effects.shares_conduction_area(frozen, {"cell": water}, {"cell": linked_water}):
		errors.append("frozen puddle still conducts as water")
	var actor_mp: int = frozen.units.protagonist.mp
	var spill := Combat.preview(frozen, LAMP_OIL, "", Combat.INVALID_CELL, dry)
	var oiled := Combat.commit(frozen, spill)
	if not spill.get("ok", false) or spill.get("hostile", true) or "oil" not in Terrain.cell_definition(oiled, dry).tags \
			or Effects.burning_surface(Terrain.cell_definition(oiled, dry).tags) \
			or oiled.inventory.get("lamp_oil", 0) != 1 or oiled.units.protagonist.mp != actor_mp:
		errors.append("oil should reliably coat even occupied dry ground without attacking, igniting or using MP")
		return
	oiled.units.protagonist.nextAt = 0.0
	oiled.units.mira.nextAt = 100.0
	var second := Combat.preview(oiled, LAMP_OIL, "", Combat.INVALID_CELL, second_oil)
	oiled = Combat.commit(oiled, second)
	oiled.units.protagonist.nextAt = 0.0
	if dry not in Combat.valid_target_cells(oiled, "ignite_leaves"):
		errors.append("Kai's existing ground fire command cannot select spilled oil")
		return
	var fire := Combat.preview(oiled, "ignite_leaves", "", Combat.INVALID_CELL, dry)
	var burning := Combat.commit(oiled, fire)
	if not fire.get("ok", false) or fire.cellChanges.size() != 2 \
			or "burning_oil" not in Terrain.cell_definition(burning, second_oil).tags \
			or "oil" in Terrain.cell_definition(burning, dry).tags:
		errors.append("ground fire did not consume and ignite the connected oil")
		return
	var kindle := {}
	for seed_value in range(1, 257):
		oiled.rngSeed = seed_value
		kindle = Combat.preview(oiled, "kindle", "raider")
		if kindle.get("hit", false):
			break
	if "burning_oil" not in kindle.get("cellChanges", {}).get(Terrain.cell_key(dry), {}).get("tags", []):
		errors.append("the standard Kindle hit on an enemy did not ignite the oil below them")
	burning.units.raider.nextAt = -1.0
	var hp_before: int = burning.units.raider.hp
	burning.units.raider.actions.append("defend")
	var defend := Combat.preview(burning, "defend", "raider")
	var singed := Combat.commit(burning, defend)
	if singed.units.raider.hp != hp_before - 2:
		errors.append("burning oil did not use the normal end-of-turn ground-fire damage")
	burning.units.raider.nextAt = 500.0
	burning.units.mira.nextAt = -1.0
	var quench := Combat.preview(burning, "quench_leaves", "", Combat.INVALID_CELL, dry)
	var extinguished := Combat.commit(burning, quench)
	if not quench.get("ok", false) or "wet" not in Terrain.cell_definition(extinguished, second_oil).tags \
			or Effects.burning_surface(Terrain.cell_definition(extinguished, dry).tags):
		errors.append("the shared quench did not clear the linked oil fire")

func _test_thaw_and_discharge(errors: Array[String]) -> void:
	const HEAT := "ignite_leaves"
	var state := Grid.initial_state(null, 1)
	state.units = {
		"mira": state.units.mira, "protagonist": state.units.protagonist,
		"raider": state.units.raider, "wisp": state.units.wisp,
	}
	state.grid.focus = {}
	for tile: Dictionary in state.grid.cells.values():
		tile["elevation"] = 0
		tile["blocked"] = false
		tile["tags"] = []
		tile["group"] = ""
	var aim := Vector2i(1, 2)
	var middle := Vector2i(2, 2)
	var enemy := Vector2i(3, 2)
	var separate := Vector2i(5, 3)
	state.units.mira.cell = Vector2i(0, 2)
	state.units.protagonist.cell = Vector2i(2, 1)
	state.units.raider.cell = enemy
	state.units.wisp.cell = separate
	state.units.mira.moveRange = 1
	state.units.mira.nextAt = 1.0
	state.units.protagonist.nextAt = 0.0
	state.units.raider.nextAt = 500.0
	state.units.wisp.nextAt = 500.0
	for cell in [aim, middle, enemy, state.units.protagonist.cell, separate]:
		state.grid.cells[Terrain.cell_key(cell)].tags = ["frozen"]
	state = Combat.with_inventory(state, {"storm_charge": 1}, EmberItemCatalog.definitions())
	var cold_move := Grid.movement_field(state, "mira")
	if cold_move.iceEntries.get(aim) != middle or aim in Combat.valid_target_cells(state, CHARGE):
		errors.append("the empty ice should slide walkers and reject a ground discharge")
	var before := state.duplicate(true)
	var heating := Grid.action_plan(state, HEAT, aim)
	var occupied := Grid.action_plan(state, HEAT, enemy)
	if not heating.get("ok", false) or not occupied.get("ok", false):
		errors.append("Kai could not aim at both empty and occupied ice")
		return
	if heating.footprint.size() != 4 or occupied.resolved.get("hostile", true) \
			or not occupied.resolved.damage.is_empty() or occupied.resolved.cellChanges != heating.resolved.cellChanges:
		errors.append("heat should deterministically thaw terrain under an enemy without an attack")
	var blocked := state.duplicate(true)
	blocked["fieldGeometry"] = {"edges": {Terrain.world_edge_key(middle, enemy): true}}
	if enemy in Grid.action_plan(blocked, HEAT, aim).footprint:
		errors.append("a physical wall should separate a different ice patch from the thaw")
	var thawed := Combat.commit(state, heating.resolved)
	if state != before or Terrain.is_ice(thawed, middle) or not Terrain.is_ice(thawed, separate) \
			or Grid.movement_path(thawed, "mira", aim).size() != 2:
		errors.append("thaw preview or commit changed unrelated terrain or retained the ice slide")
	var strike := Grid.action_plan(thawed, CHARGE, aim)
	var damage: Dictionary = strike.get("resolved", {}).get("damage", {})
	if not damage.has("raider") or not damage.has("protagonist") or damage.has("wisp"):
		errors.append("restored water must conduct to the enemy and ally in that pool only")
		return
	var discharged := Combat.commit(thawed, strike.resolved)
	if discharged.inventory.has("storm_charge") or discharged.units.raider.hp >= thawed.units.raider.hp \
			or discharged.units.protagonist.hp >= thawed.units.protagonist.hp:
		errors.append("shared discharge did not consume one charge and apply the previewed chain")
