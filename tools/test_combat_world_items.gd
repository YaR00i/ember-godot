extends SceneTree
const Content=preload("res://tools/fixtures/ember_interaction_test_fixture.gd")
const Item=preload("res://scripts/ember_world_item_3d.gd")
const Combat=preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Grid=preload("res://scripts/prototypes/ember_combat_grid.gd")
const Circuit = preload("res://scripts/ember_mechanism_circuit.gd")
const Component = preload("res://scripts/ember_mechanism_component.gd")
var setup: Dictionary
var errors: Array[String]=[]
var hud: Control
var state: EmberExploreState
var fragile: RigidBody3D
var sturdy: RigidBody3D
const FRAGILE:="world_item:combat_fragile"
const STURDY:="world_item:combat_sturdy"
const DROPPED := "world_item:combat_plate_crate"
func _init() -> void:
	setup=Content.prepare(self);run.call_deferred()
func check(ok: bool,label: String) -> void:
	if not ok:errors.append(label);push_error(label)
func frames(n: int) -> void:
	for i in n:await physics_frame
func shot(label: String) -> void:
	var folder:=OS.get_environment("EMBER_CRATE_COMBAT_CAPTURE_DIR")
	if folder.is_empty():return
	await process_frame;await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(label+".png"))
func crate(parent: Node3D,id: String,at: Vector3,breaks: bool) -> RigidBody3D:
	var body:=Item.new();body.pickup_id=id;body.item_id="quest_crate";body.carryable=true;body.pushable=true;body.breakable=breaks
	body.break_effect=load("res://prefabs/items/quest_crate_break.scn");body.position=at;parent.add_child(body);return body
func turn_at(cell: Vector2i) -> void:
	hud._state.units.protagonist.cell=cell;hud._state.units.protagonist.nextAt=0.0;hud._state.units.shore_boar.nextAt=100.0
	# A lifecycle fixture needs several throws, independently of random criticals
	# and the production boar's small HP pool. Combat balance is not this gate.
	if hud._state.units.shore_boar.maxHp<200:
		hud._state.units.shore_boar.maxHp=200;hud._state.units.shore_boar.hp=200
	hud._state.rngSeed=71
	hud._refresh();
func resolve(command: String,target: String,cell:=Vector2i(-1,-1),choice:="throw") -> Dictionary:
	var snapshot: Dictionary=hud.state_snapshot()
	return Grid.command_preview(snapshot,command,target,snapshot.units.protagonist.cell,Vector2i(-1,-1),cell,choice)
func hit_throw(cell: Vector2i) -> Dictionary:
	for seed in range(1,201):
		hud._state.rngSeed=seed
		var candidate:=resolve(Combat.HELD_THROW_COMMAND,"",cell)
		if candidate.get("ok",false) and candidate.get("hit",false):return candidate
	return {}
func check_miss(snapshot: Dictionary,item_id: String) -> void:
	var trial:=snapshot.duplicate(true)
	var missed: Dictionary={}
	for seed in range(1,201):
		trial.rngSeed=seed
		var candidate:=Grid.command_preview(trial,Combat.HELD_THROW_COMMAND,"",trial.units.protagonist.cell,Vector2i(-1,-1),trial.units.shore_boar.cell)
		if candidate.get("ok",false) and not candidate.get("hit",true):missed=candidate;break
	check(not missed.is_empty(),"no reproducible miss case")
	if missed.is_empty():return
	var after:=Combat.commit(trial,missed)
	check(not after.holds.has("protagonist") and after.units[item_id].has("cell"),"miss kept thrown crate in hand")
	check(after.units.shore_boar.hp==trial.units.shore_boar.hp,"miss damaged enemy")
	check(after.units[item_id].hp==(0 if trial.units[item_id].worldItemBreakable else 1),"miss lost crate durability rule")
func perform(result: Dictionary,label: String) -> void:
	check(result.get("ok",false),label+": "+str(result.get("error","")))
	if not result.get("ok",false):return
	var before_turn: int=hud._state.turn
	print("COMMAND ",label," turn=",before_turn," outcome=",Combat.outcome(hud._state)," held=",hud._state.holds)
	hud._current_preview=result;hud._confirm_action()
	check(hud._state.turn>before_turn,label+": HUD did not commit command")
	await frames(40)


