extends "res://scripts/ember_explore_scene.gd"

const Layout := preload("res://scenes/ember_dungeon/dungeon_layout.gd")
const Floor := preload("res://scenes/ember_dungeon/dungeon_floor.gd")
const Dressing := preload("res://scenes/ember_dungeon/dungeon_dressing.gd")
const Expedition := preload("res://scenes/ember_dungeon/dungeon_expedition_rules.gd")
const FieldLayout := preload("res://scenes/ember_dungeon/dungeon_field_layout.gd")
const FieldEncounter := preload("res://scripts/ember_field_encounter.gd")
const FieldEnemy := preload("res://prefabs/combat_fields/field_enemy.tscn")
const SurfaceGrid := preload("res://scripts/prototypes/ember_combat_surface_grid.gd")
const RoomType := preload("res://scenes/ember_dungeon/dungeon_room_type.gd")
const PressureCache := preload("res://scenes/ember_dungeon/dungeon_pressure_cache.gd")
const CombatResult := preload("res://scripts/prototypes/ember_combat_result.gd")
const RunSlot := preload("res://scenes/ember_dungeon/dungeon_run_slot.gd")
const Cartography := preload("res://scenes/ember_dungeon/dungeon_cartography.gd")
const AtlasView := preload("res://scenes/ember_dungeon/dungeon_atlas_view.gd")
const StoryArt := preload("res://scripts/ember_storybook_ui.gd")

class RunExitRegion extends EmberRegion:
	var show_summary: Callable
	var unlocked := false
	var caption := "F — открыть итоги забега"

	func refresh_runtime_binding() -> void:
		if unlocked:
			add_to_group("ember_interact")
		else:
			remove_from_group("ember_interact")

	func prompt() -> String:
		return caption

	func activate() -> String:
		if is_in_group("ember_interact"):
			show_summary.call()
		return ""

enum GalleryMode { SEEDED, DRY, WET }
const MIN_SEED := 1
const MAX_SEED := 2147483647
const ROOM_LABELS := ["Вход", "", "Развилка", "", "", "Выход", "", ""]
const BRANCH_LABELS := {Layout.STANDARD_SLOT: "Обычный бой", Layout.HARD_SLOT: "Сложный бой"}
const BRANCH_COLORS := {Layout.STANDARD_SLOT: Color("#62bab1"), Layout.HARD_SLOT: Color("#e79965")}

@export var battle_room_types: Array[RoomType] = []
@export var side_room_types: Array[RoomType] = []
@export_range(1, 12) var expedition_floors := 3
@export var expedition_final_room: RoomType
@export var expedition_route_budget := PackedInt32Array([22, 24, 28])
@export var expedition_risk_budget := PackedInt32Array([27, 31, 35])

@export_group("Награда развилки по умолчанию")
@export var standard_branch_reward: Array[String] = ["meat_bun"]
@export var hard_branch_reward: Array[String] = ["meat_bun", "qingxin_tea"]

static var next_seed := 0
static var next_gallery_mode: int = GalleryMode.SEEDED
static var next_expedition := true

var run_seed := 1
var plan: Dictionary
var hosts: Array[FieldEncounter] = []
var room_specs: Array[Dictionary] = []
var gallery_mode: int = GalleryMode.SEEDED
var expedition := false
var floor_number := 1
var floor_count := 1
var _floor_records: Array[Dictionary] = []
var _floor_geometry := ""
var _descent_confirmation: ConfirmationDialog
var _rest_confirmation: ConfirmationDialog
var _rest_point: RunExitRegion
var _rest_beacon: Label3D
var floor_timing := {}
var _defeated_rooms := {}
var _discovered_rooms := {}
var _current_room := -1
var _location_sample_time := 0.0
var _atlas := Cartography.new()
var _saved_survey: Array = []
var _minimap: PanelContainer
var _exit_gate: StaticBody3D
var _opened_secrets := {}
var _secret_cells: Dictionary[Vector2i, String] = {}
var _secret_meshes: Dictionary[String, Array] = {}
var _room_markers: Array[Label3D] = []
var _room_labels := ROOM_LABELS.duplicate()
var _room_types: Array[RoomType] = []
var _encounters: Array[EmberEncounterResource] = []
var _fight_slots: Array[int] = []
var _setup_error := ""
var gates: Array[StaticBody3D] = []
var cleared_count := 0
var chosen_branch_slot := -1
var completed := false
var _victories: Array[Dictionary] = []
var _completion_build := ""
var _chest_loot: Array[Dictionary] = []
var _run_exit: RunExitRegion
var _exit_label: Label3D
var _exit_marker: MeshInstance3D
var _run_summary: ConfirmationDialog
var _summary_details: RichTextLabel
var _leaving := false
var _prepared := false
var _resume_run := {}
var _run_cards := {}
var _run_structure := ""
var _checkpoint_pending := false
var _checkpoint_warning := ""
var _restart_confirmation: ConfirmationDialog
const HudTrial := preload("res://scripts/prototypes/ember_combat_hud_trial.gd")
var _test_hud_variant := -1
var _test_control_skills := false
var _control_trial_toggle: CheckButton
var _training_toggle: CheckButton
var _training_library: Button

const CONTROL_TRIAL_ACTIONS := {"mira": ["trial_lullaby"], "orik": ["trial_stagger"],
	"sena": ["trial_paralyze", "trial_confuse"], "protagonist": ["trial_frenzy"]}
var _run_controls: VBoxContainer
var _tempo_kit_buttons := {}
var _status: Label
var _run_plate: PanelContainer
var _seed_input: LineEdit
var _gallery_picker: OptionButton
var _floor_material: StandardMaterial3D
var _wall_material: StandardMaterial3D
var _dressing: Dressing
var _gate_material: StandardMaterial3D
var _mark_material: StandardMaterial3D
var _restarting := false
var _descent_view := {}

func _enter_tree() -> void:
	var progress := _progress()
	EmberMapTransition.enable_test_mode(progress)
	if not _prepared:
		prepare_dungeon(progress, 0, {}, next_expedition)
	if _resume_run.is_empty():
		var selected := progress.active_hero_ids.duplicate()
		var slots := progress.party_slot_order.duplicate()
		var strategy := progress.battle_strategy.duplicate()
		if not progress.reset_new_game():
			_setup_error = "Не удалось создать группу из записи «Старт игры»."
		elif not progress.set_party_slots(slots, selected, false):
			_setup_error = "Не удалось применить выбранный состав отряда."
		else:
			progress.set_battle_strategy(strategy)
			if expedition:
				progress.set_training_trial(true, false, true)
	else:
		starting_controlled_hero = ""
		progress.restore_enabled = true
		progress.restore_location_snapshot(_resume_run.explore, _resume_run.leader, _resume_run.followMode, true)
	_floor_material = _material(Color("#464b58"))
	_wall_material = _material(Color("#646475"))
	_gate_material = _material(Color("#bc7761"))
	_mark_material = _material(Color("#3b8d8e"))
	var started := Time.get_ticks_usec()
	if expedition and "--dungeon-graybox" not in OS.get_cmdline_user_args():
		_dressing = Dressing.new(floor_number, floor_count)
		_floor_material = _dressing.floor_material
		_wall_material = _dressing.wall_material
		_gate_material = _dressing.gate_material
		_mark_material = _dressing.inlay_material
		_dressing.light($Lighting/WorldEnvironment, $Lighting/Sun)
	_build_floor_and_walls()
	_install_rooms()
	if _dressing != null:
		_dressing.build($Map/Props, $Map/Geometry/Walls, plan, run_seed, floor_number, _opened_secrets)
		_dressing.stations($Map/Props)
	floor_timing["sceneBuildUs"] = Time.get_ticks_usec() - started
	if not _resume_run.is_empty():
		_restore_run_route()

func _ready() -> void:
	super._ready()
	var continuing := not _resume_run.is_empty()
	if continuing:
		_restore_run_poses(_resume_run.heroPoses)
		_progress().restore_enabled = false
		_resume_run.clear()
	_player.camera_rig.restore_exploration_view(_descent_view)
	_descent_view.clear()
	_atlas.bind_plan(plan, _discovered_rooms, _opened_secrets, _saved_survey)
	_saved_survey = []
	_install_cartography()
	_install_controls()
	_sample_expedition_room(true)
	_install_summary()
	if is_instance_valid(_journey):
		$CanvasLayer.move_child(_journey, -1)
	_progress().chest_rewards_granted.connect(_on_chest_rewards)
	_progress().test_autosave_requested.connect(_queue_run_checkpoint)
	_interaction_ui.script_finished.connect(_queue_run_checkpoint)
	_interaction_ui.combat_reward_granted.connect(func(item: Dictionary) -> void:
		_chest_loot = CombatResult.merge_rewards(_chest_loot, [item]))
	if not continuing or expedition:
		_queue_run_checkpoint()
	floor_timing["readyAtUs"] = Time.get_ticks_usec()
	print("Dungeon playtest: seed=%d layout=v%d loop=%s rooms=%s" % [run_seed, Floor.REVISION if expedition else Layout.REVISION, plan.loop, _room_labels])


func prepare_dungeon(
	progress: EmberExploreState, requested_seed: int, saved: Dictionary = {}, requested_expedition := false,
	requested_floor := 1, requested_count := 0, requested_gallery := -1,
) -> String:
	var started := Time.get_ticks_usec()
	if not saved.is_empty():
		var error := RunSlot.error_for(saved, progress)
		if not error.is_empty():
			return error
	run_seed = int(saved.seed) if not saved.is_empty() else requested_seed if requested_seed > 0 else _choose_seed()
	gallery_mode = int(saved.galleryMode) if not saved.is_empty() else (requested_gallery if requested_gallery >= 0 else next_gallery_mode)
	next_gallery_mode = GalleryMode.SEEDED
	expedition = saved.get("version") == RunSlot.EXPEDITION_VERSION if not saved.is_empty() else requested_expedition
	next_expedition = true
	if expedition:
		floor_number = int(saved.get("floor", requested_floor))
		floor_count = int(saved.get("floorCount", requested_count if requested_count > 0 else expedition_floors))
		if saved.is_empty():
			_prepare_expedition()
		else:
			_floor_records.assign(saved.floors)
			_restore_expedition_floor(_floor_records.back())
	else:
		_prepare_rooms()
		plan = Layout.generate(run_seed, room_specs)
	if _setup_error.is_empty() and not plan.is_empty():
		_run_cards = _selected_cards() if not expedition or saved.is_empty() else _run_cards
		if expedition:
			if _floor_geometry.is_empty():
				_floor_geometry = Marshalls.variant_to_base64(plan)
		else:
			_run_structure = var_to_bytes(plan).hex_encode().sha256_text()
	_prepared = true
	floor_timing["prepareUs"] = Time.get_ticks_usec() - started
	var reason := _setup_error
	if not expedition and not saved.is_empty() and reason.is_empty():
		if not RunSlot.cards_match(saved.cards, _run_cards) or _run_structure != saved.structure:
			reason = "Карточки встреч или планировка изменились. Старую карту нельзя восстановить точно."
		elif not RunSlot.valid_cartography(saved.get("cartography", {}), plan):
			reason = "Не удалось восстановить карту забега."
		else:
			for victory: Dictionary in saved.victories:
				var index := _fight_slots.find(int(victory.slot))
				if index < 0 or victory.encounterId != hosts[index].encounter_id:
					reason = "Состав сохранённых встреч не соответствует карте."
					break
			var cartography: Dictionary = saved.get("cartography", {})
			_saved_survey = cartography.get("survey", [])
			for slot in cartography.get("discovered", []):
				_discovered_rooms[int(slot)] = true
	if not reason.is_empty() and not is_inside_tree():
		for host in hosts:
			host.free()
		hosts.clear()
		return reason
	_resume_run = saved.duplicate(true)
	return reason


