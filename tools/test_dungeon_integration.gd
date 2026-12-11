extends SceneTree
## Shared menu and combat roundtrip. The original world and saves are disposable fixtures.

const Fixture := preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const Dungeon := preload("res://scenes/ember_dungeon/ember_dungeon.gd")
const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")
const HEAT := "kindle"
const FLASK := "item:rain_flask"
const CHARGE := "item:storm_charge"
const FROST_SALT := "item:frost_salt"
const LAMP_OIL := "item:lamp_oil"
const Layout := preload("res://scenes/ember_dungeon/dungeon_layout.gd")
const RoomType := preload("res://scenes/ember_dungeon/dungeon_room_type.gd")
const ItemStore := preload("res://addons/ember_import/ember_item_store.gd")
const NewItems := [
	"scout_laces", "leap_boots", "tarred_boots", "braced_boots", "padded_vest", "guide_cloak",
	"sluice_apron", "spring_bead", "sentry_seal", "river_guard_sword", "lamplighter_staff",
	"linen_bandage", "field_dressing", "mint_drops", "strong_decoction", "nut_flatbread",
	"rain_flask", "storm_charge", "frost_salt", "lamp_oil",
]
const MapId := EmberMapTransition.DUNGEON_MAP_ID
const LakePath := "res://scenes/ember_workshop_lake.tscn"
var _fixture_path: String
var _directory: String
var _setup: Dictionary

func _init() -> void:
	_directory = _fixture_directory()
	if _directory.is_empty():
		quit(2)
		return
	_setup = Fixture.prepare(self, _directory)
	_run.call_deferred()

func _fixture_directory() -> String:
	return "user://ember-tests/dungeon-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]