func add_charger(zone: Node3D) -> void:
	var circuit := Circuit.new()
	circuit.name = "FixtureCircuit"
	circuit.circuit_id = "battle_item_fixture"
	circuit.links = [{"from": "enable", "to": "charger", "port": 0}]
	var lever_target := Marker3D.new()
	lever_target.name = "LeverTarget"
	circuit.add_child(lever_target)
	var lever := Component.new()
	lever.component_id = "enable"
	lever.kind = "lever"
	lever.target_path = NodePath("../LeverTarget")
	circuit.add_child(lever)
	var target := Marker3D.new()
	target.name = "ChargerTarget"
	target.position = zone.field_corner + Vector3(24, 0, 24)
	circuit.add_child(target)
	var charger := Component.new()
	charger.component_id = "charger"
	charger.label = "Кодовый зарядник"
	charger.kind = "property_charger"
	charger.target_path = NodePath("../ChargerTarget")
	charger.socket_item_id = "quest_crate"
	charger.property_rule = {"property": "code", "value": 5}
	circuit.add_child(charger)
	zone.add_child(circuit)
	zone.mechanism_circuit_paths.append(zone.get_path_to(circuit))
	circuit.toggle_lever("enable")


func check_multiple_mechanism_inputs() -> void:
	var nodes := [
		{"id": "east", "kind": "plate", "label": "East", "required_weight": 1.0, "character_weight": 1.0},
		{"id": "west", "kind": "plate", "label": "West", "required_weight": 3.0, "character_weight": 1.0},
		{"id": "both", "kind": "all", "label": "Both"}, {"id": "passage", "kind": "door", "label": "Passage"},
	]
	var links := [
		{"from": "east", "to": "both", "port": 0},
		{"from": "west", "to": "both", "port": 1},
		{"from": "both", "to": "passage", "port": 0},
	]
	var gate := Vector2i(2, 0)
	var battle := {"units": {"hero": {"team": "hero", "hp": 3, "cell": Vector2i.ZERO}},
		"mechanisms": {"fixture": {"document": {"nodes": nodes, "links": links},
			"cells": {"east": Vector2i.ZERO, "west": Vector2i.RIGHT, "passage": gate},
			"sources": {}, "crates": {}, "timers": {}, "counters": {}, "latches": {}}}}
	Combat.Mechanisms.advance(battle, 0.0)
	check(battle.mechanismPassages.get(gate) == false, "one plate opened an AND passage")
	battle.units["crate"] = {"worldItemId": "fixture", "worldItemMass": 4.0, "hp": 1, "cell": Vector2i.RIGHT}
	Combat.Mechanisms.advance(battle, 0.0)
	check(battle.mechanismPassages.get(gate) == true, "independent plates did not open the shared passage")
	battle.units.hero.cell = gate
	Combat.Mechanisms.advance(battle, 0.0)
	check(battle.mechanismPassages.get(gate) == true, "passage closed on its occupant")
	battle.units.hero.cell = Vector2i.DOWN
	Combat.Mechanisms.advance(battle, 0.0)
	check(battle.mechanismPassages.get(gate) == false, "unoccupied passage did not close")