func _selected_cards() -> Dictionary:
	var selections := {}
	for slot in _room_types.size():
		var recipe := _room_types[slot]
		if recipe == null:
			continue
		var rewards := _expedition_loot(slot) if expedition else (_branch_reward(slot) if slot in Layout.BRANCH_SLOTS else recipe.reward_for_seed(run_seed, slot))
		var row := {"room": recipe.resource_path, "pressureCache": recipe.pressure_cache, "rewards": Array(rewards)}
		var index := _fight_slots.find(slot)
		if index >= 0:
			var encounter := _encounters[index]
			var path := hosts[index].scene_file_path
			row["encounter"] = encounter.encounter_id
			row["encounterCard"] = encounter.resource_path
			row["signature"] = encounter.content_signature().sha256_text()
			row["fieldTemplate"] = path
			row["fieldSignature"] = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
			if expedition:
				row["battleSeed"] = Floor.seed_for(run_seed, floor_number, "combat", slot)
				row["fieldSeed"] = Floor.seed_for(run_seed, floor_number, "field", slot)
		selections[str(slot)] = row
	return selections


func _restore_run_route() -> void:
	_victories.assign(_resume_run.victories)
	_completion_build = str(_resume_run.get("completionBuild", ""))
	_chest_loot.assign(_resume_run.chestLoot)
	completed = _resume_run.completed
	if expedition:
		for victory in _victories:
			if int(victory.floor) == floor_number:
				var slot := int(victory.slot)
				_defeated_rooms[slot] = true
				hosts[_fight_slots.find(slot)].field_enabled = false
				_install_expedition_reward(slot)
				cleared_count += 1
		if _exit_ready():
			_unlock_run_exit()
		return
	for victory in _victories:
		_open_stage(_fight_slots.find(int(victory.slot)))


func _hero_actors() -> Dictionary:
	var actors: Dictionary = _party_followers.combat_world_actors() if is_instance_valid(_party_followers) else {}
	actors[_player.controlled_hero_id] = _player
	return actors


func _capture_run_poses() -> Dictionary:
	var poses := {}
	var actors := _hero_actors()
	for id in actors:
		var actor: Node3D = actors[id]
		var at := actor.global_position
		poses[id] = {"position": [at.x, at.y, at.z], "yaw": actor.global_rotation.y}
	return poses


func _restore_run_poses(poses: Dictionary) -> void:
	var actors := _hero_actors()
	for id in poses:
		var actor := actors.get(id) as Node3D
		if not is_instance_valid(actor):
			continue
		var point: Array = poses[id].position
		var at := Vector3(point[0], point[1], point[2])
		var cell := Vector2i(floori(at.x), floori(at.z))
		var secret := _secret_cells.get(cell, "") as String
		if not secret.is_empty() and not _opened_secrets.has(secret):
			for passage: Dictionary in plan.passages:
				if plan.rooms[passage.edge.y].id == secret:
					cell = Floor.secret_entry(plan, passage) - Vector2i(passage.axis)
					at = _point(cell, at.y)
					break
		if plan.floor.has(cell):
			actor.global_position = _map.safe_spawn_world(at)
			actor.global_rotation.y = float(poses[id].yaw)
			actor.reset_physics_interpolation()


func _queue_run_checkpoint() -> void:
	if _checkpoint_pending or not is_inside_tree():
		return
	_checkpoint_pending = true
	_flush_run_checkpoint.call_deferred()


func _flush_run_checkpoint() -> void:
	_checkpoint_pending = false
	if _can_checkpoint():
		save_run_checkpoint()


func _can_checkpoint() -> bool:
	if not is_inside_tree() or get_tree().current_scene != self or _restarting or _leaving or not _setup_error.is_empty():
		return false
	if not is_instance_valid(_player) or _progress().combat_party_locked or not EmberMapTransition.has_dungeon_return(get_tree()):
		return false
	if is_instance_valid(_interaction_ui) and _interaction_ui.has_active_script():
		return false
	return not hosts.any(func(host: FieldEncounter) -> bool: return is_instance_valid(host.battle))


func save_run_checkpoint() -> bool:
	if not _can_checkpoint():
		return false
	var progress := _progress()
	var data := {
		"kind": RunSlot.KIND, "seed": run_seed, "galleryMode": gallery_mode,
		"explore": progress.capture_save(), "origin": EmberMapTransition.dungeon_origin(get_tree()),
		"leader": progress.exploration_leader_id, "followMode": progress.party_follow_mode,
		"heroPoses": _capture_run_poses(), "victories": _victories, "chestLoot": _chest_loot, "completed": completed,
	}
	if completed and not _completion_build.is_empty():
		data["completionBuild"] = _completion_build
	_sample_expedition_room()
	if expedition:
		data.merge({"version": RunSlot.EXPEDITION_VERSION, "layoutRevision": Floor.REVISION,
			"floor": floor_number, "floorCount": floor_count, "floors": _capture_floor_records()})
	else:
		data.merge({"version": RunSlot.VERSION, "layoutRevision": Layout.REVISION,
			"cards": _run_cards, "structure": _run_structure,
			"cartography": {"discovered": _discovered_rooms.keys(), "survey": _atlas.records()}})
	var ok := progress.write_dungeon_run(RunSlot.seal(data), RunSlot.error_for.bind(progress))
	_checkpoint_warning = "" if ok else "Не удалось записать забег. Предыдущая запись сохранена."
	_update_status()
	return ok


func save_run_and_leave(destination := "") -> Error:
	if not save_run_checkpoint():
		return ERR_CANT_CREATE
	return EmberMapTransition.return_from_dungeon(get_tree(), _progress(), destination)


func discard_run_and_leave() -> Error:
	var progress := _progress()
	if not _can_checkpoint() or not progress.archive_dungeon_run():
		return ERR_CANT_CREATE
	return EmberMapTransition.return_from_dungeon(get_tree(), progress)


func _capture_floor_records() -> Array[Dictionary]:
	var records := _floor_records.duplicate()
	records.resize(floor_number)
	records[floor_number - 1] = {
		"geometry": _floor_geometry, "cards": _run_cards, "room": _current_room,
		"discovered": _discovered_rooms.keys(), "secrets": _opened_secrets.keys(), "survey": _atlas.records(),
	}
	return records


func _prepare_rooms() -> void:
	var battle_types := battle_room_types.filter(func(recipe: RoomType) -> bool: return recipe != null)
	var side_types := side_room_types.filter(func(recipe: RoomType) -> bool: return recipe != null)
	var tiers: Array[int] = []
	for recipe: RoomType in battle_types:
		tiers.append(recipe.difficulty)
	var draw := Layout.choose_room_types(run_seed, tiers, side_types.size())
	_room_types.resize(ROOM_LABELS.size())
	if draw.battles.is_empty():
		_setup_error = "Нужны четыре типа боевых комнат, включая обычный и сложный."
	for index in draw.battles.size():
		_room_types[Layout.FIGHT_ROOMS[index]] = battle_types[draw.battles[index]]
	if draw.side >= 0:
		_room_types[Layout.STORAGE_SLOT] = side_types[draw.side]
	for slot in _room_types.size():
		var recipe := _room_types[slot]
		if recipe == null:
			if slot == Layout.STORAGE_SLOT and _setup_error.is_empty():
				_setup_error = "Назначьте карточку боковой комнаты."
			room_specs.append(Layout.DEFAULT_SPEC)
			continue
		_room_labels[slot] = recipe.title
		var field_size := Vector2i.ZERO
		var field_span := Vector2i.ZERO
		if slot in Layout.FIGHT_ROOMS:
			var host := _instantiate_encounter(recipe, slot)
			if host != null:
				var field := _encounters.back().battlefield as EmberBattlefieldResource
				field_size = Vector2i(field.width, field.height)
				field_span = Vector2i((Vector2(field_size) * host.cell_size).ceil())
		var spec := recipe.constraints(field_size, field_span)
		spec["type"] = recipe.resource_path
		room_specs.append(spec)


func _prepare_expedition() -> void:
	var catalog := battle_room_types.filter(func(recipe: RoomType) -> bool: return recipe != null)
	var sides := side_room_types.filter(func(recipe: RoomType) -> bool: return recipe != null)
	var normal := catalog.filter(func(recipe: RoomType) -> bool: return recipe.difficulty == RoomType.Difficulty.STANDARD)
	var hard := catalog.filter(func(recipe: RoomType) -> bool: return recipe.difficulty == RoomType.Difficulty.HARD)
	if normal.is_empty() or hard.is_empty() or sides.is_empty():
		_setup_error = "Для этажного маршрута нужны обычные, сложные и боковые карточки."
		return
	for attempt in range(Floor.MAX_ATTEMPTS + 1):
		var started := Time.get_ticks_usec()
		var graph := Floor.topology(run_seed, floor_number, attempt, attempt == Floor.MAX_ATTEMPTS)
		floor_timing["graphUs"] = int(floor_timing.get("graphUs", 0)) + Time.get_ticks_usec() - started
		if graph.is_empty():
			continue
		for host in hosts:
			host.free()
		hosts.clear()
		_encounters.clear()
		_fight_slots.clear()
		room_specs.clear()
		_room_types.clear()
		_room_labels.clear()
		var used: Array[RoomType] = []
		var stage := Expedition.tier(floor_number, floor_count)
		for slot in graph.roles.size():
			var role: String = graph.roles[slot]
			var recipe: RoomType
			var title := _role_title(role)
			var field_size := Vector2i.ZERO
			var span := Vector2i.ZERO
			var selector := Floor.seed_for(run_seed, floor_number, "recipe", slot)
			if role in ["battle", "hard"]:
				var phase: int = graph.required.find(slot)
				if phase == graph.required.size() - 1 and floor_number == floor_count and expedition_final_room != null:
					recipe = expedition_final_room
				else:
					var advanced := role == "hard" or (phase >= 0 and stage > 0 and (phase == 1 or stage == 2))
					var candidates := hard if advanced else normal
					var budget := _budget_for(expedition_risk_budget if role == "hard" else expedition_route_budget, stage)
					if stage == 0 and phase == 0:
						budget = maxi(1, budget - 6)
					recipe = _pick_threat_room(candidates, used, budget, selector)
				used.append(recipe)
				title = recipe.title
			elif role in ["puzzle", "cache", "loot", "secret"]:
				var choices := sides.filter(func(card: RoomType) -> bool: return card.pressure_cache == (role == "puzzle"))
				if choices.is_empty():
					choices = sides
				recipe = choices[selector % choices.size()]
			_room_types.append(recipe)
			_room_labels.append(title)
			if role in ["battle", "hard"]:
				var host := _instantiate_encounter(recipe, slot)
				if host == null:
					return
				var field: EmberBattlefieldResource = _encounters.back().battlefield
				field_size = Vector2i(field.width, field.height)
				span = Vector2i((Vector2(field_size) * host.cell_size).ceil())
			var spec := recipe.constraints(field_size, span) if recipe != null else Layout.DEFAULT_SPEC.duplicate()
			spec["type"] = recipe.resource_path if recipe != null else role
			room_specs.append(spec)
		started = Time.get_ticks_usec()
		plan = Floor.spatial(run_seed, floor_number, graph, room_specs)
		floor_timing["spatialUs"] = int(floor_timing.get("spatialUs", 0)) + Time.get_ticks_usec() - started
		if not plan.is_empty():
			return
	_setup_error = "Не удалось построить проходимый этаж для этого сида."