func _run() -> void:
	create_timer(260.0, true).timeout.connect(func() -> void: _check(false, "timeout"))
	var progress := root.get_node("EmberExploreProgress") as EmberExploreState
	if not _check(_setup.progress_isolated and _setup.error == OK, "isolated saves"):
		return
	var fixture := Fixture.save_map("dungeon_origin", _directory)
	if not _check(fixture != null, "source scene fixture"):
		return
	var real_island := "--dungeon-real-island" in OS.get_cmdline_user_args()
	_fixture_path = EmberMapTransition.scene_path(EmberMapTransition.DEFAULT_MAP_ID if real_island else "dungeon_origin")
	if not _check(change_scene_to_file(_fixture_path) == OK, "load origin"):
		return
	await scene_changed
	for frame in range(15):
		await physics_frame
	progress.persistence_enabled = true
	progress.restore_enabled = true
	progress.inventory["herb"] = 9
	progress.set_flag("dungeon_origin_flag", "keep", false)
	progress.set_party_follow_mode("train")
	var origin_pos: Vector3 = current_scene._player.global_position
	if not _check(progress.save_autosave(), "write isolated origin autosave"):
		return
	var save_path := progress.autosave_path()
	var hash_before := FileAccess.get_sha256(save_path)
	var catalog := (load(EmberMapTransition.scene_path(MapId)) as PackedScene).instantiate() as Dungeon
	var example := _sample_routes(catalog)
	catalog.free()
	if not _check(not example.is_empty(), "seed draws cover every battle order and both side room types"):
		return
	var pressure_seed: int = example.pressure
	var quiet_seed: int = example.quiet
	Dungeon.next_seed = pressure_seed
	Dungeon.next_gallery_mode = Dungeon.GalleryMode.DRY
	await _escape()
	var maps := current_scene.find_child("ExploreMaps", true, false) as Button
	if not _check(maps != null and maps.is_visible_in_tree() and maps.text == "Карты" and paused, "Esc → Карты"):
		return
	maps.pressed.emit()
	var selector := current_scene.find_child("ExploreTestLocations", true, false) as OptionButton
	var visit := current_scene.find_child("ExploreDungeonStartSeed", true, false) as Button
	var selection := -1
	for index in range(selector.item_count):
		if selector.get_item_metadata(index) == MapId:
			selection = index
			break
	if not _check(selection > 0 and selector.get_item_text(selection) == "Подземелье" and not selector.is_item_disabled(selection), "Подземелье in the regular map list"):
		return
	selector.select(selection)
	selector.item_selected.emit(selection)
	if not _check(visit != null and visit.is_visible_in_tree() and visit.text == "Короткий тест", "short route is a separate Maps action"):
		return
	await _capture("menu")
	visit.pressed.emit()
	await scene_changed
	for frame in range(36):
		await physics_frame
	var dungeon: Node = current_scene
	if not _check(dungeon.map_id == MapId and not dungeon.expedition and dungeon.run_seed == pressure_seed and not paused, "menu opens the short test explicitly"):
		return
	if not _check(EmberMapTransition.test_mode(progress) and not progress.persistence_enabled and not progress.inventory.has("herb"), "run has independent temporary progress"):
		return
	var gallery_index := _gallery_index(dungeon)
	if not _check(gallery_index == 2 and dungeon.plan == Layout.generate(pressure_seed, dungeon.room_specs)
			and not _gallery_is_wet(dungeon, gallery_index), "seed places the dry gallery last"):
		return
	var pressure_order := _route_types(dungeon)
	if not _check(_entries_match(dungeon, [1]), "both choices stay inactive until the first win"):
		return
	if not _check(_check_plans(dungeon.room_specs), "room profiles generate distinct valid layouts"):
		return
	var author_specs: Array[Dictionary] = dungeon.room_specs.duplicate(true)
	var custom: Resource = dungeon.battle_room_types[0].duplicate()
	custom.min_size = Vector2i(22, 16)
	custom.max_size = custom.min_size
	custom.shapes = 2
	author_specs[1] = custom.constraints(Vector2i(8, 6), Vector2i(8, 6))
	var edited := Layout.generate(pressure_seed, author_specs)
	if not _check(edited.rooms[1].size == Vector2i(22, 16) and edited.rooms[1].shape == 1,
			"editing the type card changes the generated room"):
		return
	progress.set_party_follow_mode("formation")
	var player: EmberPlayer = dungeon._player
	var at := player.global_position
	Input.action_press("move_east")
	for frame in range(45):
		await physics_frame
	Input.action_release("move_east")
	if not _check(player.global_position.distance_to(at) > 1.0 and player.is_on_floor(), "player moves on the physical floor"):
		return

	if not _check(_matches_lake_sources(dungeon.hosts), "same encounter and visual sources as the lake"):
		return
	print("PASS real Esc map list and shared battle scenes")

	var dry_intro: Dictionary = {}
	var gallery_entry: Dictionary = {}
	var gallery_positions: Dictionary = {}
	var route := _route_indices(dungeon, Layout.STANDARD_SLOT)
	for phase in route.size():
		var index: int = route[phase]
		if phase == 1:
			if not await _check_cache(dungeon, player, progress):
				return
			if not await _check_fork(dungeon, true):
				return
		if index == gallery_index:
			gallery_entry = progress.capture_save()
		var host: Node = dungeon.hosts[index]
		if index == gallery_index:
			gallery_positions = _gallery_positions(host)
			await _start_gallery_attack(dungeon, host, gallery_positions)
		else:
			_place_for_field_contact(dungeon, host)
		for frame in range(350):
			if host.battle != null and host.presentation_complete:
				break
			await physics_frame
		if not _check(host.battle != null and host.presentation_complete, "field entry " + str(host.last_error)):
			return
		var hud: Node = host.battle.get_node("CombatHUDLayer/CombatHUD")
		if hud.deployment_snapshot().active:
			var confirm := hud.find_child("CombatDeploymentReadyStart", true, false) as Button
			if not _check(confirm != null and not confirm.disabled, "valid deployment"):
				return
			confirm.pressed.emit()
		var first: Dictionary = hud.state_snapshot()
		var expected_encounter := host.encounter_definition() as EmberEncounterResource
		var units_expected: Array[Dictionary] = expected_encounter.enemy_instances()
		if not _check(hud._authored_encounter == expected_encounter and host.battle.scene_file_path == EmberCombatTransition.COMBAT_SCENE \
				and first.rngSeed == host.battle_seed and _counts_enemies(first) == units_expected.size(), "live encounter resource and shared HUD"):
			return
		if index == gallery_index:
			dry_intro = first
			if not _check(_wet_cells(dry_intro).is_empty(), "dry gallery projects no wet battle cells"):
				return
			if not await _check_gallery_surface_ai(hud, first) or not await _check_gallery_consumable_ai(hud, first):
				return
			if not await _check_gallery_three_step_ai(hud, first):
				return
		if index == 0:
			await _capture("battle")
			for unit: Dictionary in hud._state.units.values():
				if unit.team == "hero":
					unit.hp = 0
			hud._refresh()
			var retry := hud.find_child("CombatResultRetry", true, false) as Button
			if not _check(retry != null and retry.is_visible_in_tree(), "shared Retry in defeat"):
				return
			retry.pressed.emit()
			var restarted: Dictionary = hud.state_snapshot()
			if not _check(restarted.units == first.units and restarted.rngSeed == first.rngSeed, "Retry restores units and battle seed"):
				return
		if phase == 1 and not await _check_tactical_items(hud, first):
			return
		# Controlled results exercise the full UI and state commit for all three rooms.
		for unit: Dictionary in hud._state.units.values():
			if unit.team == "enemy":
				unit.hp = 0
		hud._state.units.mira.hp = maxi(1, first.units.mira.hp - 2)
		hud._state.units.mira.mp = maxi(0, first.units.mira.mp - 1)
		var expected_hp: int = hud._state.units.mira.hp
		var expected_mp: int = hud._state.units.mira.mp
		hud._refresh()
		for frame in range(240):
			if host.battle == null and dungeon._player.can_process() and dungeon.cleared_count == phase + 1 and not is_instance_valid(dungeon.gates[index]):
				break
			await physics_frame
		var mira := progress.party_member_view("mira")
		if not _check(host.battle == null and dungeon.cleared_count == phase + 1 and not is_instance_valid(dungeon.gates[index]), "victory hands control back and opens the gate"):
			return
		if phase < 2 and not _check(mira.hp == expected_hp and mira.mp == expected_mp, "resources carry into next fight"):
			return
		if phase == 1:
			if not _check(not progress.inventory.has("rain_flask") and not progress.inventory.has("storm_charge")
					and not progress.inventory.has("frost_salt") and not progress.inventory.has("lamp_oil"),
					"successful battle returns the spent inventory to the shared exploration bag"):
				return
			if not await _check_branch_reward(dungeon, Layout.STANDARD_SLOT):
				return
	var exit_area := dungeon.get_node("Map/Props/RunExit") as Area3D
	player.global_position = Vector3(exit_area.global_position.x, 0.12, exit_area.global_position.z)
	player.reset_physics_interpolation()
	for frame in range(16):
		await physics_frame
	if not _check(not dungeon.completed and player._nearest() == exit_area
			and FileAccess.get_sha256(save_path) == hash_before, "final victory exposes F and preserves original autosave"):
		return
	player._try_interact()
	var summary := dungeon.find_child("DungeonRunSummary", true, false) as ConfirmationDialog
	if not _check(dungeon.completed and summary.visible and "Опыт и уровни" in summary.dialog_text
			and "Добыча" in summary.dialog_text and dungeon._victories.size() == 3, "F presents actual run results"):
		return
	summary.hide()
	var after_result := progress.capture_save()
	player._try_interact()
	if not _check(summary.visible and progress.inventory == after_result.inventory
			and progress.capture_save().party == after_result.party, "reopening the results does not pay twice"):
		return
	summary.hide()
	var old_plan: Dictionary = dungeon.plan
	dungeon._restart(pressure_seed)
	await scene_changed
	dungeon = current_scene
	if not _check(dungeon.run_seed == pressure_seed and dungeon.plan == old_plan and dungeon.cleared_count == 0 and EmberMapTransition.has_dungeon_return(self), "restart restores same map and preserves origin"):
		return
	if not _check(dungeon.chosen_branch_slot == -1 and dungeon.get_node_or_null("Map/Regions/BranchReward") == null,
			"same-seed restart clears branch selection and reward"):
		return
	if not await _run_alternate_battles(dungeon, Layout.HARD_SLOT, true):
		return
	print("PASS both forward routes on seed ", pressure_seed, " reach the same final encounter; Retry and both chest payouts verified")
	var option := dungeon.find_child("DungeonGalleryMode", true, false) as OptionButton
	option.select(Dungeon.GalleryMode.WET)
	dungeon._start_entered_seed()
	var restart_prompt := dungeon.find_child("DungeonRestartConfirmation", true, false) as ConfirmationDialog
	if not _check(restart_prompt.visible, "seed restart asks to replace the run"):
		return
	restart_prompt.get_ok_button().pressed.emit()
	await scene_changed
	dungeon = current_scene
	if not _check(dungeon.plan == old_plan and _gallery_is_wet(dungeon, gallery_index)
			and _route_types(dungeon) == pressure_order, "wet comparison keeps the same room types, order and plan"):
		return
	# The full run above tests first combat and the normal gate. Open that gate
	# here to measure only the alternative gallery with the same battle seed.
	for phase in range(2):
		dungeon._on_fight_returned(true, route[phase])
	progress.restore_location_snapshot(gallery_entry, "mira", "formation", false)
	var wet_host: Node = dungeon.hosts[gallery_index]
	player = dungeon._player
	await _start_gallery_attack(dungeon, wet_host, gallery_positions)
	for frame in range(350):
		if wet_host.battle != null and wet_host.presentation_complete:
			break
		await physics_frame
	if not _check(wet_host.battle != null and wet_host.presentation_complete, "enter the wet gallery"):
		return
	var wet_hud: Node = wet_host.battle.get_node("CombatHUDLayer/CombatHUD")
	if wet_hud.deployment_snapshot().active:
		wet_hud.find_child("CombatDeploymentReadyStart", true, false).pressed.emit()
	var wet_intro: Dictionary = wet_hud.state_snapshot()
	if wet_intro.units != dry_intro.units or wet_intro.grid.deployment != dry_intro.grid.deployment:
		print("Gallery comparison: dry ", _opening_positions(dry_intro), " wet ", _opening_positions(wet_intro))
	if not _check(wet_intro.rngSeed == dry_intro.rngSeed
			and wet_intro.grid.deployment == dry_intro.grid.deployment
			and wet_intro.units == dry_intro.units
			and not _wet_cells(wet_intro).is_empty(),
			"wet and dry comparison uses the same source encounter, deployment and RNG"):
		return
	if not _check(_spark_differs(dry_intro, wet_intro), "only the flooded floor connects the points for chain attacks"):
		return
	await _capture("wet-gallery")
	if not await _check_gallery_ice_combo(wet_hud, wet_intro):
		return
	for unit: Dictionary in wet_hud._state.units.values():
		if unit.team == "hero":
			unit.hp = 0
	wet_hud._refresh()
	var restart_wet := wet_hud.find_child("CombatResultLoad", true, false) as Button
	restart_wet.pressed.emit()
	await scene_changed
	dungeon = current_scene
	if not _check(_gallery_is_wet(dungeon, gallery_index) and dungeon.plan == old_plan, "defeat restarts the selected gallery case"):
		return
	var first_host: Node = dungeon.hosts[0]
	player = dungeon._player
	_place_for_field_contact(dungeon, first_host)
	for frame in range(350):
		if first_host.battle != null and first_host.presentation_complete:
			break
		await physics_frame
	if not _check(first_host.battle != null and first_host.presentation_complete, "enter fight before restarting from defeat"):
		return
	var first_hud: Node = first_host.battle.get_node("CombatHUDLayer/CombatHUD")
	if first_hud.deployment_snapshot().active:
		first_hud.find_child("CombatDeploymentReadyStart", true, false).pressed.emit()
	for unit: Dictionary in first_hud._state.units.values():
		if unit.team == "hero":
			unit.hp = 0
	first_hud._refresh()
	var start_over := first_hud.find_child("CombatResultLoad", true, false) as Button
	if not _check(start_over.is_visible_in_tree() and start_over.text == "Начать забег заново", "common defeat screen can restart the run"):
		return
	start_over.pressed.emit()
	await scene_changed
	dungeon = current_scene
	if not _check(dungeon.run_seed == pressure_seed and dungeon.cleared_count == 0 and not progress.combat_party_locked, "defeat restart unlocks the next run"):
		return
	print("PASS ordered fights, warehouse, gallery comparison, Retry and restart; seed=", pressure_seed)
	var notched_warehouse_seed := 476
	dungeon._restart(notched_warehouse_seed, Dungeon.GalleryMode.SEEDED)
	await scene_changed
	dungeon = current_scene
	for frame in 12:
		await physics_frame
	if not await _check_cache(dungeon, dungeon._player, progress):
		return
	print("PASS crate placement and floor under the plate in the notched warehouse; seed=", notched_warehouse_seed)
	dungeon._restart(quiet_seed, Dungeon.GalleryMode.SEEDED)
	await scene_changed
	dungeon = current_scene
	var alternate_order := _route_types(dungeon)
	var gallery_picker := dungeon.find_child("DungeonGalleryMode", true, false) as OptionButton
	if not _check(dungeon.run_seed == quiet_seed and alternate_order != pressure_order
			and _gallery_index(dungeon) == -1 and not gallery_picker.is_visible_in_tree(),
			"second seed substitutes new fights for the gallery and hides its variant control"):
		return
	if not _check(_matches_lake_sources(dungeon.hosts), "alternative fields use lake sources"):
		return
	var quiet_chest := dungeon.get_node_or_null("Map/Regions/RunChest") as EmberRegion
	if not _check(quiet_chest != null and quiet_chest.chest_is_accessible()
			and dungeon.get_node_or_null("Map/Props/PressureCache") == null, "second seed generates the unlocked cache"):
		return
	var food := int(progress.inventory.get("meat_bun", 0))
	quiet_chest.activate()
	quiet_chest.activate()
	if not _check(int(progress.inventory.get("meat_bun", 0)) == food + 1, "quiet cache grants its item once"):
		return
	if not await _run_alternate_battles(dungeon, example.quiet_branch):
		return
	print("PASS alternative battle lineup without gallery and quiet cache; seed=", quiet_seed)
	await _escape()
	var return_button := dungeon.find_child("ExploreReturnFromDungeon", true, false) as Button
	if not _check(return_button != null and return_button.is_visible_in_tree(), "return offered in same Esc menu"):
		return
	return_button.pressed.emit()
	var leave := dungeon.find_child("ExploreDungeonLeaveConfirmation", true, false) as ConfirmationDialog
	if not _check(leave.visible and current_scene == dungeon, "early return requests confirmation"):
		return
	leave.hide()
	await _escape()
	summary = dungeon.find_child("DungeonRunSummary", true, false) as ConfirmationDialog
	if not _check(current_scene == dungeon and not paused, "cancel early return keeps exploration"):
		return
	dungeon._open_run_summary()
	if not _check(summary.visible and not summary.get_ok_button().disabled, "final results can return to origin"):
		return
	summary.get_ok_button().pressed.emit()
	await scene_changed
	if not _check(current_scene.scene_file_path == _fixture_path and not paused \
			and progress.persistence_enabled and progress.restore_enabled and not EmberMapTransition.test_mode(progress), "return restores source world and save mode"):
		return
	var landed: Vector3 = current_scene._player.global_position
	if not _check(Vector2(landed.x, landed.z).distance_to(Vector2(origin_pos.x, origin_pos.z)) < 0.3 \
			and progress.party_follow_mode == "train" and progress.inventory.get("herb") == 9 and progress.flags.get("dungeon_origin_flag") == "keep" \
			and FileAccess.get_sha256(save_path) == hash_before, "original position, inventory, quest state and save bytes"):
		return
	progress.persistence_enabled = false
	print("PASS return to interrupted exploration with original progress")
	quit(0)