func check_battle_charger(scene: Node3D) -> void:
	var item := crate(scene, "combat_sturdy", Vector3(-264, 12.25, 264), false)
	await frames(20)
	scene._player.global_position = item.global_position + Vector3(0, 0, 6)
	scene._player._try_interact()
	check(item.change_carried_parameter(scene._player, {"property": "code", "value": 2}),
		"world did not set the initial code")
	state.persistence_enabled = true
	var zone := load("res://prefabs/items/shore_boar_zone.tscn").instantiate() as Node3D
	scene.add_child(zone)
	zone.get_node("Boar").set_physics_process(false)
	state.set_flag("shore_shells_delivered", true, false)
	add_charger(zone)
	await frames(4)
	var entry_result: Error = zone.engage("player")
	check(entry_result == OK, "charger fixture failed to enter combat: " + zone.last_error)
	if entry_result != OK:
		return
	var deadline := Time.get_ticks_msec() + 6000
	while not zone.presentation_complete and Time.get_ticks_msec() < deadline:
		await process_frame
	hud = zone.battle.get_node_or_null("CombatHUDLayer/CombatHUD") if is_instance_valid(zone.battle) else null
	check(is_instance_valid(hud) and zone.presentation_complete, "charger fixture did not open the combat HUD")
	if not is_instance_valid(hud) or not zone.presentation_complete:
		return
	if hud._deployment_active:
		check(hud._confirm_deployment(), "charge deployment failed")
	check(hud._state.holds.get("protagonist", "") == STURDY, "battle lost the held item")
	var charge_id := "__mechanism_charge/battle_item_fixture/charger"
	check(hud._state.units.get(STURDY, {}).get("worldItemProperties", {}).get("code") == 2, "battle entry lost the world item parameter")
	turn_at(Vector2i(1, 1))
	check(charge_id in Combat.command_ids_for_current_actor(hud.state_snapshot()), "charger missing from battle actions")
	check(resolve(charge_id, "protagonist").get("ok", false), "charger preview failed")
	check(hud._state.units.get(STURDY, {}).get("worldItemProperties", {}).get("code") == 2, "preview changed the battle item")
	hud._select_action(charge_id)
	await frames(40)
	check(hud._state.units.get(STURDY, {}).get("worldItemProperties", {}).get("code") == 5, "HUD charger did not update the held item")
	check(item.item_parameters().get("code") == 2, "battle attempt wrote the world item early")
	hud._retry_encounter()
	await frames(4)
	if hud._deployment_active:
		check(hud._confirm_deployment(), "charge Retry deployment failed")
	check(hud._state.units.get(STURDY, {}).get("worldItemProperties", {}).get("code") == 2, "Retry kept the changed parameter")
	turn_at(Vector2i(1, 1))
	hud._select_action(charge_id)
	await frames(40)
	hud._state.units.shore_boar.hp = 0
	check(EmberCombatTransition.finish(self, "victory", state, hud.state_snapshot()) == OK, "charger victory failed")
	await frames(6)
	check(item.is_carried() and not item.combat_suspended, "victory lost the carrier connection")
	check(item.item_parameters().get("code") == 5, "victory dropped the changed parameter")
	var cold := EmberExploreState.new()
	cold.storage_root = state.storage_root
	check(cold.load_autosave() and cold.world_items.get("combat_sturdy", {}).get("properties", {}).get("code") == 5,
		"autosave dropped the changed parameter")
	cold.free()


func add_fixture_floor(scene: Node3D) -> void:
	var floor := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160, 2, 160)
	shape.shape = box
	floor.position = Vector3(-264, 11, 296)
	floor.add_child(shape)
	scene.add_child(floor)


func add_plate_probe(scene: Node3D, at: Vector3) -> Node3D:
	var circuit := Circuit.new()
	circuit.circuit_id = "victory_drop_fixture"
	var plate := Area3D.new()
	plate.name = "Plate"
	plate.collision_layer = 0
	plate.collision_mask = 4
	plate.position = at
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3(12, 8, 12)
	shape.shape = box
	shape.position = Vector3.UP * 3
	plate.add_child(shape)
	circuit.add_child(plate)
	var component := Component.new()
	component.component_id = "pressure"
	component.label = "Victory pressure plate"
	component.kind = "plate"
	component.target_path = NodePath("../Plate")
	component.required_weight = 0.25
	component.settle_seconds = 0.0
	circuit.add_child(component)
	var latch := Component.new()
	latch.component_id = "memory"
	latch.label = "Victory plate latch"
	latch.kind = "latch"
	circuit.add_child(latch)
	circuit.links = [{"from": "pressure", "to": "memory", "port": 0}]
	scene.add_child(circuit)
	return circuit


func find_item(scene: Node, id: String) -> RigidBody3D:
	for body: RigidBody3D in get_nodes_in_group("ember_world_item_bodies"):
		if scene.is_ancestor_of(body) and body.pickup_id == id:
			return body
	return null