func _budget_for(values: PackedInt32Array, stage: int) -> int:
	return values[mini(stage, values.size() - 1)] if not values.is_empty() else 24


func _pick_threat_room(candidates: Array, used: Array[RoomType], budget: int, selector: int) -> RoomType:
	var eligible: Array[RoomType] = []
	var repeatable: Array[RoomType] = []
	var least: RoomType
	var least_cost := 2147483647
	for recipe: RoomType in candidates:
		var cost := 0
		for encounter: EmberEncounterResource in recipe.encounters:
			if encounter != null and encounter.battlefield != null:
				cost = maxi(cost, Expedition.score(encounter, recipe))
		if cost < least_cost:
			least_cost = cost
			least = recipe
		if cost <= budget:
			repeatable.append(recipe)
			if recipe not in used:
				eligible.append(recipe)
	if eligible.is_empty():
		eligible = repeatable
	return least if eligible.is_empty() else eligible[selector % eligible.size()]


func _restore_expedition_floor(record: Dictionary) -> void:
	plan = RunSlot.unpack_floor(record)
	_floor_geometry = record.geometry
	_run_cards = record.cards.duplicate(true)
	_room_labels.clear()
	for slot in plan.rooms.size():
		var room: Dictionary = plan.rooms[slot]
		var card: Dictionary = _run_cards.get(str(slot), {})
		var recipe := load(str(card.room)) as RoomType if card.has("room") and ResourceLoader.exists(str(card.room)) else null
		if not card.is_empty() and (recipe == null or recipe.pressure_cache != card.pressureCache):
			_setup_error = "Карточка сохранённой комнаты изменилась."
			return
		_room_types.append(recipe)
		_room_labels.append(recipe.title if room.role in ["battle", "hard"] else _role_title(room.role))
		if room.role in ["battle", "hard"]:
			var host := _instantiate_encounter(recipe, slot, card)
			if host == null:
				return
			var encounter := _encounters.back() as EmberEncounterResource
			var restored := card.merged({"signature": encounter.content_signature().sha256_text(),
				"fieldSignature": FileAccess.get_sha256(host.scene_file_path) if FileAccess.file_exists(host.scene_file_path) else ""}, true)
			if encounter.encounter_id != card.encounter or not RunSlot.cards_match({str(slot): card}, {str(slot): restored}):
				_setup_error = "Карточка сохранённой встречи изменилась."
				return
	for slot: Variant in record.discovered:
		_discovered_rooms[int(slot)] = true
	for id: String in record.secrets:
		_opened_secrets[id] = true
	_current_room = int(record.room)
	_saved_survey = record.get("survey", [])


func _role_title(role: String) -> String:
	var title: String = {"entry": "Вход", "exit": "Выход", "rest": "Тихая ниша", "loot": "Сокровищница",
		"puzzle": "Механизм тайника", "cache": "Припасы", "secret": "Скрытый тайник"}.get(role, "")
	return title


func _instantiate_encounter(recipe: RoomType, slot: int, saved: Dictionary = {}) -> FieldEncounter:
	var scenes: Array[PackedScene] = recipe.encounter_scenes.filter(func(scene: PackedScene) -> bool: return scene != null)
	var cards: Array[EmberEncounterResource] = recipe.encounters.filter(
		func(card: EmberEncounterResource) -> bool: return card != null
	)
	var pick := Floor.seed_for(run_seed, floor_number, "encounter", slot) if expedition else ("%d/%d" % [run_seed, slot]).hash()
	var encounter: EmberEncounterResource = cards[pick % cards.size()] if not cards.is_empty() else null
	if not saved.is_empty():
		encounter = load(str(saved.encounterCard)) as EmberEncounterResource if ResourceLoader.exists(str(saved.encounterCard)) else null
		scenes.clear()
		var template_path: String = saved.fieldTemplate
		if not template_path.is_empty() and ResourceLoader.exists(template_path, "PackedScene"):
			scenes.append(load(template_path) as PackedScene)
		if encounter == null or (not template_path.is_empty() and scenes.is_empty()):
			_setup_error = "Ресурсы сохранённой встречи недоступны."
			return null
	var host: FieldEncounter
	if not scenes.is_empty():
		var template := scenes[pick % scenes.size()]
		if encounter != null:
			for scene in scenes:
				if _template_encounter_id(scene) == encounter.encounter_id:
					template = scene
					break
		var node := template.instantiate()
		host = node as FieldEncounter
		if host == null:
			_setup_error = "Сцена поля для комнаты «%s» должна использовать EmberFieldEncounter." % recipe.title
			node.free()
			return null
	elif encounter != null:
		host = FieldEncounter.new()
		host.name = "Field%d" % slot
		host.field_corner = Vector3.ZERO
		host.field_corner_local = true
		host.cell_size = 1.0
		host.deployment_ground_band = 0.65
	if encounter != null:
		host.encounter_id = encounter.encounter_id
		host.encounter_override = encounter
	elif host != null:
		encounter = EmberEncounterCatalog.definition(host.encounter_id)
	if encounter == null or encounter.battlefield == null:
		_setup_error = "Укажите боевую площадку для комнаты «%s»." % recipe.title
		if host != null:
			host.free()
		return null
	host.deploy_from_world_positions = true
	host.field_respawn_enabled = false
	host.respawn_slot_id = Floor.room_id(floor_number, slot) if expedition else "dungeon_%d" % slot
	# These same templates still support their original triggers on authored maps.
	for child in host.get_children():
		if child.name in [&"BattleEntry", &"Guide"] or "encounter_member_index" in child:
			child.free()
	hosts.append(host)
	_encounters.append(encounter)
	_fight_slots.append(slot)
	return host

func _template_encounter_id(scene: PackedScene) -> String:
	var state := scene.get_state()
	while state != null and state.get_node_count() > 0:
		for property in state.get_node_property_count(0):
			if state.get_node_property_name(0, property) == &"encounter_id":
				return str(state.get_node_property_value(0, property))
		state = state.get_base_scene_state()
	return ""

func _choose_seed() -> int:
	if next_seed > 0:
		var seed_to_use := next_seed
		next_seed = 0
		return seed_to_use
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--dungeon-seed="):
			var value := argument.trim_prefix("--dungeon-seed=")
			if _valid_seed(value):
				return int(value)
	return randi_range(MIN_SEED, MAX_SEED)

func _valid_seed(value: String) -> bool:
	return value.is_valid_int() and int(value) >= MIN_SEED and int(value) <= MAX_SEED

func _point(cell: Vector2i, height := 0.0) -> Vector3:
	return Vector3(cell.x + 0.5, height, cell.y + 0.5)

func _build_floor_and_walls() -> void:
	var floor_cells: Dictionary = plan.floor
	var boundary := {}
	if expedition:
		_secret_cells = Floor.secret_footprint(plan)
	else:
		_secret_cells.clear()
	var geometry := get_node("Map/Geometry") as Node3D
	for cell: Vector2i in floor_cells:
		for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var neighbour: Vector2i = cell + direction
			if not floor_cells.has(neighbour):
				boundary[neighbour] = true
	var floor_body := StaticBody3D.new()
	floor_body.name = "Floors"
	geometry.add_child(floor_body)
	var wall_body := StaticBody3D.new()
	wall_body.name = "Walls"
	geometry.add_child(wall_body)
	_build_horizontal_runs(floor_body, floor_cells, 0.0, 0.36, 0.36, _floor_material, _secret_cells)
	if not expedition:
		_build_horizontal_runs(wall_body, boundary, 1.08, 1.08, 3.2, _wall_material)
		return
	var by_height := {}
	var secret_boundary: Dictionary[Vector2i, String] = {}
	for cell: Vector2i in boundary:
		var secret := ""
		for side in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if not floor_cells.has(cell + side):
				continue
			secret = _secret_cells.get(cell + side, "")
			if secret.is_empty():
				break
		if not secret.is_empty():
			secret_boundary[cell] = secret
		var height := 1.08
		for room: Dictionary in plan.rooms:
			if (room.bounds as Rect2i).grow(1).has_point(cell):
				height = clampf(float(room.get("wallTop", 1.08)), 0.8, 1.5)
				break
		var band: Dictionary = by_height.get_or_add(height, {})
		band[cell] = true
	for height: float in by_height:
		_build_horizontal_runs(wall_body, by_height[height], height, height, 3.2, _wall_material, secret_boundary)

func _build_horizontal_runs(
	body: StaticBody3D, cells: Dictionary, top: float, visible_height: float,
	collision_height: float, material: StandardMaterial3D, secret_map: Dictionary = {}
) -> void:
	for start: Vector2i in cells:
		var secret := secret_map.get(start, "") as String
		if cells.has(start + Vector2i.LEFT) and secret_map.get(start + Vector2i.LEFT, "") == secret:
			continue
		var length := 1
		while cells.has(start + Vector2i(length, 0)) and secret_map.get(start + Vector2i(length, 0), "") == secret:
			length += 1
		var midpoint := _point(start) + Vector3.RIGHT * (length - 1) * 0.5
		var mesh := _add_box_mesh(body, midpoint + Vector3.UP * (top - visible_height / 2.0),
			Vector3(length, visible_height, 1.0), material)
		if top == 0.0:
			mesh.add_to_group(SurfaceGrid.SURFACE_MESH_GROUP)
		if not secret.is_empty() and not _opened_secrets.has(secret):
			mesh.hide()
			if top == 0.0 or _dressing == null:
				if not _secret_meshes.has(secret):
					_secret_meshes[secret] = []
				_secret_meshes[secret].append(mesh)
		var hit_top := top if visible_height == collision_height else collision_height
		_add_shape(body, midpoint + Vector3.UP * (hit_top - collision_height / 2.0),
			Vector3(length, collision_height, 1.0))