func _check_gallery_surface_ai(hud: Node, opening: Dictionary) -> bool:
	const WISP := "lake_storm_wisp"
	const ARCHER := "lake_marksman"
	var base := opening.duplicate(true)
	if not _check(base.units.has(WISP) and base.units.has(ARCHER), "the actual gallery uses both shared enemy cards"):
		return false
	base.units[WISP].carriedItems.clear()
	base.units[ARCHER].carriedItems.clear()
	base.units[WISP].cell = Vector2i(0, 3)
	base.units[ARCHER].cell = Vector2i(0, 2)
	base.units[WISP].moveRange = 0
	base.units[ARCHER].moveRange = 0
	base.units.mira.cell = Vector2i(4, 2)
	base.units.protagonist.cell = Vector2i(5, 2)
	base.units.mira.nextAt = 0.0
	base.units.protagonist.nextAt = 5.0
	for surface: String in ["wet", "oil", "frozen"]:
		var scenario := base.duplicate(true)
		scenario.units[ARCHER].nextAt = 1.0 if surface != "wet" else 100.0
		scenario.units[WISP].nextAt = 2.0 if surface != "oil" else 100.0
		if surface == "oil":
			scenario.units.mira.cell = Vector2i(3, 2)
			scenario.grid.cells["2:2"].tags = ["oil"]
		else:
			for x in range(2, 6):
				scenario.grid.cells[Terrain.cell_key(Vector2i(x, 2))].tags = [surface]
		hud._state = scenario.duplicate(true)
		hud._pending_actor_id = ""
		hud._pending_cell = Combat.INVALID_CELL
		hud._refresh()
		hud._select_action("defend")
		var after: Dictionary = hud.state_snapshot()
		if surface == "oil":
			if not _check("burning_oil" in Terrain.cell_definition(after, Vector2i(2, 2)).tags
					and after.units[ARCHER].mp == 0, "enemy archer chose to ignite an empty oil cell beside Mira"):
				return false
		else:
			if not _check(after.units[WISP].mp == scenario.units[WISP].mp - int(Combat.action_definition("spark").mpCost)
					and after.units.mira.hp < scenario.units.mira.hp
					and after.units.protagonist.hp < scenario.units.protagonist.hp
					and after.units[ARCHER].hp == scenario.units[ARCHER].hp,
					"enemy wisp hits both heroes beyond direct range through %s water" % surface):
				return false
			if surface == "frozen" and not _check(after.units[ARCHER].mp == 0
					and "wet" in Terrain.cell_definition(after, Vector2i(2, 2)).tags,
					"the archer heated the ice before the wisp acted in the same live battle"):
				return false
		await physics_frame
	hud._state = opening.duplicate(true)
	hud._pending_actor_id = ""
	hud._pending_cell = Combat.INVALID_CELL
	hud._refresh()
	print("PASS live Gallery enemy turns: ground spark, oil ignition, coordinated thaw and spark")
	return true


func _check_gallery_consumable_ai(hud: Node, opening: Dictionary) -> bool:
	const WISP := "lake_storm_wisp"
	const ARCHER := "lake_marksman"
	if not _check(opening.units[ARCHER].carriedItems.get("rain_flask") == 1
			and opening.units[WISP].carriedItems.get("lamp_oil") == 1, "the shared enemy cards supply the Gallery kits"):
		return false
	for water in [true, false]:
		var fixture := opening.duplicate(true)
		fixture.units.mira.nextAt = 0.0
		fixture.units.protagonist.nextAt = 5.0
		fixture.units[ARCHER].nextAt = 1.0 if water else 2.0
		fixture.units[WISP].nextAt = 2.0 if water else 1.0
		fixture.units[ARCHER].cell = Vector2i(0, 2)
		fixture.units[WISP].cell = Vector2i(0, 3) if water else Vector2i(0, 1)
		fixture.units[ARCHER].moveRange = 0
		fixture.units[WISP].moveRange = 0
		fixture.units.mira.cell = Vector2i(4, 2) if water else Vector2i(3, 2)
		fixture.units.protagonist.cell = Vector2i(2, 2) if water else Vector2i(5, 4)
		hud._state = fixture.duplicate(true)
		hud._pending_actor_id = ""
		hud._pending_cell = Combat.INVALID_CELL
		hud._refresh()
		hud._select_action("defend")
		var after: Dictionary = hud.state_snapshot()
		var maker := ARCHER if water else WISP
		var caster := WISP if water else ARCHER
		var item_id := "rain_flask" if water else "lamp_oil"
		var cast := "Искра" if water else "Уголёк"
		var setup_name := "Фляга ливня" if water else "Ламповое масло"
		var turns := PackedStringArray(after.log.slice(-2))
		if not _check(after.turn == fixture.turn + 3 and turns.size() == 2
				and setup_name in turns[0] and cast in turns[1]
				and not after.units[maker].carriedItems.has(item_id) and after.inventory == opening.inventory
				and after.units[caster].carriedItems == opening.units[caster].carriedItems,
				"both real enemy turns use their own kit and the shared follow-up: " + str(turns)):
			return false
		if water:
			if not _check(after.units.mira.hp < fixture.units.mira.hp
					and after.units.protagonist.hp < fixture.units.protagonist.hp
					and after.units[maker].hp == fixture.units[maker].hp,
					"the flask and ground lightning hit both heroes across the new pool: " + str(turns)):
				return false
		elif not _check(after.grid.cells.values().any(func(tile: Dictionary) -> bool: return "burning_oil" in tile.tags),
				"the archer lights the oil created by its ally"):
			return false
		for tick in 8:
			await physics_frame
	for unit: Dictionary in hud._state.units.values():
		if unit.team == "hero":
			unit.hp = 0
	hud._refresh()
	var retry := hud.find_child("CombatResultRetry", true, false) as Button
	if not _check(retry != null and retry.is_visible_in_tree(), "the Gallery can retry after the combo"):
		return false
	retry.pressed.emit()
	var reset: Dictionary = hud.state_snapshot()
	if not _check(reset.inventory == opening.inventory and reset.grid.cells == opening.grid.cells
			and reset.units[ARCHER].carriedItems == opening.units[ARCHER].carriedItems
			and reset.units[WISP].carriedItems == opening.units[WISP].carriedItems,
			"Retry restores both enemies' supplies, the field and the party inventory"):
		return false
	print("PASS live Gallery: enemy flask then spark, enemy oil then fire, owned stock and Retry")
	return true