func check_victory_physical_save(scene: Node3D, fixture: PackedScene) -> void:
	var moved := crate(scene, "combat_sturdy", Vector3(-264, 12.25, 264), false)
	var dropped := crate(scene, "combat_plate_crate", Vector3(-282, 12.25, 320), false)
	crate(scene, "combat_fragile", Vector3(-248, 12.25, 320), true)
	await frames(20)
	var mira: Node3D = scene._party_followers.combat_world_actors().get("mira")
	check(is_instance_valid(mira), "fixture has no real Mira follower")
	if not is_instance_valid(mira):
		return
	moved.resume_after_combat(moved.global_position, scene._player)
	dropped.resume_after_combat(dropped.global_position, mira)
	var zone := load("res://prefabs/items/shore_boar_zone.tscn").instantiate() as Node3D
	scene.add_child(zone)
	zone.get_node("Boar").set_physics_process(false)
	var cell := Vector2i(3, 0)
	var plate_center: Vector3 = zone.field_corner + Vector3(cell.x + 0.5, 0.0, cell.y + 0.5) * zone.cell_size
	var live_plate := add_plate_probe(scene, plate_center)
	zone.mechanism_circuit_paths.append(zone.get_path_to(live_plate))
	state.set_flag("shore_shells_delivered", true, false)
	state.persistence_enabled = true
	check(state.save_autosave(), "could not seed the pre-battle autosave")
	await frames(4)
	var entered: Error = zone.engage("player")
	check(entered == OK, "physical save fixture could not enter the field: " + zone.last_error)
	if entered != OK:
		return
	var deadline := Time.get_ticks_msec() + 6000
	while not zone.presentation_complete and Time.get_ticks_msec() < deadline:
		await process_frame
	if not zone.presentation_complete:
		check(false, "physical save fixture had no native encounter HUD")
		return
	hud = zone.battle.get_node("CombatHUDLayer/CombatHUD")
	if hud._deployment_active:
		check(hud._confirm_deployment(), "physical save fixture could not deploy")
	var result: Dictionary = hud.state_snapshot()
	check(result.holds.get("protagonist") == STURDY and result.holds.get("mira") == DROPPED,
		"entry did not project the two original carriers")
	if not result.units.has(STURDY) or not result.units.has(DROPPED) or not result.units.has(FRAGILE):
		check(false, "fixture did not project all three physical objects")
		return
	var arena := zone.battle.get_node("Arena") as EmberCombatGrid3DWorld
	var at := arena.to_global(arena._world_position(cell, 0.06))
	result.holds = {"mira": STURDY}
	result.units[DROPPED]["cell"] = cell
	result.units[FRAGILE].hp = 0
	result.units.shore_boar.hp = 0
	Combat.Mechanisms.advance(result, 0.0)
	var pressure: Dictionary = result.get("mechanisms", {}).get(live_plate.circuit_id, {})
	check(pressure.get("values", {}).get("pressure", false) and pressure.get("latches", {}).get("memory", false),
		"dropped crate did not activate the projected plate and its latch")
	var before := state.world_items.duplicate(true)
	var previous_save := FileAccess.get_file_as_bytes(state.autosave_path())
	var storage := state.storage_root
	var blocked_root: String = setup.directory.path_join("blocked-field-autosave")
	var blocker := FileAccess.open(blocked_root, FileAccess.WRITE)
	if blocker == null:
		check(false, "could not arrange a write refusal for the field victory")
		return
	blocker.store_string("not a directory")
	blocker.close()
	state.storage_root = blocked_root
	var refusal := EmberCombatTransition.finish(self, "victory", state, result)
	state.storage_root = storage
	check(refusal == ERR_FILE_CANT_WRITE and state.combat_party_locked and zone.battle != null
		and state.world_items == before and moved.combat_suspended and dropped.combat_suspended
		and not state.flags.get(live_plate.latch_flag_key("memory"), false)
		and FileAccess.get_file_as_bytes(state.autosave_path()) == previous_save,
		"field write refusal changed the battle, live items, plate latch or prior save")
	check(EmberCombatTransition.finish(self, "victory", state, result) == OK, "physical projection could not commit")

	# Reopen the committed bytes before the deferred return can update any body.
	var cold := EmberExploreState.new()
	cold.storage_root = state.storage_root
	if not cold.load_autosave():
		check(false, "could not read the first victory autosave")
		cold.free()
		return
	var moved_row: Dictionary = cold.world_items.get("combat_sturdy", {})
	var dropped_row: Dictionary = cold.world_items.get("combat_plate_crate", {})
	check(moved_row.get("carrierHeroId") == "mira", "transferred crate kept the original carrier on disk")
	check(cold.world_items.get("combat_fragile", {}).get("count") == 0, "destroyed authored crate was not recorded on disk")
	check(cold.flags.get(live_plate.latch_flag_key("memory"), false), "first victory autosave missed the plate latch")
	check(not dropped_row.has("carrierHeroId") and Item.Records.vector(dropped_row.get("position", [0, 0, 0])).is_equal_approx(at),
		"dropped crate kept its carrier or lost its target position on disk")
	await frames(60)
	check(is_instance_valid(moved) and moved.is_carried() and moved.get("_carrier").get_ref() == mira,
		"live world did not adopt the new carrier")
	check(Item.Records.vector(moved_row.get("position", [0, 0, 0])).is_equal_approx(
		Item.Records.vector(state.world_items.combat_sturdy.position)), "carried crate position differs from the victory save")
	check(is_instance_valid(dropped) and not dropped.is_carried() and live_plate.get_node("Plate").overlaps_body(dropped)
		and live_plate.output_active("pressure"),
		"live dropped crate did not reach the pressure area: " + str(live_plate.diagnostics))

	state.persistence_enabled = false
	scene.free()
	state.restore_enabled = true
	state.adopt_loaded_save(cold)
	cold.free()
	var reopened := fixture.instantiate() as Node3D
	add_fixture_floor(reopened)
	var cold_plate := add_plate_probe(reopened, plate_center)
	root.add_child(reopened)
	current_scene = reopened
	await frames(60)
	var cold_moved := find_item(reopened, "combat_sturdy")
	var cold_dropped := find_item(reopened, "combat_plate_crate")
	var cold_mira: Node3D = reopened._party_followers.combat_world_actors().get("mira")
	check(is_instance_valid(cold_moved) and is_instance_valid(cold_mira) and cold_moved.is_carried()
		and cold_moved.get("_carrier").get_ref() == cold_mira, "cold scene did not restore the new carrier")
	check(is_instance_valid(cold_dropped) and not cold_dropped.is_carried() and cold_plate.get_node("Plate").overlaps_body(cold_dropped)
		and cold_plate.output_active("pressure"),
		"cold scene did not restore the dropped crate on the pressure area: " + str(cold_plate.diagnostics))
	check(find_item(reopened, "combat_fragile") == null, "cold scene restored a destroyed crate")
	reopened.queue_free()
	await process_frame