func _install_rooms() -> void:
	var props := get_node("Map/Props") as Node3D
	var regions := get_node("Map/Regions") as Node3D
	var props_to_world: Transform3D = global_transform * $Map.transform * props.transform
	var rooms: Array[Dictionary] = plan.rooms
	var entry := EmberRegion.new()
	entry.name = "Entry"
	entry.kind = "player_start"
	entry.region_id = "entry"
	entry.map_id = map_id
	entry.position = _point(rooms[0].center)
	regions.add_child(entry)
	_atlas.add_landmark(rooms[0].center, &"entry", entry)

	var units := {}
	for unit in EmberCombatUnitCatalog.resources("enemy"):
		units[unit.unit_id] = unit
	for index in range(hosts.size()):
		var host := hosts[index]
		var slot := _fight_slots[index]
		var room: Dictionary = rooms[slot]
		var field_span := Vector2(8, 6)
		var encounter := _encounters[index]
		if encounter != null and encounter.battlefield != null:
			field_span = Vector2(encounter.battlefield.width, encounter.battlefield.height) * host.cell_size
		host.position = _point(room.center) - Vector3(field_span.x, 0, field_span.y) * 0.5
		var native_template := not host.scene_file_path.is_empty() if expedition else _room_types[slot].encounter_scenes.any(
			func(scene: PackedScene) -> bool: return scene != null)
		if not native_template:
			_install_card_cover(host, encounter)
		if room.pool.has_area():
			_install_gallery(host, encounter.battlefield, room, _room_labels[slot])
		if _dressing != null:
			_dressing.cover(host)
		host.battle_seed = int(_run_cards[str(slot)].battleSeed) if expedition else 1 + (("%d/%d/%d/%s" % [Layout.REVISION, run_seed, slot, host.encounter_id]).hash() % 2147483646)
		host.restart_battle_session = _restart_after_defeat
		host.dungeon_test_context = _battle_test_context.bind(index)
		host.battle_returned.connect(_on_fight_returned.bind(index))
		_install_field_roster(host, encounter, room, units, slot, props_to_world)
		host.field_enabled = expedition
		props.add_child(host)
		if not expedition:
			gates.append(_add_gate(props, room.gate, "Gate%d" % (index + 1)))

	if expedition:
		_install_expedition_rooms(props, regions, rooms)
		return

	if _setup_error.is_empty():
		for slot: int in Layout.BATTLE_STAGES[0]:
			hosts[_fight_slots.find(slot)].field_enabled = true

	for slot: int in Layout.BRANCH_SLOTS:
		var index := _fight_slots.find(slot)
		if index >= 0:
			_install_branch_sign(props, rooms[slot].sign, slot, _encounters[index])

	var storage: Dictionary = rooms[Layout.STORAGE_SLOT]
	var side_recipe := _room_types[Layout.STORAGE_SLOT]
	var storage_reward: Array[String] = []
	if side_recipe != null:
		storage_reward = side_recipe.reward_for_seed(run_seed, Layout.STORAGE_SLOT).duplicate()
	if _test_tools_available():
		storage_reward.append("cold_current_manual")
	if side_recipe != null and side_recipe.pressure_cache:
		var cache := PressureCache.build(map_id, storage_reward)
		# Leave the plate and its approach inside the uncut center of the room.
		var cache_cell: Vector2i = storage.center + Vector2i(storage.cache.x, -storage.cache_facing)
		cache.position = _point(cache_cell)
		cache.rotation.y = 0.0 if storage.cache_facing > 0 else PI
		props.add_child(cache)
		_atlas.add_landmark(cache_cell, &"mechanism", cache)
	elif side_recipe != null:
		var chest := PressureCache.make_chest(map_id, storage_reward)
		chest.position = _point(storage.center + storage.cache)
		regions.add_child(chest)
		_atlas.add_landmark(storage.center + storage.cache, &"chest", chest)
	_install_room_markers(props, rooms)
	_install_run_exit(props, rooms[Layout.EXIT_SLOT].center)


func _install_room_markers(props: Node3D, rooms: Array[Dictionary]) -> void:
	for index in range(rooms.size()):
		if expedition and rooms[index].role == "secret" and not _opened_secrets.has(rooms[index].id):
			continue
		var recipe := _room_types[index]
		var color := recipe.accent if recipe != null else _mark_material.albedo_color
		var accent := _material(color)
		var center: Vector2i = rooms[index].center
		var label_at := center + Vector2i(-2, -3)
		var title: String = _room_labels[index]
		if rooms[index].pool.has_area():
			title = _gallery_title(title, room_is_wet(rooms[index]))
		if expedition and rooms[index].role == "hard":
			title += "\nНеобязательный бой · сундук"
		if _dressing == null:
			_add_box_mesh(props, _point(label_at, 0.018), Vector3(1.6, 0.035, 0.85), accent)
		var room_label := _add_label(props, _point(label_at, 1.32), title, color.lightened(0.65))
		room_label.add_to_group("ember_battle_redundant_labels")
		room_label.visible = _exploration_diagnostics
		_room_markers.append(room_label)
		if _dressing == null:
			var light := OmniLight3D.new()
			light.position = _point(center + Vector2i(1, -3), 2.4)
			light.light_color = color.lightened(0.54)
			light.light_energy = 0.5
			light.omni_range = 7.0
			props.add_child(light)


func _install_run_exit(props: Node3D, exit_cell: Vector2i) -> void:
	_run_exit = RunExitRegion.new()
	_run_exit.name = "RunExit"
	_run_exit.collision_layer = 0
	_run_exit.collision_mask = 0
	_run_exit.monitoring = false
	_run_exit.monitorable = false
	_run_exit.position = _point(exit_cell)
	if expedition:
		_run_exit.caption = "Открыть итоги забега"
	_run_exit.show_summary = _open_run_summary
	props.add_child(_run_exit)
	_atlas.add_landmark(exit_cell, &"descent" if expedition and floor_number < floor_count else &"exit", _run_exit)
	_exit_marker = _add_box_mesh(props, _point(exit_cell, 0.025), Vector3(3.2, 0.05, 3.2), _mark_material)
	if _dressing != null:
		_dressing.ring(_exit_marker, 1.48)
	_exit_label = _add_label(props, _point(exit_cell, 1.5), "Выход закрыт", Color("#b9c9da"))


func _install_expedition_rooms(props: Node3D, regions: Node3D, rooms: Array[Dictionary]) -> void:
	for index in rooms.size():
		var room: Dictionary = rooms[index]
		if room.role not in ["puzzle", "cache", "loot", "secret"]:
			continue
		var recipe := _room_types[index]
		var loot: Array[String] = []
		loot.assign(_run_cards[str(index)].rewards)
		if room.role == "puzzle" and recipe.pressure_cache:
			var cache := PressureCache.build(map_id, loot, room.id)
			cache.position = _point(room.center)
			props.add_child(cache)
			_atlas.add_landmark(room.center, &"mechanism", cache)
		else:
			var chest := PressureCache.make_chest(map_id, loot)
			chest.region_id = room.id + "_chest"
			chest.name = "Chest_" + room.id
			chest.position = _point(room.center)
			chest.visible = room.role != "secret" or _opened_secrets.has(room.id)
			regions.add_child(chest)
			_atlas.add_landmark(room.center, &"chest", chest)
	_install_room_markers(props, rooms)
	_install_run_exit(props, rooms[plan.exit].center)
	_install_expedition_rest(props, rooms)
	if floor_number == 2:
		_install_supply_point(props, rooms[0].center)
	for passage: Dictionary in plan.passages:
		var edge: Vector2i = passage.edge
		if plan.exit == edge.y:
			_exit_gate = _add_corridor_gate(props, passage, "ExpeditionExitGate")
		elif rooms[edge.y].role == "secret" and not _opened_secrets.has(rooms[edge.y].id):
			_install_secret(props, passage, rooms[edge.y].id)
		else:
			var door := Floor.secret_entry(plan, passage) if rooms[edge.y].role == "secret" else Vector2i(passage.door)
			_atlas.add_door(door, passage.axis, null)


func _expedition_loot(slot: int) -> Array[String]:
	var role: String = plan.rooms[slot].role
	var roll := Floor.seed_for(run_seed, floor_number, "loot", slot)
	var stage := Expedition.tier(floor_number, floor_count)
	var rewards := Expedition.rewards(role, plan.required.find(slot), stage, roll)
	if role in ["puzzle", "cache", "loot"]:
		rewards.append_array(_room_types[slot].reward_for_seed(roll, slot))
	return rewards


func _install_expedition_reward(slot: int) -> void:
	var rewards: Array[String] = []
	rewards.assign(_run_cards[str(slot)].rewards)
	if rewards.is_empty():
		return
	var room: Dictionary = plan.rooms[slot]
	var chest := PressureCache.make_chest(map_id, rewards)
	chest.region_id = room.id + "_reward"
	chest.name = "Reward_" + room.id
	var regions := get_node("Map/Regions")
	if regions.has_node(NodePath(chest.name)):
		chest.free()
		return
	var reserved: Array[Dictionary] = []
	for passage: Dictionary in plan.passages:
		var gate := Vector2(passage.door) + Vector2(0.5, 0.5)
		reserved.append({"point": gate, "radius": 2.0})
	if slot == plan.exit:
		reserved.append({"point": Vector2(room.center) + Vector2(0.5, 0.5), "radius": 1.5})
	if is_instance_valid(_player):
		for actor: Node3D in _hero_actors().values():
			var at := to_local(actor.global_position)
			reserved.append({"point": Vector2(at.x, at.z), "radius": 0.5})
	var near: Vector2i = room.center
	var after_battle := is_instance_valid(_player) and _player.is_inside_tree()
	if after_battle:
		var at := $Map.to_local(_player.global_position) as Vector3
		var toward := Vector2(room.center) + Vector2(0.5, 0.5) - Vector2(at.x, at.z)
		near = Vector2i(Vector2(at.x, at.z) + toward.limit_length(2.0))
	var cell := FieldLayout.reward_cell(room, plan.floor, $Map/Props, regions, reserved, near)
	if not (room.bounds as Rect2i).has_point(cell):
		# A confined or edited room can still grant the chest without adding an obstacle.
		cell = room.center
		(chest.get_node("Body") as StaticBody3D).collision_layer = 0
	chest.position = _point(cell)
	regions.add_child(chest)
	_atlas.add_landmark(cell, &"chest", chest)
	if chest.is_node_ready():
		chest.refresh_chest_visual(1.0)
	if after_battle and _resume_run.is_empty():
		_notice_expedition("Появился сундук с наградой")
		var glint := OmniLight3D.new()
		glint.position.y = 0.80
		glint.light_color = Color("ffc97b")
		glint.omni_range = 2.8
		glint.light_energy = 0.82
		chest.add_child(glint)
		var pulse := create_tween().bind_node(glint)
		pulse.tween_property(glint, "light_energy", 0.0, 1.4)
		pulse.tween_callback(glint.queue_free)


func _rest_id() -> String:
	return "expedition_rest_%d" % floor_number


func _install_supply_point(props: Node3D, entry: Vector2i) -> void:
	var place := entry + Vector2i(0, 2)
	var supply := EmberInteract.new()
	supply.name = "ExpeditionSupplies"
	supply.kind = "shop"
	supply.shop_id = "expedition_supplies"
	supply.interaction_prompt = "Припасы отряда"
	supply.position = _point(place)
	props.add_child(supply)
	_atlas.add_landmark(place, &"supplies", supply)
	_add_box_mesh(props, _point(place + Vector2i(0, 1), 0.21), Vector3(1.15, 0.42, 0.82), _gate_material)