func _check_gallery_three_step_ai(hud: Node, opening: Dictionary) -> bool:
	const WISP := "lake_storm_wisp"
	const ARCHER := "lake_marksman"
	var fixture := opening.duplicate(true)
	var expected: Array[Vector2i] = [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2), Vector2i(6, 2)]
	if not _check(_wet_cells(fixture).is_empty() and fixture.units[ARCHER].carriedItems.get("rain_flask") == 1,
			"the dry Gallery starts with one flask and a dry route"):
		return false
	fixture.units.protagonist.nextAt = 0.0
	fixture.units.mira.nextAt = 108.0
	fixture.units[ARCHER].nextAt = 1.0
	fixture.units[WISP].nextAt = 30.0
	fixture.units[ARCHER].cell = Vector2i(1, 2)
	fixture.units[WISP].cell = Vector2i(3, 3)
	fixture.units.mira.cell = expected[0]
	fixture.units.protagonist.cell = Vector2i(7, 4)
	fixture.units[ARCHER].moveRange = 0
	fixture.units[WISP].moveRange = 0
	hud._state = fixture.duplicate(true)
	hud._pending_actor_id = ""
	hud._pending_cell = Combat.INVALID_CELL
	hud._refresh()
	await create_timer(0.5).timeout
	hud._select_action("defend")
	var ice: Dictionary = hud.state_snapshot()
	var turns := PackedStringArray(ice.log.slice(-2))
	if not _check(ice.turn == fixture.turn + 3 and turns.size() == 2 and "Фляга ливня" in turns[0]
			and "Холодный укол" in turns[1] and not ice.units[ARCHER].carriedItems.has("rain_flask")
			and ice.inventory == opening.inventory and not Terrain.is_ice(ice, expected[0]),
			"the normal enemy turns create a puddle and turn it into ice: " + str(turns)):
		return false
	for index in range(1, expected.size() - 1):
		if not _check(Terrain.is_ice(ice, expected[index]), "the flask supplied all ice cells for the slide"):
			return false
	await _wait_projected_action(hud)
	hud._select_action("defend")
	var slid: Dictionary = hud.state_snapshot()
	var last := str(slid.log[-1])
	if not _check(slid.turn == ice.turn + 2 and slid.units.mira.cell == expected[-1]
			and "Порыв" in last and "скользит по льду до G3" in last
			and slid.units[ARCHER].mp == fixture.units[ARCHER].mp - int(Combat.action_definition("gust").mpCost)
			and slid.units[WISP].mp == fixture.units[WISP].mp - int(Combat.action_definition("chill").mpCost),
			"the same archer returns after Kai's turn and carries out the full push: " + last):
		return false
	if not await _check_gallery_slide_animation(hud, expected):
		return false
	for unit: Dictionary in hud._state.units.values():
		if unit.team == "hero":
			unit.hp = 0
	hud._refresh()
	var retry := hud.find_child("CombatResultRetry", true, false) as Button
	if not _check(retry != null and retry.is_visible_in_tree(), "Retry offered after the three enemy actions"):
		return false
	retry.pressed.emit()
	var reset: Dictionary = hud.state_snapshot()
	if not _check(reset.grid.cells == opening.grid.cells and reset.inventory == opening.inventory
			and reset.units[ARCHER].carriedItems == opening.units[ARCHER].carriedItems
			and reset.units[ARCHER].mp == opening.units[ARCHER].mp and reset.units[WISP].mp == opening.units[WISP].mp,
			"Retry restores the dry grid, both MP pools and the archer's flask"):
		return false
	print("PASS live dry Gallery: enemy flask, enemy freeze, enemy Gust, full 3D slide and Retry")
	return true


func _check_gallery_ice_combo(hud: Node, opening: Dictionary) -> bool:
	const WISP := "lake_storm_wisp"
	const ARCHER := "lake_marksman"
	var fixture := opening.duplicate(true)
	var expected: Array[Vector2i] = [Vector2i(5, 3), Vector2i(4, 3), Vector2i(3, 3), Vector2i(2, 3), Vector2i(1, 3), Vector2i(0, 3)]
	for index in range(1, expected.size() - 1):
		if not _check("wet" in Terrain.cell_definition(fixture, expected[index]).tags, "the wet Gallery supplies the whole puddle"):
			return false
	fixture.units.mira.nextAt = 4.0
	fixture.units.protagonist.nextAt = 0.0
	fixture.units[WISP].nextAt = 1.0
	fixture.units[ARCHER].nextAt = 2.0
	fixture.units[WISP].cell = Vector2i(2, 2)
	fixture.units[ARCHER].cell = Vector2i(6, 3)
	fixture.units.mira.cell = expected[0]
	fixture.units.protagonist.cell = Vector2i(6, 4)
	fixture.units[WISP].moveRange = 0
	fixture.units[ARCHER].moveRange = 0
	hud._state = fixture.duplicate(true)
	hud._pending_actor_id = ""
	hud._pending_cell = Combat.INVALID_CELL
	hud._refresh()
	await create_timer(0.5).timeout
	hud._select_action("defend")
	var after: Dictionary = hud.state_snapshot()
	var turns := PackedStringArray(after.log.slice(-2))
	if not _check(after.turn == fixture.turn + 3 and turns.size() == 2
			and "Холодный укол" in turns[0] and "Порыв" in turns[1]
			and "скользит по льду до A4" in turns[1] and after.units.mira.cell == expected[-1]
			and after.units[WISP].mp == fixture.units[WISP].mp - int(Combat.action_definition("chill").mpCost)
			and after.units[ARCHER].mp == fixture.units[ARCHER].mp - int(Combat.action_definition("gust").mpCost),
			"live enemy turns freeze the pool and push Mira through it: " + str(turns)):
		return false
	for index in range(1, expected.size() - 1):
		if not _check(Terrain.is_ice(after, expected[index]), "the shared water tiles became ice"):
			return false
	if not await _check_gallery_slide_animation(hud, expected):
		return false
	for unit: Dictionary in hud._state.units.values():
		if unit.team == "hero":
			unit.hp = 0
	hud._refresh()
	var retry := hud.find_child("CombatResultRetry", true, false) as Button
	if not _check(retry != null and retry.is_visible_in_tree(), "Retry offered after the ice combo"):
		return false
	retry.pressed.emit()
	var reset: Dictionary = hud.state_snapshot()
	if not _check(_wet_cells(reset) == _wet_cells(opening) and reset.units[WISP].mp == opening.units[WISP].mp
			and reset.units[ARCHER].mp == opening.units[ARCHER].mp, "Retry restores the original water and both enemies' MP"):
		return false
	print("PASS live wet Gallery: enemy freeze, enemy Gust, full 3D ice slide and Retry")
	return true


func _check_gallery_slide_animation(hud: Node, expected: Array[Vector2i]) -> bool:
	var world: Node = hud._external_3d_world
	if not _check(is_instance_valid(world), "the Gallery uses the battle view for the slide"):
		return false
	var mira_body: Node3D = world._unit_roots.get("mira")
	if not _check(is_instance_valid(mira_body), "Mira is shown in the battle view"):
		return false
	var start: Vector3 = world._world_position(expected[0])
	var entry: Vector3 = world._world_position(expected[1])
	var landing: Vector3 = world._world_position(expected[-1])
	var travel := Vector2(landing.x - start.x, landing.z - start.z)
	var origin := Vector2(start.x, start.z)
	var entry_progress := Vector2(entry.x - start.x, entry.z - start.z).dot(travel) / travel.length_squared()
	var saw_slide := false
	var reached_landing := false
	for frame in range(150):
		await physics_frame
		mira_body = world._unit_roots.get("mira")
		if not is_instance_valid(mira_body):
			continue
		var position := Vector2(mira_body.position.x, mira_body.position.z)
		var progress := (position - origin).dot(travel) / travel.length_squared()
		saw_slide = saw_slide or (progress > entry_progress + 0.04 and progress < 0.94)
		reached_landing = position.distance_to(origin + travel) < 0.03
		if reached_landing and saw_slide:
			break
	return _check(saw_slide and reached_landing, "the 3D actor passes over the ice before reaching the resolved cell")