func run() -> void:
	create_timer(85).timeout.connect(func():push_error("crate combat timeout");quit(2))
	if setup.refused or setup.error!=OK:quit(2);return
	state=root.get_node("EmberExploreProgress");state.reset_new_game();state.persistence_enabled=false
	var authored:=Item.new();authored.breakable=true;authored.break_impact_speed=42;authored.throw_damage=11
	var packed:=PackedScene.new();check(packed.pack(authored)==OK,"item pack failed");authored.free()
	check(ResourceSaver.save(packed,"user://crate-properties.scn")==OK,"item scene save failed")
	var reopened=load("user://crate-properties.scn").instantiate()
	check(reopened.breakable and reopened.break_impact_speed==42 and reopened.throw_damage==11,"durability settings lost on reopen");reopened.free()
	var physical_save := "--victory-physical-save" in OS.get_cmdline_user_args()
	state.set_active_hero_ids(["protagonist", "mira"] if physical_save else ["protagonist"], false)
	var fixture := Content.save_map("crate_battle_fixture", setup.directory)
	var scene=fixture.instantiate();root.add_child(scene);current_scene=scene
	await frames(5);scene._player.set_physics_process(false);scene._party_followers.set_physics_process(false)
	add_fixture_floor(scene)
	if physical_save:
		await check_victory_physical_save(scene, fixture)
		state.persistence_enabled = false
		if errors.is_empty():
			print("VICTORY PHYSICAL SAVE PASS: transferred carrier, dropped position and live/cold pressure area")
		quit(0 if errors.is_empty() else 1)
		return
	if "--shared-mechanisms" in OS.get_cmdline_user_args():
		check_multiple_mechanism_inputs()
		await check_battle_charger(scene)
		state.persistence_enabled = false
		scene.queue_free()
		await process_frame
		if errors.is_empty():
			print("SHARED MECHANISMS PASS: two independent plates, HUD charger, typed parameter, Retry, victory and cold save")
		quit(0 if errors.is_empty() else 1)
		return
	var gentle:=crate(scene,"gentle",Vector3(-290,12.25,275),true)
	await frames(25);check(is_instance_valid(gentle) and state.world_items.gentle.count==1,"resting fragile crate broke")
	gentle.global_position=Vector3(-290,72,275);gentle.sleeping=false
	var drop_sturdy:=crate(scene,"drop_sturdy",Vector3(-280,72,310),false)
	await frames(90)
	check(not is_instance_valid(gentle) and state.world_items.gentle.count==0,"strong ground impact did not break fragile crate")
	check(is_instance_valid(drop_sturdy) and state.world_items.drop_sturdy.count==1,"strong impact broke sturdy crate")
	drop_sturdy.queue_free();await frames(2);state.world_items.drop_sturdy.count=0
	fragile=crate(scene,"combat_fragile",Vector3(-282,12.25,320),true)
	sturdy=crate(scene,"combat_sturdy",Vector3(-264,12.25,264),false)
	await frames(20)
	scene._player.global_position=fragile.global_position+Vector3(0,0,6);scene._player._try_interact();await frames(2)
	check(fragile.is_carried(),"world F failed to take fragile crate")
	state.persistence_enabled=true
	var zone=load("res://prefabs/items/shore_boar_zone.tscn").instantiate();scene.add_child(zone)
	zone.get_node("Boar").set_physics_process(false);state.set_flag("shore_shells_delivered",true,false)
	check(zone.engage("player")==OK,"in-place entry failed: "+zone.last_error)
	if zone.battle==null:quit(1);return
	var deadline:=Time.get_ticks_msec()+6000
	while not zone.presentation_complete and Time.get_ticks_msec()<deadline:await process_frame
	hud=zone.battle.get_node("CombatHUDLayer/CombatHUD")
	if hud._deployment_active:check(hud._confirm_deployment(),"deployment failed")
	await frames(3)
	var snapshot: Dictionary=hud.state_snapshot()
	check(snapshot.holds.get("protagonist","")==FRAGILE and snapshot.units.has(STURDY),"entry lost held/nearby world objects")
	check(fragile.combat_suspended and not fragile.visible and fragile.freeze,"world body was not suspended")
	check(Combat.state_validation_errors(snapshot).is_empty(),"object snapshot invalid: "+str(Combat.state_validation_errors(snapshot)))
	var invalid:=snapshot.duplicate(true);invalid.units[FRAGILE].team="hero"
	check(not Combat.state_validation_errors(invalid).is_empty(),"forged object team accepted")
	check(not Combat.current_unit_id(snapshot).begins_with("world_item:"),"crate received a turn")
	check(Combat.timeline(snapshot,12).all(func(entry):return not str(entry.get("id",entry.get("unitId",""))).begins_with("world_item:")),"crate entered initiative")
	await shot("held-crate")
	turn_at(Vector2i(1,1));hud._state.units.shore_boar.cell=Vector2i(2,1);hud._refresh()
	var before: Dictionary=hud.state_snapshot();var before_hash:=hash(before)
	check_miss(before,FRAGILE)
	var hit:=hit_throw(Vector2i(2,1))
	check(hit.get("ok",false) and hit.get("damage",{}).get("shore_boar",0)>0,"crate throw cannot hit occupied enemy cell")
	check(hash(before)==before_hash and state.world_items.combat_fragile.count==1,"preview mutated persistent item")
	await perform(hit,"fragile throw")
	check(hud._state.units[FRAGILE].hp==0 and hud._state.units.shore_boar.hp<before.units.shore_boar.hp,"fragile throw did not damage/break")
	check(state.world_items.combat_fragile.count==1,"unconfirmed attempt changed world")
	await shot("fragile-throw")
	hud._retry_encounter();await frames(4)
	check(hud._state.units[FRAGILE].hp==1 and hud._state.holds.get("protagonist","")==FRAGILE,"Retry lost original held crate")
	check(hud._state.units.keys().filter(func(id):return str(id)==FRAGILE).size()==1,"Retry duplicated crate")
	turn_at(Vector2i(1,1));hud._state.units.shore_boar.cell=Vector2i(3,2)
	await perform(resolve(Combat.HELD_THROW_COMMAND,"",Vector2i(1,2)),"fragile ground throw")
	check(hud._state.units[FRAGILE].hp==0,"fragile ground throw survived")
	turn_at(Vector2i(1,0));hud._state.units[STURDY].cell=Vector2i(2,0);hud._refresh()
	await perform(resolve("lift_throw",STURDY,Vector2i(-1,-1),"hold"),"lift sturdy")
	check(hud._state.holds.get("protagonist","")==STURDY,"sturdy did not become held")
	turn_at(Vector2i(1,1));hud._state.units.shore_boar.cell=Vector2i(2,1);hud._refresh()
	var hp_before: int=hud._state.units.shore_boar.hp
	check_miss(hud.state_snapshot(),STURDY)
	await perform(hit_throw(Vector2i(2,1)),"sturdy throw")
	check(hud._state.units[STURDY].hp==1 and hud._state.units.shore_boar.hp<hp_before,"sturdy throw did not damage/survive")
	if not hud._state.units[STURDY].has("cell"):quit(1);return
	var landing: Vector2i=hud._state.units[STURDY].cell
	check(landing!=hud._state.units.shore_boar.cell,"sturdy overlaps enemy after impact")
	turn_at(landing+Vector2i.LEFT)
	await perform(resolve("lift_throw",STURDY,Vector2i(-1,-1),"hold"),"repeat lift sturdy")
	check(hud._state.holds.get("protagonist","")==STURDY,"sturdy cannot be reused")
	turn_at(landing+Vector2i.LEFT)
	await perform(resolve(Combat.HELD_LOWER_COMMAND,"protagonist"),"lower sturdy")
	check(hud._state.units[STURDY].hp==1 and not hud._state.holds.has("protagonist"),"gentle lower broke/retained crate")
	await shot("sturdy-return")
	hud._state.units.shore_boar.hp=0
	check(Combat.outcome(hud._state)=="victory","object prevented victory")
	var result: Dictionary=hud.state_snapshot()
	check(EmberCombatTransition.finish(self,"victory",state,result)==OK,"victory return failed")
	await frames(6)
	check(state.world_items.combat_fragile.count==0 and state.world_items.combat_sturdy.count==1,"return lost item destruction/survival")
	check(is_instance_valid(sturdy) and not sturdy.combat_suspended and sturdy.visible,"surviving physical body did not resume")
	check(not state.combat_party_locked,"world remained locked")
	var loaded:=EmberExploreState.new();loaded.storage_root=state.storage_root
	check(loaded.load_autosave() and loaded.world_items.combat_fragile.count==0 and loaded.world_items.combat_sturdy.count==1,"cold autosave lost item outcome")
	check(not loaded.world_items.combat_fragile.has("carrierHeroId"), "destroyed crate kept its pre-battle carrier on disk")
	loaded.free()
	state.world_items["drop_crate_gate"]=state.world_items.combat_sturdy.duplicate(true)
	state.apply_combat_result({"units":{"world_item:drop_crate_gate":{"worldItemId":"drop_crate_gate","hp":0}}},false,0,true)
	check(not state.world_items.has("drop_crate_gate"),"destroyed dynamic drop left a tombstone")
	for i in 8:
		if scene._interaction_ui.is_open():scene._interaction_ui.advance()
	scene._player.global_position=sturdy.global_position+Vector3(0,0,6);scene._player._try_interact();await frames(2)
	check(sturdy.is_carried(),"returned sturdy crate cannot be taken with F")
	# A second, explicitly reset fixture attempt finishes while still holding the
	# same item; the world hand connection must resume too, not just ground poses.
	state.set_flag("shore_boar_defeated",false,false)
	check(zone.engage("player")==OK,"held return entry failed")
	deadline=Time.get_ticks_msec()+6000
	while not zone.presentation_complete and Time.get_ticks_msec()<deadline:await process_frame
	hud=zone.battle.get_node("CombatHUDLayer/CombatHUD")
	if hud._deployment_active:check(hud._confirm_deployment(),"held return deployment failed")
	check(hud._state.holds.get("protagonist","")==STURDY,"second entry lost held sturdy crate")
	hud._state.units.shore_boar.hp=0
	check(EmberCombatTransition.finish(self,"victory",state,hud.state_snapshot())==OK,"held return victory failed")
	await frames(6)
	check(is_instance_valid(sturdy) and sturdy.is_carried() and not sturdy.combat_suspended,"victory lost world carrier connection")
	state.persistence_enabled=false;scene.queue_free();await process_frame;await process_frame
	print("CRATE_COMBAT PASS: weak/strong impacts, two durable types, same held identity, object initiative, preview/commit, enemy damage, reuse/lower, Retry, victory/world F and cold save" if errors.is_empty() else "CRATE_COMBAT FAIL")
	quit(0 if errors.is_empty() else 1)