func _install_expedition_rest(props: Node3D, rooms: Array[Dictionary]) -> void:
	var rest_at: Vector2i = rooms[0].center + Vector2i(0, -2)
	for room in rooms:
		if room.role == "rest":
			rest_at = room.center
			break
	var used: bool = _progress().flags.get(_rest_id(), false) == true
	_rest_point = RunExitRegion.new()
	_rest_point.name = "ExpeditionRest"
	_rest_point.position = _point(rest_at)
	_rest_point.caption = "Отдохнуть · частичное восстановление" if not used else "Отдых на этом этаже уже использован"
	_rest_point.unlocked = true
	_rest_point.show_summary = _open_expedition_rest
	props.add_child(_rest_point)
	_atlas.add_landmark(rest_at, &"rest", _rest_point)
	var marker := _add_box_mesh(props, _point(rest_at, 0.02), Vector3(1.1, 0.04, 1.1), _mark_material)
	if _dressing != null:
		_dressing.ring(marker, 0.69)
	_rest_beacon = Label3D.new()
	_rest_beacon.name = "RestAvailable"
	_rest_beacon.text = "✧"
	_rest_beacon.modulate = Color("ffe6a9")
	_rest_beacon.outline_modulate = Color("5e4734")
	_rest_beacon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_rest_beacon.font_size = 82
	_rest_beacon.outline_size = 8
	_rest_beacon.pixel_size = 0.006
	_rest_beacon.position = Vector3.UP * 0.75
	_rest_beacon.visible = not used
	_rest_point.add_child(_rest_beacon)


func _open_expedition_rest() -> void:
	if _progress().combat_party_locked:
		return
	if _progress().flags.get(_rest_id(), false) == true:
		_notice_expedition(_rest_point.caption)
		return
	_rest_confirmation.popup_centered(Vector2i(490, 0))
	get_tree().paused = true


func _recover_expedition_party() -> void:
	var progress := _progress()
	if progress.flags.get(_rest_id(), false) == true:
		return
	var restored := progress.recover_party_resources(Expedition.REST_HP, Expedition.REST_MP)
	if restored == Vector2i.ZERO:
		_notice_expedition("Группе сейчас не нужно восстановление.")
		return
	progress.set_flag(_rest_id(), true, false)
	_rest_beacon.hide()
	_rest_point.caption = "Отдых на этом этаже уже использован"
	_notice_expedition("Отдых · отряд восстановил %d HP и %d MP" % [restored.x, restored.y])
	_queue_run_checkpoint()


func _notice_expedition(message: String) -> void:
	if is_instance_valid(_storybook_hud):
		_storybook_hud.notice(message)


func _add_corridor_gate(props: Node3D, passage: Dictionary, gate_name: String, secret_id := "") -> StaticBody3D:
	var gate := StaticBody3D.new()
	gate.name = gate_name
	gate.position = _point(passage.door)
	gate.rotation.y = PI / 2.0 if passage.axis.y != 0 else 0.0
	props.add_child(gate)
	var concealed := not secret_id.is_empty()
	var height := 2.8 if concealed else 1.34
	var material := _wall_material if concealed else _gate_material
	_add_box_mesh(gate, Vector3.UP * height * 0.5, Vector3(0.35, height, 3.04), material)
	_add_shape(gate, Vector3.UP * 1.55, Vector3(0.35, 3.1, 3.04))
	_atlas.add_door(passage.door, passage.axis, gate, secret_id)
	return gate


func _install_secret(props: Node3D, passage: Dictionary, id: String) -> void:
	var threshold := Floor.secret_entry(plan, passage)
	var gate := _add_corridor_gate(props, passage.merged({"door": threshold}, true), "Secret_" + id, id)
	var spot := RunExitRegion.new()
	spot.name = "Seam_" + id
	spot.position = _point(threshold - Vector2i(passage.axis))
	spot.caption = "Осмотреть трещину в стене"
	spot.unlocked = true
	spot.show_summary = func() -> void:
		_opened_secrets[id] = true
		for mesh: MeshInstance3D in _secret_meshes.get(id, []):
			mesh.show()
		_secret_meshes.erase(id)
		if _dressing != null:
			_dressing.reveal_cache(id)
		var chest := get_node_or_null("Map/Regions/Chest_" + id) as EmberRegion
		if is_instance_valid(chest):
			chest.show()
		gate.queue_free()
		spot.queue_free()
		_sample_expedition_room(true)
		_update_status()
		_queue_run_checkpoint()
	props.add_child(spot)

func _install_field_roster(
	host: FieldEncounter, encounter: EmberEncounterResource, room: Dictionary, units: Dictionary, slot: int,
	props_to_world: Transform3D
) -> void:
	var roster := encounter.enemy_instances()
	var indices := encounter.field_member_indices()
	if indices.is_empty():
		_setup_error = "Комнате «%s» нужен хотя бы один противник на карте." % _room_labels[slot]
		return
	var radii := PackedFloat32Array()
	for index in indices:
		var unit := units.get(roster[index].templateId) as EmberCombatUnitResource
		if unit == null or unit.field_profile == null:
			_setup_error = "Комната «%s»: задайте полевой профиль %s." % [_room_labels[slot], roster[index].templateId]
			return
		var errors := unit.field_profile.validation_errors()
		if not errors.is_empty():
			_setup_error = "Комната «%s» · %s: %s" % [_room_labels[slot], unit.display_name, errors[0]]
			return
		radii.append(unit.field_profile.body_radius)
	var pool := Rect2()
	if not host.wet_surface_path.is_empty():
		var surface := host.get_node_or_null(host.wet_surface_path) as MeshInstance3D
		if surface != null and surface.mesh != null:
			var bounds := host.transform * surface.transform * surface.mesh.get_aabb()
			pool = Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))
	var field_seed := int(_run_cards[str(slot)].fieldSeed) if expedition else host.battle_seed
	var routes := FieldLayout.place(room, plan.floor, host, pool, radii, field_seed)
	if routes.size() != indices.size():
		_setup_error = "Комната «%s»: в заданных размерах нет места для всего отряда." % _room_labels[slot]
		return
	var to_host := host.transform.affine_inverse()
	for placement_index in routes.size():
		var index := indices[placement_index]
		var actor := FieldEnemy.instantiate() as EmberFieldEnemy
		actor.name = "Member%d" % index
		actor.unit = units[roster[index].templateId]
		actor.encounter_member_index = index
		actor.encounter_member_key = str(index + 1)
		var route := routes[placement_index]
		actor.position = to_host * (route[0] + Vector3.UP * 0.08)
		if route.size() > 1:
			var facing := to_host.basis * (route[1] - route[0])
			actor.rotation.y = atan2(-facing.x, -facing.z)
		var world_route := PackedVector3Array()
		for point in route:
			world_route.append(props_to_world * point)
		actor.set_patrol_route(world_route)
		host.add_child(actor)

func _install_card_cover(host: FieldEncounter, encounter: EmberEncounterResource) -> void:
	var field := encounter.battlefield
	if not field.blocked.has(1):
		return
	var passages: Array[Vector2i] = []
	if encounter.passage_action != null:
		passages.assign(encounter.passage_candidates)
		if passages.is_empty():
			passages.assign([encounter.passage_open_cell, encounter.passage_closed_cell])
	var cover := StaticBody3D.new()
	cover.name = "RoomCover"
	var size := Vector3(1.0, 1.3, 1.0) * host.cell_size
	for y in field.height:
		for x in field.width:
			var cell := Vector2i(x, y)
			if cell in passages or not field.cell_definition(cell).get("blocked", false):
				continue
			var center := host.field_corner + _point(cell, 0.65) * host.cell_size
			_add_box_mesh(cover, center, size, _wall_material)
			_add_shape(cover, center, size)
	if cover.get_child_count() == 0:
		cover.free()
	else:
		host.add_child(cover)

func _add_gate(props: Node3D, cell: Vector2i, gate_name: String) -> StaticBody3D:
	var gate := StaticBody3D.new()
	gate.name = gate_name
	gate.position = _point(cell) - Vector3.RIGHT * 0.45
	props.add_child(gate)
	_add_box_mesh(gate, Vector3.UP * 0.67, Vector3(0.32, 1.34, 3.04), _gate_material)
	_add_shape(gate, Vector3.UP * 1.55, Vector3(0.32, 3.1, 3.04))
	_atlas.add_door(cell, Vector2i.RIGHT, gate)
	return gate

func _branch_reward(slot: int) -> Array[String]:
	var recipe := _room_types[slot]
	if recipe != null:
		var loot := recipe.reward_for_seed(run_seed, slot)
		if not loot.is_empty():
			return loot
	return hard_branch_reward if slot == Layout.HARD_SLOT else standard_branch_reward

func _install_branch_sign(props: Node3D, cell: Vector2i, slot: int, encounter: EmberEncounterResource) -> void:
	var enemies := PackedStringArray()
	for enemy_id in encounter.enemy_unit_ids:
		var unit := EmberCombatUnitCatalog.definition(enemy_id)
		enemies.append(str(unit.get("name", enemy_id)))
	var items := PackedStringArray()
	for item_id in _branch_reward(slot):
		var item := EmberItemCatalog.definition(item_id)
		items.append(str(item.get("nameRu", item.get("name", item_id))))
	var color: Color = BRANCH_COLORS[slot]
	var material := _material(color)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 0.32
	_add_box_mesh(props, _point(cell, 0.025), Vector3(1.9, 0.045, 1.8), material)
	var title := "%s\n%s\nСундук — %s" % [BRANCH_LABELS[slot], " + ".join(enemies), "\n".join(items)]
	var label := _add_label(props, _point(cell, 1.35), title, color.lightened(0.65))
	label.name = "BranchSign%d" % slot
	label.font_size = 44
	label.pixel_size = 0.0055
	label.no_depth_test = true
	label.visibility_range_end = 18.0

func room_is_wet(room: Dictionary) -> bool:
	return room.pool.has_area() and (gallery_mode == GalleryMode.WET
		or (gallery_mode == GalleryMode.SEEDED and room.wet))

func _gallery_title(title: String, wet: bool) -> String:
	return "%s с водой" % title if wet else "%s · сухо" % title

func _install_gallery(host: FieldEncounter, source: EmberBattlefieldResource, room: Dictionary, title: String) -> void:
	var pool: Rect2i = room.pool
	var wet := room_is_wet(room)
	var field := source.duplicate() as EmberBattlefieldResource
	var terrain := source.terrain_kinds.duplicate()
	var groups := source.groups.duplicate()
	for index in terrain.size():
		if terrain[index] == EmberBattlefieldResource.TerrainKind.WET:
			terrain[index] = EmberBattlefieldResource.TerrainKind.NEUTRAL
			if index < groups.size():
				groups[index] = ""
	field.terrain_kinds = terrain
	field.groups = groups
	field.display_name = _gallery_title(title, wet)
	field.preview_intro = "Вода проводит разряд. Вдоль стен есть сухой проход." if wet \
		else "Каменная преграда закрывает часть поля."
	host.battlefield_override = field
	if not wet:
		return
	var surface := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(pool.size) * host.cell_size
	var water := _material(Color("#29768e"))
	water.roughness = 0.26
	plane.material = _dressing.water_material() if _dressing != null else water
	surface.name = "GalleryPool"
	surface.mesh = plane
	var exact := Vector2(pool.position) + Vector2(pool.size) / 2.0
	surface.position = Vector3(exact.x * host.cell_size, 0.018, exact.y * host.cell_size)
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.add_to_group(SurfaceGrid.SURFACE_MESH_GROUP)
	host.add_child(surface)
	host.wet_surface_path = NodePath("GalleryPool")