func _check_tactical_items(hud: Node, opening: Dictionary) -> bool:
	if not _check(opening.inventory.get("rain_flask", 0) == 1 and opening.inventory.get("storm_charge", 0) == 1
			and opening.inventory.get("frost_salt", 0) == 1 and opening.inventory.get("lamp_oil", 0) == 1,
			"the warehouse rewards four tactical items to the live combat bag"):
		return false
	var fixture := opening.duplicate(true)
	var target := ""
	for id: String in fixture.units:
		if fixture.units[id].team == "enemy":
			target = id
			break
	if not _check(not target.is_empty(), "find a live opponent for the tactical test"):
		return false
	# Stage the pair near the existing enemy to test the commands and Retry
	# independently of how the opening movement is played.
	var center: Vector2i = fixture.units[target].cell
	var nearby: Array[Vector2i] = []
	for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var cell := center + offset
		var tile := Terrain.cell_definition(fixture, cell)
		if not tile.get("blocked", true) and not Terrain.world_edge_blocked(fixture, center, cell) \
				and int(tile.get("elevation", 0)) == Terrain.elevation(fixture, center):
			nearby.append(cell)
	if not _check(nearby.size() >= 3, "fixture has a puddle aim and two nearby positions"):
		return false
	var aim := nearby[0]
	fixture.units.mira.cell = nearby[1]
	fixture.units.protagonist.cell = nearby[2]
	fixture.units.mira.nextAt = 0.0
	fixture.units.protagonist.nextAt = 1.0
	fixture.units[target].nextAt = 500.0
	fixture.units[target].statuses.erase("wet")
	for cell in [aim, center]:
		var tile: Dictionary = fixture.grid.cells[Terrain.cell_key(cell)]
		tile.tags = []
		tile.group = ""
	for attempt in 2:
		hud._state = fixture.duplicate(true)
		hud._pending_actor_id = ""
		hud._pending_cell = Combat.INVALID_CELL
		hud._refresh()
		if not _check(FLASK in Combat.combat_item_ids(hud.state_snapshot())
				and aim not in hud._action_target_cells(CHARGE),
				"shared HUD exposes the flask and rejects charging dry ground"):
			return false
		hud._select_action(FLASK)
		if not _check(hud._radial_targeting and aim in hud._action_target_cells(FLASK),
				"shared item targeting accepts the empty cell"):
			return false
		hud._on_grid_cell_hovered(aim)
		if not _check(hud._current_preview.get("cellChanges", {}).has(Terrain.cell_key(aim)),
				"aiming previews the puddle before confirmation"):
			return false
		hud._cancel_radial_targeting()
		if not _check(hud.state_snapshot() == fixture, "canceling the throw changes no cell, turn or inventory"):
			return false
		hud._select_action(FLASK)
		hud._on_grid_cell_chosen(aim, "")
		await _wait_projected_action(hud)
		var wet: Dictionary = hud.state_snapshot()
		if not _check("wet" in Terrain.cell_definition(wet, aim).tags and "wet" in Terrain.cell_definition(wet, center).tags
				and not wet.inventory.has("rain_flask") and wet.inventory.get("storm_charge", 0) == 1
				and aim in hud._action_target_cells(CHARGE),
				"flask confirmation creates a puddle over empty and occupied cells and spends one item"):
			return false
		if attempt == 0 and DisplayServer.get_name() != "headless":
			var world := hud._external_3d_world as Node3D
			if not _check(is_instance_valid(world) and is_instance_valid(world.find_child("WorldSurfaceStates", true, false)),
					"the existing 3D surface projection displays the committed puddle"):
				return false
			await _capture("flask-puddle")
		if not await _check_ice_and_oil_in_combat(hud, aim, attempt == 0):
			return false
		if not await _check_thaw_and_discharge(hud, aim, target, attempt == 0):
			return false
		if attempt == 0:
			for unit: Dictionary in hud._state.units.values():
				if unit.team == "hero":
					unit.hp = 0
			hud._refresh()
			var retry := hud.find_child("CombatResultRetry", true, false) as Button
			if not _check(retry != null and retry.is_visible_in_tree(), "retry is available after spending the kit"):
				return false
			retry.pressed.emit()
			var reset: Dictionary = hud.state_snapshot()
			if not _check(reset.inventory == opening.inventory and reset.units == opening.units and reset.grid.cells == opening.grid.cells,
					"Retry restores all four items and clears their battle effects"):
				return false
			await physics_frame
	print("PASS real combat HUD: flask, salt, oil fire, heat, discharge and Retry")
	return true

func _check_ice_and_oil_in_combat(hud: Node, aim: Vector2i, capture: bool) -> bool:
	hud._select_action(FROST_SALT)
	hud._on_grid_cell_hovered(aim)
	if not _check("frozen" in hud._current_preview.get("cellChanges", {}).get(Terrain.cell_key(aim), {}).get("tags", []),
			"the salt previews ice over the wet cell"):
		return false
	hud._on_grid_cell_chosen(aim, "")
	await _wait_projected_action(hud)
	var frozen: Dictionary = hud.state_snapshot()
	if not _check("frozen" in Terrain.cell_definition(frozen, aim).tags and not frozen.inventory.has("frost_salt"),
			"the salt creates ice and spends one item"):
		return false

	var oil_cell := Combat.INVALID_CELL
	var kai: Vector2i = frozen.units.protagonist.cell
	for cell: Vector2i in hud._action_target_cells(LAMP_OIL):
		if Terrain.action_distance(frozen, kai, cell) <= 3 and Terrain.has_line_of_sight(frozen, kai, cell):
			oil_cell = cell
			break
	if not _check(oil_cell != Combat.INVALID_CELL, "the live HUD offers a dry cell within ignition range"):
		return false
	hud._select_action(LAMP_OIL)
	hud._on_grid_cell_chosen(oil_cell, "")
	await _wait_projected_action(hud)
	var oiled: Dictionary = hud.state_snapshot()
	if not _check("oil" in Terrain.cell_definition(oiled, oil_cell).tags and not oiled.inventory.has("lamp_oil"),
			"oil appears unlit until a fire command"):
		return false
	if not _check_rendered_surface_patch(hud, false):
		return false
	if capture and DisplayServer.get_name() != "headless":
		await _capture("salt-and-oil")
	if Combat.current_unit_id(oiled) != "protagonist":
		hud._select_action("defend")
		await _wait_projected_action(hud)
		oiled = hud.state_snapshot()
	if not _check(Combat.current_unit_id(oiled) == "protagonist" and oil_cell in hud._action_target_cells("kindle"),
			"Kai can aim the common ignition command at oil"):
		return false
	hud._select_action("kindle")
	hud._on_grid_cell_hovered(oil_cell)
	if not _check("burning_oil" in hud._current_preview.get("cellChanges", {}).get(Terrain.cell_key(oil_cell), {}).get("tags", []),
			"ignition previews the change from oil to ground fire"):
		return false
	hud._on_grid_cell_chosen(oil_cell, "")
	await _wait_projected_action(hud)
	var fire: Dictionary = hud.state_snapshot()
	if not _check("burning_oil" in Terrain.cell_definition(fire, oil_cell).tags
			and not "oil" in Terrain.cell_definition(fire, oil_cell).tags,
			"ignition commits the burning surface"):
		return false
	if not _check_rendered_surface_patch(hud, true):
		return false
	if capture and DisplayServer.get_name() != "headless":
		await _capture("burning-oil")
	return true

func _check_thaw_and_discharge(hud: Node, aim: Vector2i, target: String, capture: bool) -> bool:
	for pass_turn in 3:
		if Combat.current_unit_id(hud.state_snapshot()) == "protagonist":
			break
		hud._select_action("defend")
		await _wait_projected_action(hud)
	var frozen: Dictionary = hud.state_snapshot()
	var linked := Combat.linked_surface_cells(frozen, aim)
	if not _check(Combat.current_unit_id(frozen) == "protagonist" and linked.size() > 1
			and frozen.units[target].cell in linked and aim not in hud._action_target_cells(CHARGE)
			and aim in hud._action_target_cells(HEAT),
			"ice blocks ground charge, and Kai can target the frozen patch with heat"):
		return false
	hud._select_action(HEAT)
	hud._on_grid_cell_hovered(aim)
	if not _check(hud._action_plan.footprint.size() == linked.size()
			and linked.all(func(cell: Vector2i) -> bool: return cell in hud._action_plan.footprint)
			and hud._ability_info_label.text.contains("Связанный лёд растает")
			and hud.state_snapshot() == frozen,
			"heat preview shows the entire thaw without mutating the battle"):
		return false
	if capture and DisplayServer.get_name() != "headless":
		await _capture("thaw-preview")
	hud._cancel_radial_targeting()
	if not _check(hud.state_snapshot() == frozen, "canceling heat preserves MP and all ice"):
		return false
	hud._select_action(HEAT)
	hud._on_grid_cell_chosen(aim, "")
	await _wait_projected_action(hud)
	var thawed: Dictionary = hud.state_snapshot()
	for cell in linked:
		var tags: Array = Terrain.cell_definition(thawed, cell).tags
		if not _check("wet" in tags and "frozen" not in tags, "every thawed cell turns back into wet ground"):
			return false
	var cost := int(Combat.action_definition("kindle").get("mpCost", 0))
	if not _check(thawed.units.protagonist.mp == frozen.units.protagonist.mp - cost
			and thawed.units[target].hp == frozen.units[target].hp
			and aim in hud._action_target_cells(CHARGE),
			"one surface cast spends MP, leaves the enemy intact and restores ground targeting for lightning"):
		return false
	var mesh := hud._external_3d_world.find_child("WorldSurfaceStates", true, false) as MeshInstance3D
	var puddle := false
	var ice := false
	if mesh != null:
		for index in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(index) as ShaderMaterial
			ice = ice or material.get_shader_parameter("frozen") == true
			puddle = puddle or (not material.get_shader_parameter("frozen")
				and not material.get_shader_parameter("fire") and material.get_shader_parameter("liquid_tint") == Vector3.ONE)
	if not _check(puddle and not ice, "shared renderer replaces the battle ice with liquid water"):
		return false
	if capture and DisplayServer.get_name() != "headless":
		await create_timer(1.65).timeout
		await _capture("thawed-puddle")
	hud._select_action(CHARGE)
	hud._on_grid_cell_hovered(aim)
	if not _check(hud._current_preview.get("damage", {}).has(target), "charge preview follows the restored puddle to the enemy"):
		return false
	hud._on_grid_cell_chosen(aim, "")
	await _wait_projected_action(hud)
	var discharged: Dictionary = hud.state_snapshot()
	return _check(discharged.units[target].hp < thawed.units[target].hp
		and not discharged.inventory.has("storm_charge"), "charge hits across the thawed pool and spends one item")


func _wait_projected_action(hud: Node) -> void:
	var deadline := Time.get_ticks_msec() + 10000
	while is_instance_valid(hud) and hud._action_presenting() and Time.get_ticks_msec() < deadline:
		await process_frame


func _check_rendered_surface_patch(hud: Node, burning: bool) -> bool:
	var world: Node3D = hud._external_3d_world
	var mesh := world.find_child("WorldSurfaceStates", true, false) as MeshInstance3D
	if not _check(mesh != null, "the shared combat renderer creates the surface mesh"):
		return false
	var bounds := mesh.global_transform * mesh.get_aabb()
	if not _check(bounds.position.y > float(hud._state.fieldGeometry.ground),
			"generated floor geometry stays below the surface overlay"):
		return false
	var ice := false
	var oil := false
	for index in mesh.mesh.get_surface_count():
		var material: ShaderMaterial = mesh.mesh.surface_get_material(index)
		ice = ice or material.get_shader_parameter("frozen") == true
		if burning:
			oil = oil or material.get_shader_parameter("fire") == true
		else:
			oil = oil or material.get_shader_parameter("liquid_tint") != Vector3.ONE
	return _check(ice and oil, "the overlay has ice and the expected oil material")

func _sample_routes(catalog: Dungeon) -> Dictionary:
	var tiers: Array[int] = []
	for recipe: RoomType in catalog.battle_room_types:
		tiers.append(recipe.difficulty)
	var side_count := catalog.side_room_types.size()
	var routes := {}
	var offers := {}
	for id: String in NewItems:
		var item := EmberItemCatalog.definition(id)
		if not ItemStore.validation_errors(item).is_empty():
			return {}
		if EmberItemVisuals.icon_image(item.iconId).get_used_rect().has_area() == false:
			return {}
	var sides := {}
	var normal_picks := {}
	var hard_picks := {}
	var pressure := 0
	var quiet := 0
	var quiet_branch := -1
	for seed_value in range(1, 1025):
		var draw := Layout.choose_room_types(seed_value, tiers, side_count)
		if draw != Layout.choose_room_types(seed_value, tiers, side_count):
			return {}
		var unique := {}
		for index: int in draw.battles:
			unique[index] = true
		if unique.size() != 4 or draw.battles.size() != 4 \
				or tiers[draw.battles[1]] != RoomType.Difficulty.STANDARD \
				or tiers[draw.battles[2]] != RoomType.Difficulty.HARD:
			return {}
		routes["%s/%d" % [draw.battles, draw.side]] = true
		sides[draw.side] = true
		var standard_loot := catalog.battle_room_types[draw.battles[1]].reward_for_seed(seed_value, Layout.STANDARD_SLOT)
		var hard_loot := catalog.battle_room_types[draw.battles[2]].reward_for_seed(seed_value, Layout.HARD_SLOT)
		var side_loot := catalog.side_room_types[draw.side].reward_for_seed(seed_value, Layout.STORAGE_SLOT)
		if standard_loot.size() != 2 or hard_loot.size() != 2 or not EmberEquipment.slot_for_item(EmberItemCatalog.definition(standard_loot[0])).is_empty() \
				or EmberEquipment.slot_for_item(EmberItemCatalog.definition(hard_loot[0])).is_empty():
			return {}
		for id in standard_loot + hard_loot + side_loot:
			offers[id] = true
		normal_picks[draw.battles[1]] = true
		hard_picks[draw.battles[2]] = true
		var plate: bool = catalog.side_room_types[draw.side].pressure_cache
		var gallery_last: bool = catalog.battle_room_types[draw.battles.back()].pool_size != Vector2i.ZERO
		if pressure == 0 and plate and gallery_last:
			pressure = seed_value
		if quiet == 0 and not plate:
			var names: Array[String] = []
			for index: int in draw.battles:
				names.append(catalog.battle_room_types[index].resource_path.get_file().get_basename())
			if "gallery" not in names:
				for pick in [1, 2]:
					var lineup := [names[0], names[pick], names[3]]
					if "beetle_pass" in lineup and "boar_hall" in lineup:
						quiet = seed_value
						quiet_branch = Layout.BRANCH_SLOTS[pick - 1]
						break
	for id: String in NewItems:
		if not offers.has(id):
			return {}
	if not _check(EmberItemCatalog.definition("meat_bun").hpRestore == 12
			and EmberItemCatalog.definition("almond_tofu").hpRestore == 6
			and EmberItemCatalog.definition("almond_tofu").mpRestore == 4,
			"original food IDs resolve to the revised effects"):
		return {}
	print("PASS catalog validation, icons and seeded availability for all ", NewItems.size(), " run items")
	var invalid_deck := Layout.choose_room_types(pressure, [RoomType.Difficulty.STANDARD], 1)
	if routes.size() < 30 or sides.size() != 2 or normal_picks.size() != 2 or hard_picks.size() != 3 \
			or pressure == 0 or quiet == 0 or not invalid_deck.battles.is_empty():
		return {}
	print("PASS ", routes.size(), " seeded lineup, order and side combinations across 1024 seeds")
	return {"pressure": pressure, "quiet": quiet, "quiet_branch": quiet_branch}

func _route_indices(dungeon: Node, branch: int) -> Array[int]:
	return [dungeon._fight_slots.find(1), dungeon._fight_slots.find(branch), dungeon._fight_slots.find(Layout.FINAL_SLOT)]

func _entries_match(dungeon: Node, active: Array) -> bool:
	for index in dungeon.hosts.size():
		var host: Node = dungeon.hosts[index]
		var entry := host.get_node_or_null("BattleEntry") as Area3D
		var enabled: bool = dungeon._fight_slots[index] in active
		if host.field_spawn_is_open() != enabled or entry != null:
			return false
	return true

func _place_for_field_contact(dungeon: Node, host: Node) -> void:
	var enemy := host.get_node("Member0") as EmberFieldEnemy
	var point := enemy.global_position + Vector3.LEFT * 0.75
	var space := enemy.get_world_3d().direct_space_state
	var eye := Vector3.UP * 0.55
	for direction in [Vector3.LEFT, Vector3.RIGHT, Vector3.BACK, Vector3.FORWARD]:
		point = enemy.global_position + direction * 0.75
		var ray := PhysicsRayQueryParameters3D.create(enemy.global_position + eye, point + eye, 1)
		if space.intersect_ray(ray).is_empty():
			break
	dungeon._player.global_position = Vector3(point.x, 0.12, point.z)
	dungeon._player.velocity = Vector3.ZERO
	dungeon._player.reset_physics_interpolation()
	dungeon._party_followers.reset_to_leader()

func _gallery_positions(host: Node) -> Dictionary:
	return {"Member0": host.to_global(Vector3(2.5, 0.02, 3.5)),
		"Member1": host.to_global(Vector3(5.5, 0.02, 3.5))}

func _start_gallery_attack(dungeon: Node, host: Node, positions: Dictionary) -> void:
	# Stage the same physical opening for the wet/dry rules comparison.
	var player := dungeon._player as EmberPlayer
	if player.controlled_hero_id != "protagonist":
		player.cycle_controlled_hero()
	var progress := root.get_node("EmberExploreProgress") as EmberExploreState
	if progress.party_member_view("protagonist").equipment.get("weapon") != null:
		progress.unequip_slot_for_member("protagonist", "weapon")
	for tick in 60:
		if positions.keys().all(func(name: String) -> bool: return host.get_node(name).field_ready_for_battle()):
			break
		await physics_frame
	for name: String in positions:
		var actor := host.get_node(name) as EmberFieldEnemy
		actor.global_position = positions[name]
		actor.velocity = Vector3.ZERO
		actor._facing = Vector3.FORWARD
		actor.set_patrol_route(PackedVector3Array([actor.global_position]))
		actor.reset_physics_interpolation()
	player.global_position = positions.Member0 + Vector3.LEFT * 1.58 + Vector3.UP * 0.1
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	dungeon._party_followers.reset_to_leader()
	var companion := dungeon._party_followers.combat_world_actors().get("mira") as Node3D
	if companion != null:
		companion.global_position = host.to_global(Vector3(1.5, 0.12, 3.5))
		companion.reset_physics_interpolation()
	var strike := InputEventMouseButton.new()
	strike.button_index = MOUSE_BUTTON_LEFT
	strike.position = Vector2(root.size) * 0.5
	strike.pressed = true
	Input.parse_input_event(strike)
	Input.flush_buffered_events()
	strike = strike.duplicate() as InputEventMouseButton
	strike.pressed = false
	Input.parse_input_event(strike)

func _opening_positions(state: Dictionary) -> Dictionary:
	var result := {}
	for id in state.units:
		var unit: Dictionary = state.units[id]
		result[id] = [unit.cell, unit.nextAt, unit.hp, unit.mp]
	return result

func _check_fork(dungeon: Node, capture := false) -> bool:
	var props := dungeon.get_node("Map/Props")
	var standard := props.get_node("BranchSign%d" % Layout.STANDARD_SLOT) as Label3D
	var hard := props.get_node("BranchSign%d" % Layout.HARD_SLOT) as Label3D
	for slot: int in Layout.BRANCH_SLOTS:
		var sign := standard if slot == Layout.STANDARD_SLOT else hard
		for item_id: String in dungeon._branch_reward(slot):
			var item := EmberItemCatalog.definition(item_id)
			if not _check(not item.is_empty() and str(item.nameRu) in sign.text, "fork names every offered item"):
				return false
	if not _check(_entries_match(dungeon, Layout.BRANCH_SLOTS)
			and dungeon.chosen_branch_slot == -1 and dungeon.get_node_or_null("Map/Regions/BranchReward") == null,
			"both branch entries active and signs reveal distinct rewards before picking"):
		return false
	if not capture or DisplayServer.get_name() == "headless":
		return true
	var point := (standard.global_position + hard.global_position) * 0.5 - Vector3.RIGHT * 2.0
	dungeon._player.global_position = Vector3(point.x, 0.12, point.z)
	dungeon._player.reset_physics_interpolation()
	var toast := dungeon.find_child("CombatRewardUpdate", true, false) as Control
	for frame in 360:
		await physics_frame
		if frame >= 20 and (toast == null or not toast.is_visible_in_tree()):
			break
	await _capture("fork-%d" % dungeon.run_seed)
	return true