func _install_controls() -> void:
	var panel := PanelContainer.new()
	_run_plate = panel
	panel.position = Vector2(18, 18)
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color(0.05, 0.08, 0.13, 0.94)
	skin.set_corner_radius_all(8)
	skin.content_margin_left = 12
	skin.content_margin_right = 12
	skin.content_margin_top = 8
	skin.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", skin)
	$CanvasLayer.add_child(panel)
	_refresh_run_plate()
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	panel.add_child(content)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 22)
	content.add_child(_status)
	_run_controls = VBoxContainer.new()
	_run_controls.add_theme_constant_override("separation", 8)
	content.add_child(_run_controls)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_run_controls.add_child(row)
	_seed_input = LineEdit.new()
	_seed_input.text = str(run_seed)
	_seed_input.placeholder_text = "Сид"
	_seed_input.tooltip_text = "Сид карты. Введите число и нажмите «Запустить»."
	_seed_input.max_length = 10
	_seed_input.custom_minimum_size.x = 132
	_seed_input.text_submitted.connect(func(_value: String) -> void: _start_entered_seed())
	row.add_child(_seed_input)
	_add_button(row, "Запустить", _start_entered_seed)
	_add_button(row, "Новый сид", _new_seed)
	_gallery_picker = OptionButton.new()
	_gallery_picker.name = "DungeonGalleryMode"
	_gallery_picker.add_item("Галерея по сиду", GalleryMode.SEEDED)
	_gallery_picker.add_item("Сухая галерея", GalleryMode.DRY)
	_gallery_picker.add_item("Галерея с водой", GalleryMode.WET)
	_gallery_picker.select(gallery_mode)
	_gallery_picker.tooltip_text = "Выберите вариант и нажмите «Запустить», чтобы сравнить один и тот же сид."
	_gallery_picker.visible = plan.rooms.any(func(room: Dictionary) -> bool: return room.pool.has_area())
	_run_controls.add_child(_gallery_picker)
	var guide := Label.new()
	guide.text = "WASD — ходить   ·   F — действие   ·   I — сумка"
	guide.modulate = Color("#b9c9da")
	_run_controls.add_child(guide)
	if _test_tools_available():
		_add_button(_run_controls, "Восстановить HP / MP отряда", _restore_test_party)
		_add_tempo_kit("mira", "time_healer_charm", "Быстрая Мира · Подвеска лекаря")
		_add_tempo_kit("orik", "time_defender_charm", "Медленный Орик · Печать выдержки")
		var controls := CheckButton.new()
		_control_trial_toggle = controls
		controls.name = "DungeonControlSkills"
		controls.text = "Проверочные техники контроля"
		controls.tooltip_text = "Открывает проверочные техники в следующих встречах этого запуска."
		controls.button_pressed = _test_control_skills
		controls.toggled.connect(func(on: bool) -> void:
			if _can_checkpoint(): _test_control_skills = on
			else: controls.set_pressed_no_signal(_test_control_skills))
		_run_controls.add_child(controls)
		_training_toggle = CheckButton.new()
		_training_toggle.name = "DungeonTrainingTrial"
		_training_toggle.text = "Подготовка способностей"
		_training_toggle.tooltip_text = "Включает пять слотов техник и отдельное мастерство. Учебная книга лежит в припасах."
		_training_toggle.toggled.connect(_set_training_trial)
		_run_controls.add_child(_training_toggle)
		_training_library = _add_button(_run_controls, "Открыть проверочные знания", _open_training_library)
		_training_library.name = "DungeonTrainingLibrary"
		_progress().progress_changed.connect(_refresh_tempo_kits)
		_progress().progress_changed.connect(_refresh_training_controls)
		_refresh_tempo_kits()
		_refresh_training_controls()
	_run_controls.visible = not is_instance_valid(_journey)
	_restart_confirmation = ConfirmationDialog.new()
	_restart_confirmation.name = "DungeonRestartConfirmation"
	_restart_confirmation.title = "Начать забег заново?"
	_restart_confirmation.dialog_text = "Текущий забег будет заменён новой попыткой."
	_restart_confirmation.ok_button_text = "Начать заново"
	_restart_confirmation.cancel_button_text = "Отмена"
	_restart_confirmation.process_mode = Node.PROCESS_MODE_ALWAYS
	$CanvasLayer.add_child(_restart_confirmation)
	_update_status()


func mount_journey_run_options(parent: VBoxContainer) -> void:
	if not is_instance_valid(_run_controls):
		return
	_run_controls.reparent(parent, false)
	_run_controls.show()
	for button in _run_controls.find_children("*", "Button", true, false):
		button.focus_mode = Control.FOCUS_ALL
	_mount_test_hud_setting(parent)


func _mount_test_hud_setting(parent: VBoxContainer) -> void:
	if not _test_tools_available():
		return
	var hud := OptionButton.new()
	hud.name = "DungeonTestHud"
	HudTrial.fill_picker(hud, _test_hud_variant if _test_hud_variant >= 0 else HudTrial.selected(_progress()), true)
	hud.get_popup().about_to_popup.connect(func(): hud.select(hud.get_item_index(_test_hud_variant if _test_hud_variant >= 0 else HudTrial.selected(_progress()))))
	hud.item_selected.connect(func(index: int): _set_test_hud_variant(hud.get_item_id(index)))
	parent.add_child(hud)