func _check_branch_reward(dungeon: Node, branch: int) -> bool:
	var other := Layout.HARD_SLOT if branch == Layout.STANDARD_SLOT else Layout.STANDARD_SLOT
	var other_index: int = dungeon._fight_slots.find(other)
	var shut_gate := dungeon.get_node_or_null("Map/Props/SkippedBranchGate") as StaticBody3D
	var chest := dungeon.get_node_or_null("Map/Regions/BranchReward") as EmberRegion
	var expected: Array[String] = dungeon._branch_reward(branch)
	var player: EmberPlayer = dungeon._player
	var room: Dictionary = dungeon.plan.rooms[branch]
	if not _check(dungeon.chosen_branch_slot == branch and _entries_match(dungeon, [Layout.FINAL_SLOT])
			and shut_gate != null and is_instance_valid(dungeon.gates[other_index])
			and "Проход закрыт" in dungeon.get_node("Map/Props/BranchSign%d" % other).text
			and chest != null and chest.loot_ids == expected and chest.position == dungeon._point(room.reward),
			"one branch selected, other sealed, previewed chest placed before the final battle"):
		return false
	var before_gate: Vector3 = shut_gate.global_position - Vector3.RIGHT
	var before_exit: Vector3 = dungeon._point(room.gate) - Vector3.RIGHT
	if not _check(player.test_move(Transform3D(player.global_basis, before_gate + Vector3.UP * 0.08), Vector3.RIGHT * 2.0)
			and not player.test_move(Transform3D(player.global_basis, before_exit + Vector3.UP * 0.08), Vector3.RIGHT * 2.0),
			"skipped corridor blocks the player and chosen corridor is walkable"):
		return false
	var progress := root.get_node("EmberExploreProgress") as EmberExploreState
	var counts := {}
	for id in expected:
		counts[id] = int(progress.inventory.get(id, 0))
	player.global_position = chest.global_position - Vector3.BACK * 0.8
	player.global_position.y = 0.08
	player.reset_physics_interpolation()
	for frame in 4:
		await physics_frame
	Input.action_press("interact")
	await physics_frame
	await process_frame
	Input.action_release("interact")
	await physics_frame
	var reopened := chest.activate()
	for id in expected:
		if not _check(int(progress.inventory.get(id, 0)) == counts[id] + 1, "shared interaction grants " + id):
			return false
	return _check(reopened == "Сундук уже открыт", "shared chest grants the reward once")

func _matches_lake_sources(hosts: Array) -> bool:
	var lake := (load(LakePath) as PackedScene).instantiate()
	var shared := true
	for host: Node in hosts:
		var encounter_id: String = host.get("encounter_id")
		var path := "Map/Props/LakesideBoarZone/TrailBoar" if encounter_id == "workshop_lakeside_boar" \
			else "Map/Props/" + str(host.name)
		var original := lake.get_node_or_null(path)
		if original == null or original.get("encounter_id") != encounter_id or original.get_script() != host.get_script():
			shared = false
			break
		if encounter_id == "workshop_lakeside_boar":
			var boar := host.get_node_or_null("Member0") as EmberFieldEnemy
			shared = boar != null and boar.unit.unit_id == "shore_boar" and boar.unit.field_profile.visual_scene != null
		else:
			shared = original.scene_file_path == host.scene_file_path \
				and original.get("unit_visual_scenes") == host.get("unit_visual_scenes")
		if not shared:
			break
	lake.free()
	return shared

func _run_alternate_battles(dungeon: Node, branch: int, check_retry := false) -> bool:
	var ids: Array[String] = []
	var player: EmberPlayer = dungeon._player
	var route := _route_indices(dungeon, branch)
	var equipped: Dictionary
	for phase in route.size():
		if phase == 1 and not await _check_fork(dungeon):
			return false
		var index: int = route[phase]
		var host: Node = dungeon.hosts[index]
		_place_for_field_contact(dungeon, host)
		for frame in range(350):
			if host.battle != null and host.presentation_complete:
				break
			await physics_frame
		if not _check(host.battle != null and host.presentation_complete, "alternate encounter starts: " + str(host.last_error)):
			return false
		var hud: Node = host.battle.get_node("CombatHUDLayer/CombatHUD")
		if hud.deployment_snapshot().active:
			var confirm := hud.find_child("CombatDeploymentReadyStart", true, false) as Button
			if not _check(confirm != null and not confirm.disabled, "alternate field has a legal deployment"):
				return false
			confirm.pressed.emit()
		var encounter := host.encounter_definition() as EmberEncounterResource
		if encounter.passage_action != null and not _check_passage_projection(host, hud, encounter):
			return false
		var enemy_types := PackedStringArray()
		var units: Dictionary = hud.state_snapshot().units
		if phase == 2 and check_retry:
			var projected: Dictionary = units[equipped.heroId]
			if not _check(projected.equipment == equipped.equipment and projected.def == equipped.def
					and projected.moveRange == equipped.moveRange and projected.maxMp == equipped.maxMp,
					"actual final battle projects the equipment and its stats from the shared bag"):
				return false
		for id: String in units:
			var unit: Dictionary = units[id]
			if unit.team == "enemy":
				enemy_types.append(str(unit.get("templateId", id)))
		if not _check(hud._authored_encounter == encounter and enemy_types == encounter.enemy_unit_ids,
				"alternate encounter uses the shared enemy roster"):
			return false
		ids.append(host.encounter_id)
		if phase == 1 and check_retry:
			var initial: Dictionary = hud.state_snapshot()
			for unit: Dictionary in hud._state.units.values():
				if unit.team == "hero":
					unit.hp = 0
			hud._refresh()
			var retry := hud.find_child("CombatResultRetry", true, false) as Button
			if not _check(retry != null and retry.is_visible_in_tree(), "shared Retry on the hard branch"):
				return false
			retry.pressed.emit()
			var restarted: Dictionary = hud.state_snapshot()
			if not _check(restarted.units == initial.units and restarted.rngSeed == initial.rngSeed
					and dungeon.cleared_count == 1 and dungeon.chosen_branch_slot == -1
					and dungeon.get_node_or_null("Map/Regions/BranchReward") == null,
					"Retry repeats this encounter without resolving the fork or awarding its chest"):
				return false
		if host.encounter_id in ["lake_beetle_pass", "workshop_lakeside_boar"]:
			if not _check(encounter.charge_action != null, "original threat action available for " + host.encounter_id):
				return false
			await _capture(host.encounter_id)
		for unit: Dictionary in hud._state.units.values():
			if unit.team == "enemy":
				unit.hp = 0
		hud._refresh()
		for frame in range(240):
			if host.battle == null and dungeon._player.can_process() and dungeon.cleared_count == phase + 1 and not is_instance_valid(dungeon.gates[index]):
				break
			await physics_frame
		if not _check(host.battle == null and dungeon.cleared_count == phase + 1,
				"alternate battle returns to the dungeon"):
			return false
		if phase == 1 and not await _check_branch_reward(dungeon, branch):
			return false
		if phase == 1 and check_retry:
			equipped = _equip_branch_reward(dungeon, branch)
			if equipped.is_empty():
				return false
	var exit_area := dungeon.get_node("Map/Props/RunExit") as Area3D
	player.global_position = exit_area.global_position
	player.reset_physics_interpolation()
	for frame in range(16):
		await physics_frame
	return _check(exit_area.is_in_group("ember_interact") and dungeon.cleared_count == 3
			and (check_retry or ("lake_beetle_pass" in ids and "workshop_lakeside_boar" in ids)),
			"three chosen battles reach the shared exit; both alternate fields run on the other seed")

func _check_passage_projection(host: Node, hud: Node, encounter: EmberEncounterResource) -> bool:
	var context: Dictionary = hud.in_place_context
	var delta: Vector3 = (host.field_corner - context.transform.origin) / host.cell_size
	var offset := Vector2i(roundi(delta.x), roundi(delta.z))
	var projected: Array[Vector2i] = []
	for cell in encounter.passage_candidates:
		projected.append(cell + offset)
	var state: Dictionary = hud.state_snapshot()
	if not _check(not projected.is_empty() and state.passageRule.candidates == projected,
			"the beaver targets the same world passage cells after live deployment"):
		return false
	print("PASS live dam projects the passage and its physical cover; offset=", offset)
	return true

func _equip_branch_reward(dungeon: Node, branch: int) -> Dictionary:
	var id: String = dungeon._branch_reward(branch)[0]
	var item := EmberItemCatalog.definition(id)
	var slot := EmberEquipment.slot_for_item(item)
	var progress := root.get_node("EmberExploreProgress") as EmberExploreState
	var hero_id := progress.exploration_leader_id
	var before := progress.party_member_view(hero_id)
	var ui := dungeon._inventory_ui as EmberInventoryUi
	ui.open()
	if not _check(not slot.is_empty() and ui.select_item(id), "hard reward is available in the real bag"):
		return {}
	ui.confirm()
	ui.close()
	var after := progress.party_member_view(hero_id)
	if not _check(after.equipment.get(slot) == id and not progress.inventory.has(id)
			and (before.def != after.def or before.moveRange != after.moveRange or before.maxMp != after.maxMp),
			"shared bag equips the reward and applies a real stat change"):
		return {}
	return after

func _route_types(dungeon: Node) -> Array[String]:
	var names: Array[String] = []
	for slot: int in dungeon._fight_slots:
		names.append(dungeon.plan.rooms[slot].type)
	return names

func _gallery_index(dungeon: Node) -> int:
	for index in dungeon._fight_slots.size():
		var room: Dictionary = dungeon.plan.rooms[dungeon._fight_slots[index]]
		if room.pool.has_area():
			return index
	return -1

func _gallery_is_wet(dungeon: Node, index: int) -> bool:
	return dungeon.room_is_wet(dungeon.plan.rooms[dungeon._fight_slots[index]])

func _check_cache(dungeon: Node, player: EmberPlayer, progress: EmberExploreState, cache_path := NodePath("Map/Props/PressureCache")) -> bool:
	var tea_count := int(progress.inventory.get("qingxin_tea", 0))
	var cache: Node3D = dungeon.get_node(cache_path)
	var chest := cache.get_node("RunChest") as EmberRegion
	var plate := cache.get_node("WeightPlate") as Area3D
	var crate: RigidBody3D = cache.get_node("CacheCrate")
	var plate_surface := plate.get_node("Visual") as MeshInstance3D
	var plate_bounds := plate_surface.get_aabb()
	var space := plate.get_world_3d().direct_space_state
	for x in [plate_bounds.position.x, plate_bounds.end.x]:
		for z in [plate_bounds.position.z, plate_bounds.end.z]:
			var corner := plate_surface.to_global(Vector3(x, 0, z))
			var ray := PhysicsRayQueryParameters3D.create(corner + Vector3.UP * 0.2, corner - Vector3.UP * 0.3, 1)
			var hit := space.intersect_ray(ray)
			if not _check(not hit.is_empty() and absf(hit.position.y) < 0.01, "solid floor under each plate corner"):
				return false
	if not _check(cache.get("diagnostics").is_empty() and not chest.chest_is_accessible(), "warehouse starts locked: %s" % str(cache.get("diagnostics"))):
		return false
	chest.activate()
	var approach := cache.to_global(Vector3(0, 0.08, 2.25))
	var threshold := cache.to_global(Vector3(0, 0.08, 0.68))
	var move_to_cache := threshold - approach
	var from := Transform3D(player.global_basis, approach)
	if not _check(player.test_move(from, move_to_cache), "closed grate blocks the physical approach"):
		return false
	if not _check(int(progress.inventory.get("qingxin_tea", 0)) == tea_count, "locked chest withholds reward"):
		return false
	var inside := plate.global_position
	player.global_position = Vector3(inside.x, 0.05, inside.z)
	player.reset_physics_interpolation()
	for step in 40:
		await physics_frame
	if not _check(not chest.chest_is_accessible(), "walking onto the plate does not open it"):
		return false
	var forward := -cache.global_basis.z
	player.global_position = crate.global_position - forward * 0.7
	player.global_position.y = 0.05
	player.reset_physics_interpolation()
	for step in 5:
		await physics_frame
	var handle := crate.get_node("Pickup") as EmberInteract
	if not _check(player.activate_interact(handle), "use shared pickup action on the crate"):
		return false
	for step in range(210):
		if crate.is_carried() and str(crate.get("crate_action")).is_empty():
			break
		await physics_frame
	if not _check(crate.is_carried() and str(crate.get("crate_action")).is_empty(), "ordinary pickup finishes its lift animation"):
		return false
	player.global_position = inside - forward * 0.65
	player.global_position.y = 0.06
	player.reset_physics_interpolation()
	player.set("_interaction_forward", forward)
	if not _check(player.activate_interact(handle), "place the crate by the plate"):
		return false
	for step in range(240):
		if chest.chest_is_accessible() and cache.get("openness") > 0.98:
			break
		await physics_frame
	if not _check(not crate.is_carried() and chest.chest_is_accessible()
			and cache.get("openness") > 0.98, "real crate weight opens the physical grate: crate=%s plate=%s openness=%s carried=%s action=%s hint=%s" % [crate.global_position, plate.global_position, cache.get("openness"), crate.is_carried(), crate.get("crate_action"), player.get("_action_message")]):
		return false
	var crate_on_surface := plate_surface.to_local(crate.global_position)
	crate_on_surface.y = 0.0
	if not _check(plate_bounds.has_point(crate_on_surface), "the crate lands on the visible part of the plate"):
		return false
	if not _check(not player.test_move(from, move_to_cache), "open grate and the plate's crate leave a walkable passage"):
		return false
	await _capture("warehouse")
	player.global_position = threshold
	player.reset_physics_interpolation()
	chest.activate()
	chest.activate()
	return _check(int(progress.inventory.get("qingxin_tea", 0)) == tea_count + 1, "one chest reward after opening the grate")

func _check_plans(specs: Array[Dictionary]) -> bool:
	var forms := {}
	var loops := {}
	for seed_value in range(1, 81):
		var plan := Layout.generate(seed_value, specs)
		if plan != Layout.generate(seed_value, specs):
			return false
		forms[[plan.rooms[1].size, plan.rooms[1].shape, plan.rooms[1].gate - plan.rooms[1].center]] = true
		loops[plan.loop] = true
		var origin: Vector2i = plan.rooms[0].center
		var finish: Vector2i = plan.rooms[Layout.FINAL_SLOT].center
		var normal: Dictionary = plan.rooms[Layout.STANDARD_SLOT]
		var hard: Dictionary = plan.rooms[Layout.HARD_SLOT]
		var sealed := _gate_cells(normal.gate) + _gate_cells(hard.gate)
		if _reachable(plan.floor, origin).size() != plan.floor.size() \
				or _reachable(plan.floor, origin, sealed).has(finish):
			print("Invalid choice geometry for seed ", seed_value)
			return false
		for pair in [[normal, hard], [hard, normal]]:
			var chosen: Dictionary = pair[0]
			var skipped: Dictionary = pair[1]
			var blocked := _gate_cells(skipped.gate) + _gate_cells(skipped.approach_gate)
			var reachable := _reachable(plan.floor, origin, blocked)
			if not reachable.has(finish) or not reachable.has(chosen.reward) or reachable.has(skipped.center):
				print("Invalid branch sealing for seed ", seed_value)
				return false
	print("PASS 80 repeatable connected plans with no bypass around closed lanes; distinct guard variations=", forms.size())
	return forms.size() >= 8 and loops.size() == 2

func _gate_cells(cell: Vector2i) -> Array[Vector2i]:
	return [cell + Vector2i.UP, cell, cell + Vector2i.DOWN]

func _reachable(floor_cells: Dictionary, origin: Vector2i, blocked: Array[Vector2i] = []) -> Dictionary:
	var visited := {origin: true}
	var pending: Array[Vector2i] = [origin]
	var head := 0
	while head < pending.size():
		var from := pending[head]
		head += 1
		for offset in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var adjacent: Vector2i = from + offset
			if floor_cells.has(adjacent) and not visited.has(adjacent) and adjacent not in blocked:
				pending.append(adjacent)
				visited[adjacent] = true
	return visited

func _wet_cells(state: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(state.grid.height):
		for x in range(state.grid.width):
			var cell := Vector2i(x, y)
			if "wet" in state.grid.cells[EmberCombatTerrain.cell_key(cell)].tags:
				cells.append(cell)
	return cells

func _spark_differs(dry: Dictionary, wet: Dictionary) -> bool:
	const Rules := preload("res://scripts/prototypes/ember_combat_effect_rules.gd")
	var cells := _wet_cells(wet)
	for first in cells:
		for second in cells:
			if first != second:
				var a := {"cell": first, "statuses": {}}
				var b := {"cell": second, "statuses": {}}
				if Rules.shares_conduction_area(wet, a, b) and not Rules.shares_conduction_area(dry, a, b):
					return true
	return false

func _counts_enemies(state: Dictionary) -> int:
	var count := 0
	for unit: Dictionary in state.units.values():
		if unit.team == "enemy":
			count += 1
	return count

func _escape() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ESCAPE
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	await process_frame
	var released := key.duplicate() as InputEventKey
	released.pressed = false
	Input.parse_input_event(released)
	Input.flush_buffered_events()

func _capture(label: String) -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_directory.path_join(label + ".png"))

func _check(ok: bool, message: String) -> bool:
	if not ok:
		printerr("FAIL dungeon integration: ", message)
		quit(1)
	return ok