func _add_button(parent: Control, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _add_tempo_kit(hero_id: String, item_id: String, label: String) -> void:
	var button := CheckButton.new()
	button.name = "DungeonTempo_" + hero_id
	button.text = label
	button.tooltip_text = "Сними отметку для обычной сборки. Предмет остаётся в сумке только этого забега."
	button.toggled.connect(func(on: bool) -> void: _set_tempo_kit(hero_id, item_id, on))
	_tempo_kit_buttons[hero_id] = {"button": button, "item": item_id}
	_run_controls.add_child(button)


func _refresh_tempo_kits() -> void:
	if not is_inside_tree():
		return
	var progress := _progress()
	if not is_instance_valid(progress):
		return
	for id in _tempo_kit_buttons:
		var row: Dictionary = _tempo_kit_buttons[id]
		row.button.disabled = id not in progress.active_hero_ids or progress.combat_party_locked
		row.button.set_pressed_no_signal(row.item in progress.party_member_view(id).get("equipment", {}).values())


func _refresh_training_controls() -> void:
	var progress := _progress()
	if not is_instance_valid(_training_toggle) or not is_instance_valid(progress):
		return
	var member: Dictionary = progress.party.get(EmberPartyState.LEADER_ID, {})
	var enabled: bool = member.get("abilities", {}).get("enabled", false)
	_training_toggle.set_pressed_no_signal(enabled)
	_training_library.disabled = not enabled or progress.combat_party_locked
	_control_trial_toggle.disabled = enabled
	_control_trial_toggle.set_pressed_no_signal(not enabled and _test_control_skills)
	_control_trial_toggle.tooltip_text = "Техники выбираются в разделе «Техники»." if enabled else "Открывает проверочные техники в следующих встречах этого запуска."


func _set_training_trial(enabled: bool) -> void:
	if not _can_checkpoint() or not _progress().set_training_trial(enabled):
		_refresh_training_controls()


func _open_training_library() -> void:
	if _can_checkpoint() and _training_toggle.button_pressed and _progress().set_training_trial(true, true):
		if is_instance_valid(_storybook_hud):
			_storybook_hud.notice("Проверочные знания доступны в разделе «Техники».")


func _set_tempo_kit(hero_id: String, item_id: String, equipped: bool) -> void:
	if not _test_tools_available() or not _can_checkpoint():
		_refresh_tempo_kits()
		return
	var progress := _progress()
	var equipment: Dictionary = progress.party_member_view(hero_id).get("equipment", {})
	var result := {}
	if equipped and item_id not in equipment.values():
		var slot := "accessory1" if equipment.get("accessory1") == null else "accessory2"
		if equipment.get(slot) == null:
			var granted := int(progress.inventory.get(item_id, 0)) == 0
			if granted:
				progress.inventory[item_id] = 1
			result = progress.equip_item_for_member(hero_id, item_id, slot)
			if granted and not result.get("ok", false):
				progress.inventory.erase(item_id)
		else:
			if is_instance_valid(_storybook_hud):
				_storybook_hud.notice("Освободи слот аксессуара в экипировке.")
			else:
				_status.text += "\nОсвободи слот аксессуара в экипировке."
	elif not equipped:
		for slot in ["accessory1", "accessory2"]:
			if equipment.get(slot) == item_id:
				result = progress.unequip_slot_for_member(hero_id, slot)
				break
	_refresh_tempo_kits()
	if result.get("ok", false):
		save_run_checkpoint()


func _update_status() -> void:
	_refresh_run_plate()
	if not _setup_error.is_empty():
		_status.text = _setup_error
		return
	if expedition:
		var title: String = _room_labels[_current_room] if _current_room >= 0 else "Проход"
		var count := 0
		for slot in plan.required:
			if _defeated_rooms.has(slot):
				count += 1
		_status.text = "Этаж %d/%d · %s · обнаружено %d · бои маршрута %d/%d" % [
			floor_number, floor_count, title, _discovered_rooms.size(), count, plan.required.size()]
		if is_instance_valid(_storybook_hud):
			var exit_detail := " · спуск открыт" if floor_number < floor_count else " · выход открыт"
			var place := title
			if _dressing != null and _current_room == 0:
				place = _dressing.profile.title
			_storybook_hud.set_location_detail("Этаж %d/%d · %s · комнат %d%s" % [
				floor_number, floor_count, place, _discovered_rooms.size(), exit_detail if _exit_ready() else ""])
			if not _checkpoint_warning.is_empty():
				_storybook_hud.notice(_checkpoint_warning)
		return
	var total := Layout.BATTLE_STAGES.size()
	if completed:
		_status.text = "Забег завершён · выход открыт"
	elif cleared_count == total:
		_status.text = "Все встречи пройдены · выход открыт"
	else:
		_status.text = "Подземелье · бои %d/%d" % [cleared_count, total]
	if is_instance_valid(_journey) and is_instance_valid(_storybook_hud):
		var detail := _status.text if cleared_count >= total or completed else "Встречи %d/%d" % [cleared_count, total]
		_storybook_hud.set_location_detail(detail)
		if not _checkpoint_warning.is_empty():
			_storybook_hud.notice(_checkpoint_warning)
	if _test_tools_available():
		_status.text += " · сид %d" % run_seed
	if not _checkpoint_warning.is_empty():
		_status.text += "\n" + _checkpoint_warning


func _set_exploration_diagnostics(enabled: bool) -> void:
	super._set_exploration_diagnostics(enabled)
	for label in _room_markers:
		if is_instance_valid(label):
			label.visible = enabled
	_refresh_run_plate()


func _refresh_run_plate() -> void:
	if is_instance_valid(_run_plate):
		_run_plate.visible = not is_instance_valid(_journey) or _exploration_diagnostics or not _setup_error.is_empty()


func _test_tools_available() -> bool:
	return EmberMapTransition.has_dungeon_return(get_tree()) and EmberMapTransition.test_mode(_progress())


func _battle_test_context(index: int) -> Dictionary:
	if not _test_tools_available():
		return {}
	return {
		"seed": run_seed, "layout": Floor.REVISION if expedition else Layout.REVISION, "room": _room_labels[_fight_slots[index]],
		"stage": cleared_count + 1, "stages": hosts.size() if expedition else Layout.BATTLE_STAGES.size(),
		"battleSeed": hosts[index].battle_seed, "hud": _test_hud_variant,
		"selectHud": _set_test_hud_variant,
		"trialActions": CONTROL_TRIAL_ACTIONS if _test_control_skills else {},
	}


func _set_test_hud_variant(variant: int) -> void:
	if variant >= HudTrial.Layout.COMPASS:
		_test_hud_variant = -1
		HudTrial.store(_progress(), variant)
	else:
		_test_hud_variant = variant


func _restore_test_party() -> void:
	if not _test_tools_available() or not _can_checkpoint():
		return
	var progress := _progress()
	var units := {}
	for id in progress.active_hero_ids:
		var member := progress.party_member_view(id)
		units[id] = {"hp": member.maxHp, "mp": member.maxMp}
	progress.apply_combat_result({"units": units})
	_update_status()
	_status.text += "\nHP и MP восстановлены"
	if is_instance_valid(_journey) and is_instance_valid(_storybook_hud):
		_storybook_hud.notice("HP и MP восстановлены")

func _start_entered_seed() -> void:
	var value := _seed_input.text.strip_edges()
	if _valid_seed(value):
		request_run_restart(int(value), _gallery_picker.selected)
	else:
		_status.text = "Сид должен быть числом от 1 до 2147483647"

func _new_seed() -> void:
	var candidate := randi_range(MIN_SEED, MAX_SEED - 1)
	request_run_restart(candidate if candidate < run_seed else candidate + 1, _gallery_picker.selected)


func request_run_restart(seed_to_use := run_seed, mode := gallery_mode) -> void:
	if _restarting or _progress().combat_party_locked:
		return
	for connection in _restart_confirmation.confirmed.get_connections():
		_restart_confirmation.confirmed.disconnect(connection.callable)
	_restart_confirmation.confirmed.connect(_restart.bind(seed_to_use, mode), CONNECT_ONE_SHOT)
	_restart_confirmation.popup_centered()

func _restart_after_defeat() -> void:
	_restart(run_seed, gallery_mode, true)

func _restart(seed_to_use: int, mode: int = gallery_mode, abandon_fight := false) -> void:
	if _restarting or (_progress().combat_party_locked and not abandon_fight):
		return
	_restarting = true
	next_seed = seed_to_use
	next_gallery_mode = mode
	next_expedition = expedition
	var result := get_tree().reload_current_scene()
	if result == OK:
		if abandon_fight:
			EmberCombatTransition.abandon_active_encounter()
		return
	next_seed = 0
	next_gallery_mode = GalleryMode.SEEDED
	next_expedition = true
	_restarting = false
	_status.text = "Не удалось перезапустить забег"

func _on_fight_returned(victory: bool, index: int) -> void:
	if expedition:
		if victory and not _defeated_rooms.has(_fight_slots[index]):
			_defeated_rooms[_fight_slots[index]] = true
			hosts[index].field_enabled = false
			var receipt: Dictionary = hosts[index].victory_receipt.duplicate(true)
			receipt["floor"] = floor_number
			receipt["slot"] = _fight_slots[index]
			_victories.append(receipt)
			cleared_count += 1
			_install_expedition_reward(_fight_slots[index])
			if _exit_ready():
				_unlock_run_exit()
			_update_status()
			_queue_run_checkpoint()
		return
	if not victory or not _setup_error.is_empty() or cleared_count >= Layout.BATTLE_STAGES.size():
		return
	var slot := _fight_slots[index]
	var active_stage: Array = Layout.BATTLE_STAGES[cleared_count]
	if slot not in active_stage:
		return
	var receipt: Dictionary = hosts[index].victory_receipt.duplicate(true)
	receipt["slot"] = slot
	_victories.append(receipt)
	_open_stage(index)
	_update_status()
	_queue_run_checkpoint()


func _open_stage(index: int) -> void:
	var slot := _fight_slots[index]
	var active_stage: Array = Layout.BATTLE_STAGES[cleared_count]
	for active_slot: int in active_stage:
		var active_host := hosts[_fight_slots.find(active_slot)]
		active_host.field_enabled = false
	gates[index].queue_free()
	if slot in Layout.BRANCH_SLOTS:
		_resolve_branch(slot)
	cleared_count += 1
	if cleared_count < Layout.BATTLE_STAGES.size():
		for next_slot: int in Layout.BATTLE_STAGES[cleared_count]:
			var next_host := hosts[_fight_slots.find(next_slot)]
			next_host.field_enabled = true
	else:
		_unlock_run_exit()

func _resolve_branch(slot: int) -> void:
	chosen_branch_slot = slot
	var skipped_slot := Layout.HARD_SLOT if slot == Layout.STANDARD_SLOT else Layout.STANDARD_SLOT
	var props := get_node("Map/Props") as Node3D
	_add_gate(props, plan.rooms[skipped_slot].approach_gate, "SkippedBranchGate")
	var skipped_sign := props.get_node("BranchSign%d" % skipped_slot) as Label3D
	skipped_sign.text = "%s\nПроход закрыт" % BRANCH_LABELS[skipped_slot]
	skipped_sign.modulate = Color("#bbc0cc")
	var chest := PressureCache.make_chest(map_id, _branch_reward(slot))
	chest.name = "BranchReward"
	chest.region_id = "branch_reward"
	chest.position = _point(plan.rooms[slot].reward)
	get_node("Map/Regions").add_child(chest)
	_atlas.add_landmark(plan.rooms[slot].reward, &"chest", chest)
	if chest.is_node_ready():
		chest.refresh_chest_visual(1.0)

func _unlock_run_exit() -> void:
	if is_instance_valid(_exit_gate):
		_exit_gate.queue_free()
	_run_exit.unlocked = true
	var descending := expedition and floor_number < floor_count
	if descending:
		_run_exit.caption = "Спуститься на этаж %d" % (floor_number + 1)
	_run_exit.refresh_runtime_binding()
	_exit_marker.material_override = _material(Color("#65b99e"))
	_exit_label.text = "Спуск открыт\nF — следующий этаж" if descending else "Выход открыт\nF — итоги забега"
	_exit_label.modulate = Color("#c4f6df")


func _install_summary() -> void:
	_run_summary = ConfirmationDialog.new()
	_run_summary.name = "DungeonRunSummary"
	_run_summary.title = "Итоги забега"
	_run_summary.ok_button_text = "Вернуться на исходную карту"
	_run_summary.cancel_button_text = "Остаться в подземелье"
	_run_summary.exclusive = true
	_run_summary.process_mode = Node.PROCESS_MODE_ALWAYS
	_run_summary.confirmed.connect(_leave_completed_run)
	_run_summary.visibility_changed.connect(func() -> void:
		if is_inside_tree() and not _run_summary.visible and not _leaving:
			get_tree().paused = false)
	$CanvasLayer.add_child(_run_summary)
	if expedition:
		_run_summary.theme = StoryArt.theme_resource()
		_run_summary.theme_type_variation = &"JournalDialog"
		_run_summary.get_ok_button().theme_type_variation = &"JournalPrimary"
		_summary_details = RichTextLabel.new()
		_summary_details.name = "ExpeditionSummaryDetails"
		_summary_details.bbcode_enabled = true
		_summary_details.add_theme_color_override("default_color", Color("fff3dc"))
		_summary_details.add_theme_stylebox_override("normal", StoryArt.surface(Color("352c42"), StoryArt.GOLD, 12, 12))
		_summary_details.custom_minimum_size = Vector2(560, 340)
		_summary_details.fit_content = false
		_summary_details.scroll_active = true
		_summary_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_run_summary.add_child(_summary_details)
		_rest_confirmation = ConfirmationDialog.new()
		_rest_confirmation.name = "DungeonRestConfirmation"
		_rest_confirmation.title = "Отдых отряда"
		_rest_confirmation.dialog_text = "Один раз на этаже: до 40% HP и 35% MP каждому герою в сознании."
		_rest_confirmation.ok_button_text = "Отдохнуть"
		_rest_confirmation.cancel_button_text = "Пока нет"
		_rest_confirmation.exclusive = true
		_rest_confirmation.process_mode = Node.PROCESS_MODE_ALWAYS
		_rest_confirmation.confirmed.connect(_recover_expedition_party)
		_rest_confirmation.visibility_changed.connect(func() -> void:
			if is_inside_tree() and not _rest_confirmation.visible:
				get_tree().paused = false)
		$CanvasLayer.add_child(_rest_confirmation)
	if expedition and floor_number < floor_count:
		_descent_confirmation = ConfirmationDialog.new()
		_descent_confirmation.name = "DungeonDescentConfirmation"
		_descent_confirmation.title = "Спуск на этаж %d" % (floor_number + 1)
		_descent_confirmation.dialog_text = "На этот этаж вернуться нельзя. Отряд, добыча, HP и MP сохранятся."
		_descent_confirmation.ok_button_text = "Спуститься"
		_descent_confirmation.cancel_button_text = "Остаться"
		_descent_confirmation.exclusive = true
		_descent_confirmation.process_mode = Node.PROCESS_MODE_ALWAYS
		_descent_confirmation.confirmed.connect(_descend)
		_descent_confirmation.visibility_changed.connect(func() -> void:
			if is_inside_tree() and not _descent_confirmation.visible and not _leaving:
				get_tree().paused = false)
		$CanvasLayer.add_child(_descent_confirmation)


func _open_run_summary() -> void:
	if _leaving or _run_summary.visible or not _exit_ready() or _progress().combat_party_locked:
		return
	if is_instance_valid(_descent_confirmation):
		_descent_confirmation.popup_centered(Vector2i(530, 0))
		get_tree().paused = true
		return
	if not completed:
		completed = true
		_completion_build = _progress().build_description
		_update_status()
		_queue_run_checkpoint()
	var tree := get_tree()
	_run_summary.get_ok_button().disabled = not EmberMapTransition.has_dungeon_return(tree)
	if expedition:
		_summary_details.text = _summary_text(true)
		_run_summary.popup_centered(Vector2i(640, 460))
		_summary_details.scroll_to_line(0)
	else:
		_run_summary.dialog_text = _summary_text()
		_run_summary.popup_centered(Vector2i(610, 0))
	tree.paused = true


func _descend() -> void:
	if not _exit_ready() or floor_number >= floor_count or not save_run_checkpoint():
		return
	var started := Time.get_ticks_usec()
	var tree := get_tree()
	var progress := _progress()
	var next := (load(scene_file_path) as PackedScene).instantiate()
	var error: String = next.prepare_dungeon(progress, run_seed, {}, true, floor_number + 1, floor_count, gallery_mode)
	if not error.is_empty():
		next.free()
		_report_descent_error(error)
		return
	var at := next._point(next.plan.rooms[0].center) as Vector3
	var explore := progress.capture_save()
	var tile_size: float = next.get_node("Map").imported_tile_size
	explore.merge({"x": at.x, "y": at.z, "elev": at.y,
		"tile": {"tx": floori(at.x / tile_size), "ty": floori(at.z / tile_size)}}, true)
	next._floor_records = _capture_floor_records()
	next._current_room = 0
	next._discovered_rooms[0] = true
	next._resume_run = {"explore": explore, "leader": progress.exploration_leader_id, "followMode": progress.party_follow_mode,
		"heroPoses": {}, "victories": _victories.duplicate(true), "chestLoot": _chest_loot.duplicate(true), "completed": false}
	next.floor_timing["requestAtUs"] = started
	next._descent_view = _player.camera_rig.exploration_view_snapshot()
	_leaving = true
	if tree.change_scene_to_node(next) == OK:
		tree.paused = false
		return
	next.free()
	_leaving = false
	_report_descent_error("Не удалось открыть следующий этаж. Сохранение текущего этажа доступно.")


func _report_descent_error(message: String) -> void:
	get_tree().paused = false
	_status.text = message
	if is_instance_valid(_storybook_hud):
		_storybook_hud.notice(message)


func _on_chest_rewards(reward_map: String, _region: String, rewards: Dictionary) -> void:
	if reward_map != map_id:
		return
	var items: Dictionary = EmberInteractionContent.item_definitions()
	var received: Array[Dictionary] = []
	for id: String in rewards:
		received.append({"itemId": id, "nameRu": items.get(id, {}).get("nameRu", id), "count": rewards[id]})
	_chest_loot = CombatResult.merge_rewards(_chest_loot, received)
	_sample_expedition_room.call_deferred(true)
	if expedition:
		_queue_run_checkpoint()


func _summary_text(rich := false) -> String:
	var turns := 0
	var defeated := 0
	var names := PackedStringArray()
	var party := {}
	var loot := _chest_loot
	for receipt: Dictionary in _victories:
		names.append(str(receipt.get("name", receipt.get("encounterId", "Встреча"))))
		turns += int(receipt.get("turns", 0))
		defeated += int(receipt.get("defeated", 0))
		loot = CombatResult.merge_rewards(loot, receipt.get("loot", []))
		for row: Dictionary in receipt.get("xpRows", []):
			var total: Dictionary = party.get(row.heroId, {"name": row.nameRu, "before": row.levelBefore, "xp": 0})
			total["after"] = row.levelAfter
			total["xp"] += int(row.xpGained)
			party[row.heroId] = total
	var hero_lines := PackedStringArray()
	for id: String in party:
		var hero: Dictionary = party[id]
		var texture := StoryArt.portrait(id)
		var portrait := "[img=25]"+texture.resource_path+"[/img]  " if rich and texture != null and not texture.resource_path.is_empty() else ""
		hero_lines.append(portrait + "%s · +%d опыта · ур. %s" % [
			hero.name, hero.xp, str(hero.after) if hero.before == hero.after else "%d → %d" % [hero.before, hero.after]])
	var item_sections := {"Экипировка": [], "Обучение": [], "Расходники": [], "Материалы": [], "Прочая добыча": []}
	var catalog := _progress().menu_item_catalog()
	for row: Dictionary in loot:
		var item: Dictionary = catalog.get(row.itemId, {})
		var category := "Прочая добыча"
		if not EmberEquipment.slots_for_item(item).is_empty():
			category = "Экипировка"
		elif not item.get("teachesAbility", {}).is_empty():
			category = "Обучение"
		elif item.get("kind") == "consumable":
			category = "Расходники"
		elif item.get("kind") == "material":
			category = "Материалы"
		var texture := StoryArt.journey_item_icon(row.itemId, item.get("kind", ""))
		var icon := "[img=19]"+texture.resource_path+"[/img]  " if rich and texture != null and not texture.resource_path.is_empty() else ""
		item_sections[category].append(icon + "%s × %d" % [row.nameRu, row.count])
	var item_lines := PackedStringArray()
	for heading: String in item_sections:
		if not item_sections[heading].is_empty():
			if rich:
				item_lines.append("[color=#dfbd83][b]%s[/b][/color]" % heading)
			item_lines.append("\n".join(PackedStringArray(item_sections[heading])))
	var seconds := int(_progress().playtime_seconds)
	var possible := Layout.BATTLE_STAGES.size()
	if expedition:
		possible = hosts.size()
		for floor_index in range(floor_number - 1):
			var cards: Dictionary = _floor_records[floor_index].cards
			possible += cards.values().filter(func(card: Dictionary) -> bool: return card.has("encounter")).size()
	var lines := PackedStringArray([
		"Сид %d · %d:%02d" % [run_seed, seconds / 60, seconds % 60],
		"Встречи %d/%d · противники %d · ходы %d" % [_victories.size(), possible, defeated, turns],
		"",
		_section_title("Пройденные встречи", rich),
		"\n".join(names),
		"",
		_section_title("Опыт и уровни", rich),
		"\n".join(hero_lines) if not hero_lines.is_empty() else "Данных об опыте нет",
		"",
		_section_title("Добыча", rich),
		"\n".join(item_lines) if not item_lines.is_empty() else "Добычи нет",
	])
	if not _completion_build.is_empty():
		lines.append("\nСборка · " + _completion_build)
	return "\n".join(lines)


func _section_title(title: String, rich: bool) -> String:
	return "[color=#e4be84][font_size=21][b]%s[/b][/font_size][/color]" % title if rich else title


func _leave_completed_run() -> void:
	if _leaving or not completed:
		return
	var tree := get_tree()
	var progress := _progress()
	_leaving = true
	if EmberMapTransition.return_from_dungeon(tree, progress) == OK:
		if not progress.archive_dungeon_run():
			push_warning("Ember dungeon: the finished slot could not be archived.")
		tree.paused = false
	else:
		_leaving = false
		tree.paused = false
		_status.text = "Не удалось вернуться на исходную карту. Открой итоги и попробуй снова."


func _exit_ready() -> bool:
	if not expedition:
		return cleared_count == Layout.BATTLE_STAGES.size()
	return plan.required.all(func(slot: int) -> bool: return _defeated_rooms.has(slot))


func _exploration_right_top() -> float:
	return _minimap.get_global_rect().end.y + 12.0 if is_instance_valid(_minimap) else 0.0


func _install_cartography() -> void:
	if not is_instance_valid(_journey):
		return
	_journey.build_floor_map = _build_atlas_page
	_minimap = PanelContainer.new()
	_minimap.name = "DungeonMinimap"
	_minimap.theme = StoryArt.theme_resource()
	_minimap.add_theme_stylebox_override("panel", StoryArt.surface(Color("f4e3c9f5"), StoryArt.GOLD, 14, 8))
	var column := VBoxContainer.new()
	_minimap.add_child(column)
	var title := Button.new()
	title.text = "Карта этажа · M"
	title.tooltip_text = "Открыть карту этажа · M / L3"
	title.theme_type_variation = &"JournalLink"
	title.focus_mode = Control.FOCUS_NONE
	title.pressed.connect(_journey.open_page.bind(&"floor_map"))
	column.add_child(title)
	var map := AtlasView.new()
	map.is_mini = true
	map.atlas = _atlas
	map.custom_minimum_size = Vector2(188, 144)
	column.add_child(map)
	$CanvasLayer.add_child(_minimap)
	_minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_minimap.offset_left = -228.0
	_minimap.offset_right = -24.0
	_minimap.offset_top = 18.0
	_journey.visibility_changed.connect(func(): _minimap.visible = not _journey.visible and not _progress().combat_party_locked)


func _build_atlas_page() -> Dictionary:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 7)
	page.add_child(toolbar)
	var title := Label.new()
	title.text = "Этаж %d из %d" % [floor_number, floor_count]
	if _dressing != null:
		title.text += " · " + str(_dressing.profile.title)
	StoryArt.heading(title, 23)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(title)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", StoryArt.surface(StoryArt.PAPER, StoryArt.GOLD, 14, 7))
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(frame)
	var chart := AtlasView.new()
	chart.name = "DungeonAtlasCanvas"
	chart.atlas = _atlas
	chart.custom_minimum_size = Vector2(320, 220)
	frame.add_child(chart)
	var center := Button.new()
	center.text = "К отряду"
	center.theme_type_variation = &"JournalPrimary"
	center.pressed.connect(chart.center_on_party)
	toolbar.add_child(center)
	for step in [0.84, 1.19]:
		var zoom := Button.new()
		zoom.text = "−" if step < 1.0 else "+"
		zoom.tooltip_text = "Уменьшить карту" if step < 1.0 else "Увеличить карту"
		zoom.pressed.connect(chart.zoom_by.bind(step))
		toolbar.add_child(zoom)
	var legend := Label.new()
	legend.text = "Посещено · зелёный   /   Обнаружено · песочный   /   ▯ дверь   /   ▰ сундук   /   └ переход   /   ◆ привал, припасы или механизм"
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(legend)
	return {"page": page, "canvas": chart, "focus": center}


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if not is_instance_valid(_player):
		return
	if is_instance_valid(_minimap):
		_minimap.visible = not _progress().combat_party_locked and not _journey.is_open()
	if _progress().combat_party_locked:
		return
	_location_sample_time += dt
	if _location_sample_time < 0.075:
		return
	_location_sample_time = 0.0
	_sample_expedition_room()


func _sample_expedition_room(force := false) -> void:
	if not is_inside_tree() or not is_instance_valid(_player) or not _player.is_inside_tree():
		return
	var local: Vector3 = $Map.to_local(_player.global_position)
	var forward: Vector3 = $Map.global_basis.inverse() * _player.interaction_forward()
	var slot := _atlas.observe(Vector2(local.x, local.z), Vector2(forward.x, forward.z).normalized(), force)
	if slot != _current_room:
		_current_room = slot
		_update_status()

func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	return material

func _add_box_mesh(parent: Node3D, at: Vector3, size: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	node.mesh = mesh
	node.position = at
	parent.add_child(node)
	return node

func _add_shape(parent: CollisionObject3D, at: Vector3, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	collider.position = at
	parent.add_child(collider)

func _add_label(parent: Node3D, at: Vector3, title: String, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = title
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 38
	label.outline_size = 12
	label.pixel_size = 0.007
	label.modulate = color
	label.position = at
	label.visibility_range_end = 21.0
	parent.add_child(label)
	return label
