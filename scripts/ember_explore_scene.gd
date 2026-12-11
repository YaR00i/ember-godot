extends Node3D
## Shared play controller for authored exploration scenes; no scene owns a second runtime.

const MechanismCircuit := preload("res://scripts/ember_mechanism_circuit.gd")
const PartyFollowers := preload("res://scripts/ember_party_followers.gd")
const WorldItem := preload("res://scripts/ember_world_item_3d.gd")
const VictoryReceiptUI := preload("res://scripts/ember_victory_receipt_ui.gd")
const StorybookHud := preload("res://scripts/ember_explore_storybook_hud.gd")
const Storybook := preload("res://scripts/ember_storybook_ui.gd")
const JourneyMenu := preload("res://scripts/ember_airy_journey_menu.gd")
const InteractionFocus := preload("res://scripts/ember_interaction_focus.gd")
const FishingSession := preload("res://scripts/ember_fishing_session.gd")
const FishingHud := preload("res://scripts/ember_fishing_hud.gd")
const FishingTools := preload("res://scripts/ember_fishing_tools.gd")
const AudioRuntime := preload("res://scripts/audio/ember_audio_runtime.gd")
const AudioWorkshop := preload("res://scripts/audio/ember_audio_workshop.gd")

static var _storybook_enabled := false
static var _last_hud_map := ""

@export var map_id := EmberMapTransition.DEFAULT_MAP_ID
@export var starting_controlled_hero := ""
@export var authored_follow_camera: Camera3D
@export var camera_test_keys := true
@export var player_debug_damage := 0.0
@export var recovery_floor_y := -256.0
@export var fishing_requires_zone := false

@onready var _hud: Label = $CanvasLayer/Gate
@onready var _map: EmberMapLoader = $Map

var _player: EmberPlayer
var _audio_service: Node3D
var _fishing: FishingSession
var _interaction_ui: EmberInteractionUi
var _inventory_ui: EmberInventoryUi
var _quest_journal_ui: EmberQuestJournalUi
var _pause_ui: EmberExplorePauseMenu
var _journey: JourneyMenu
var _storybook_hud: StorybookHud
var _storybook_gate_visible := true
var _storybook_party_button_index := -1
var _exploration_diagnostics := false
var _interaction_focus: InteractionFocus
var _party_followers
var _party_mode_button: Button
var _shadow_acc := 0.0
var _last_shadow_at := Vector3(INF, INF, INF)
var _arrival_guard_region := ""
var _world_item_records: Dictionary = {}
var _world_item_placements: Dictionary = {}
var _reloading_mechanisms := false
var _victory_receipt_ui: VictoryReceiptUI


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var progress := _progress()
	if progress:
		var restore_scene := progress.start_scene_path_for(scene_file_path)
		if not restore_scene.is_empty():
			_resume_saved_scene.call_deferred(restore_scene)
			return
	_prepare_world()


func _resume_saved_scene(path: String) -> void:
	if get_tree().change_scene_to_file(path) != OK:
		_prepare_world()


func _prepare_world() -> void:
	var progress := _progress()
	var ts := _map.imported_tile_size if _map.imported_tile_size > 0.0 else 16.0
	_map.refresh_region_runtime()
	_map.apply_world_light(EmberMapTransition.test_world_light if EmberMapTransition.test_mode(progress) else EmberLights.MAP_LIGHT)
	_add_interaction_ui()
	_add_inventory_ui()
	_add_quest_journal_ui()
	_add_pause_ui()
	var keep_return_leader := EmberMapTransition.consume_dungeon_return_leader(map_id)
	if progress and not starting_controlled_hero.is_empty() and not keep_return_leader:
		progress.set_exploration_leader(starting_controlled_hero)
	_spawn_player(ts)
	if map_id == "coastal_house_interior" and "--mira-motion-trial" in OS.get_cmdline_user_args():
		_install_mira_trial_visual()
	var incoming_cargo := EmberMapTransition.consume_cargo(map_id)
	if progress: progress.adopt_carried_items(incoming_cargo, map_id, _player.global_position)
	if progress:
		progress.progress_changed.connect(_refresh_world_items)
		_refresh_world_items()
	_add_party_followers(ts)
	_audio_service = AudioRuntime.install(self)
	if not has_node("IslandAudio"): _audio_service.track(_player, _player.camera_rig.view_camera())
	_install_fishing()
	if "--legacy-menu" not in OS.get_cmdline_user_args():
		_add_journey_menu()
	if progress: progress.exploration_leader_changed.connect(_rebind_carried_world_items)
	_restore_carried_world_items()
	var basement_view := preload("res://scripts/ember_basement_view.gd")
	var basement := _map.get_node_or_null(basement_view.BRANCH_PATH) as Node3D
	if basement != null and basement.has_meta(basement_view.FLOOR_META):
		var floor_y: float = basement.get_meta(basement_view.FLOOR_META)
		recovery_floor_y = minf(recovery_floor_y, basement.to_global(Vector3.UP * floor_y).y - ts)
	var recovery := preload("res://scripts/ember_world_recovery.gd").new()
	recovery.name = "WorldRecovery"
	recovery.floor_y = recovery_floor_y
	recovery.character_return = _recover_fallen_character
	add_child(recovery)
	_map.set_physics_activity_source(recovery)
	var focus := InteractionFocus.new()
	focus.name = "InteractionFocus"
	focus.player = _player
	add_child(focus)
	_interaction_focus = focus
	focus.set_badge_enabled(not _storybook_enabled)
	var tracker := preload("res://scripts/ember_quest_tracker_ui.gd").new()
	tracker.name = "QuestTrackerUI"
	tracker.progress_state = progress
	$CanvasLayer.add_child(tracker)
	_player.quest_tracker_ui = tracker
	_interaction_ui.combat_reward_granted.connect(tracker.show_combat_reward)
	var journal := _player.quest_journal_ui
	journal.visibility_changed.connect(func(): tracker.visible = not journal.is_open())
	if is_instance_valid(_journey):
		_install_storybook_hud()
		_set_exploration_diagnostics("--explore-hud-diagnostics" in OS.get_cmdline_user_args())
	elif _storybook_enabled:
		_apply_storybook_ui(true)
	_resume_combat_return_action()
	_map.refresh_cutaway_runtime()
	_add_benchmark_overlay()
	_hud.text = _play_text()
	if progress and not incoming_cargo.is_empty(): progress.save_autosave()
	# Scene setup may include chunk hydration and party presentation. Start the
	# short anti-bounce window from the usable arrival frame, not from the first
	# spawn lookup before that work.
	if not _arrival_guard_region.is_empty():
		EmberMapTransition.guard_arrival(_arrival_guard_region)


func _install_mira_trial_visual() -> void:
	_player._ensure_mira_visual()


func _physics_process(dt: float) -> void:
	if _player == null:
		return
	if is_instance_valid(_audio_service) and not has_node("IslandAudio"):
		_audio_service.track(_player, _player.camera_rig.view_camera())
	_shadow_acc += dt
	if _shadow_acc < 0.35:
		return
	_shadow_acc = 0.0
	var pos := _player.global_position
	if pos.distance_squared_to(_last_shadow_at) < 256.0:
		return
	_last_shadow_at = pos
	_map.refresh_omni_shadow_focus(pos)


func _input(event: InputEvent) -> void:
	if _progress() != null and _progress().combat_party_locked: return
	# World party control belongs to the scene, not to a particular hero model.
	# Handling physical Tab here also makes it independent of focused HUD nodes.
	if not event is InputEventKey or not is_instance_valid(_player):
		return
	var key := event as InputEventKey
	if (
		key.pressed
		and not key.echo
		and key.physical_keycode == KEY_TAB
	):
		if is_instance_valid(_fishing) and _fishing.is_active(): _fishing.stop()
		if _player._ui_blocks_movement(): return
		_player.cycle_controlled_hero()
		get_viewport().set_input_as_handled()


func _spawn_player(ts: float) -> void:
	var progress := _progress()
	var player := EmberPlayer.new()
	player.name = "Player"
	player.tile_size = ts
	player.interact_hud = _hud
	player.interaction_ui = _interaction_ui
	player.inventory_ui = _inventory_ui
	player.quest_journal_ui = _quest_journal_ui
	player.pause_ui = _pause_ui
	player.progress_state = progress
	player.debug_damage_amount = maxf(0.0, player_debug_damage)
	player.respawn_requested.connect(_respawn_player)
	var spawn_lift := Vector3.UP * 6.0 * ts / 16.0
	var target_region := EmberMapTransition.consume_spawn_region(map_id)
	var saved_spawn: Variant = (
		progress.consume_saved_spawn(map_id, ts)
		if progress and target_region.is_empty()
		else null
	)
	if not target_region.is_empty():
		player.position = _map.region_world(target_region) + spawn_lift
		var arrival := _map.find_region(target_region)
		if arrival != null and arrival.kind == "arrival":
			player.face_direction(-arrival.global_basis.z)
		_arrival_guard_region = target_region
	elif saved_spawn is Vector3:
		player.position = _recover_companion_spawn(saved_spawn, progress.flags)
		var occupied := _map.occupying_region_id(player.position, ["trigger", "teleport"])
		if not occupied.is_empty():
			EmberMapTransition.guard_arrival(occupied)
			_arrival_guard_region = occupied
	else:
		player.position = _map.spawn_world() + spawn_lift
	player.position = _map.safe_spawn_world(player.position)
	add_child(player)
	_player = player
	_pause_ui.player = player
	if progress:
		progress.set_world_context(map_id, player, ts)
	_map.refresh_omni_shadow_focus(player.global_position)
	_last_shadow_at = player.global_position
	var cam := EmberFollowCamera.new()
	cam.name = "FollowCamera"
	cam.camera_test_keys = camera_test_keys
	cam.target = player
	cam.occlusion_map = _map
	cam.close_polar_angle = _map.camera_close_polar
	cam.apply_exploration_framing(_map.camera_fov, _map.camera_distance, _map.camera_polar, _map.imported_tile_size, _map.camera_min_zoom)
	cam.yaw = _map.camera_yaw
	cam.look_height = _map.camera_look_height
	cam.cam_near = _map.camera_near
	cam.cam_far = _map.play_camera_far()
	cam.authored_camera = authored_follow_camera
	if is_instance_valid(authored_follow_camera):
		cam.authored_anchor = _map.spawn_world() + spawn_lift
	add_child(cam)
	player.camera_rig = cam
	_map.bind_authored_terrain_actor(player, cam.view_camera())


func _recover_companion_spawn(point: Vector3, flags: Dictionary) -> Vector3:
	var circuits := get_tree().get_nodes_in_group(MechanismCircuit.COMPANION_RECOVERY_GROUP)
	var visited: Array[Vector3] = [point]
	for pass_index in range(circuits.size() + 1):
		var recovered := point
		for circuit in circuits:
			if is_ancestor_of(circuit):
				recovered = circuit.companion_recovery_position(point, flags)
				if recovered != point:
					break
		if recovered == point:
			return point
		if recovered in visited:
			return _map.spawn_world()
		visited.append(recovered)
		point = recovered
	return _map.spawn_world()


func _respawn_player() -> void:
	if not is_instance_valid(_player) or not _player.is_defeated():
		return
	if is_instance_valid(_interaction_ui):
		_interaction_ui.close()
	if is_instance_valid(_inventory_ui):
		_inventory_ui.close()
	if is_instance_valid(_quest_journal_ui):
		_quest_journal_ui.close()
	_player.global_position = _map.spawn_world() + Vector3.UP * 6.0 * _map.imported_tile_size / 16.0
	_player.velocity = Vector3.ZERO
	var occupied := _map.occupying_region_id(_player.global_position, ["trigger", "teleport"])
	if not occupied.is_empty():
		EmberMapTransition.guard_arrival(occupied)
	var progress := _progress()
	if progress:
		progress.set_world_context(map_id, _player, _player.tile_size)
		progress.respawn_member(_player.controlled_hero_id)
	_player.complete_respawn()
	if is_instance_valid(_party_followers):
		_party_followers.reset_to_leader()
	_map.refresh_omni_shadow_focus(_player.global_position)
	_last_shadow_at = _player.global_position

func _recover_fallen_character(body: CharacterBody3D) -> void:
	# Technical recovery is not defeat/respawn: HP, inventory and quest flags stay.
	if body.has_meta("ember_carried_item"):
		var held: WeakRef = body.get_meta("ember_carried_item")
		if is_instance_valid(held.get_ref()): held.get_ref().recover_from_void()
	body.global_position = _map.spawn_world() + Vector3.UP * 6.0 * _map.imported_tile_size / 16.0
	body.velocity = Vector3.ZERO
	if body == _player:
		_player._cancel_step()
		if is_instance_valid(_party_followers): _party_followers.reset_to_leader()


func _add_interaction_ui() -> void:
	var ui := EmberInteractionUi.new()
	ui.name = "InteractionUI"
	$CanvasLayer.add_child(ui)
	_interaction_ui = ui


func _resume_combat_return_action(receipt := {}) -> void:
	var action_id := EmberCombatTransition.consume_return_action()
	var loot := EmberCombatTransition.consume_return_rewards()
	if not receipt.is_empty():
		if not is_instance_valid(_victory_receipt_ui):
			_victory_receipt_ui = VictoryReceiptUI.new()
			_victory_receipt_ui.name = "VictoryReceipt"
			_victory_receipt_ui.blocked = _victory_receipt_blocked
			_victory_receipt_ui.occupied_top = _exploration_right_top
			if is_instance_valid(_journey) and _journey.build_floor_map.is_valid():
				_journey.skip_receipt_with_map_stick = _victory_receipt_ui.try_skip_animation
				_victory_receipt_ui.pad_controls_map = true
			$CanvasLayer.add_child(_victory_receipt_ui)
		_victory_receipt_ui.present(receipt)
	elif not loot.is_empty():
		_player.quest_tracker_ui.show_combat_rewards(loot)
	if not action_id.is_empty():
		_interaction_ui.call_deferred("activate_script", action_id, true)


func _exploration_right_top() -> float:
	return 0.0


func _victory_receipt_blocked() -> bool:
	return (
		get_tree().paused or _inventory_ui.is_open() or _pause_ui.is_open()
		or _quest_journal_ui.is_open() or _interaction_ui.is_open()
	)


func _add_inventory_ui() -> void:
	var ui := EmberInventoryUi.new()
	ui.name = "InventoryUI"
	$CanvasLayer.add_child(ui)
	_inventory_ui = ui
	ui.script_requested.connect(func(id: String) -> void:
		ui.close()
		_interaction_ui.activate_script(id))
	ui.drop_requested.connect(func(id: String) -> void:
		ui.show_item_feedback(_drop_inventory_item(id)))


func _drop_inventory_item(item_id: String) -> String:
	if not is_instance_valid(_player):
		return "Сейчас нельзя выбросить предмет"
	var at := _player.global_position - _player.global_basis.z * 8.0 + Vector3.UP * 8.0
	var query := PhysicsRayQueryParameters3D.create(at+Vector3.UP*8.0,at-Vector3.UP*128.0,1)
	if _player.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		return "Здесь нет поверхности, на которую можно положить предмет"
	var result := _progress().drop_inventory_item(item_id,map_id,at)
	return "Предмет выброшен рядом" if result.ok else "Не удалось выбросить предмет"


func _refresh_world_items() -> void:
	if not is_inside_tree(): return
	var progress := _progress()
	if progress == null or not is_inside_tree(): return
	var restored := not is_same(_world_item_records,progress.world_items)
	_world_item_records = progress.world_items
	var existing := {}
	for body in get_tree().get_nodes_in_group("ember_world_item_bodies"):
		if not is_ancestor_of(body) or body.is_queued_for_deletion(): continue
		if body.authored_pickup:
			body.map_id = map_id
			_world_item_placements[body.pickup_id] = body.placement_settings()
		body.register_authored_item()
		body.refresh_availability()
		existing[body.pickup_id] = body
		if restored or int(progress.world_items.get(body.pickup_id,{}).get("count",0)) <= 0:
			body.restore_progress()
	for id in _world_item_placements:
		var source: Dictionary = _world_item_placements[id]
		progress.ensure_authored_item(id,str(source.itemId),map_id,source.transform)
	for id in progress.world_items:
		var row: Dictionary = progress.world_items[id]
		if row.mapId != map_id or int(row.count) <= 0 or existing.has(id): continue
		var item := EmberItemCatalog.definition(str(row.itemId))
		if str(item.get("worldScene","")).is_empty(): continue
		var body := WorldItem.new()
		body.name = str(id).validate_node_name()
		body.pickup_id = id
		body.item_id = row.itemId
		body.map_id = map_id
		var placement: Dictionary = _world_item_placements.get(id,{})
		body.authored_pickup = not placement.is_empty()
		body.available_flag_id = str(placement.get("availableFlagId",""))
		body.carryable = bool(placement.get("carryable", item.get("worldCarryable", false)))
		body.start_quest_id = str(placement.get("startQuestId", ""))
		body.pushable = bool(placement.get("pushable", false))
		body.item_mass = float(placement.get("itemMass", 0.25))
		body.visual_size = float(placement.get("visualSize", 16.0))
		body.return_radius = float(placement.get("returnRadius", 0.0))
		body.breakable = bool(placement.get("breakable", false))
		body.break_effect = placement.get("breakEffect") as PackedScene
		body.break_impact_speed = float(placement.get("breakImpactSpeed",36.0))
		body.throw_damage = int(placement.get("throwDamage",8))
		body.apply_portable_settings(row.get("physical", {}))
		if not placement.is_empty(): body.transform = global_transform.affine_inverse()*placement.transform
		else:
			var origin := WorldItem.Records.vector(row.position)
			if origin.y < recovery_floor_y: origin = _map.spawn_world() + Vector3.UP * 6.0
			body.transform = global_transform.affine_inverse() * Transform3D(Basis.from_euler(WorldItem.Records.vector(row.rotation)), origin)
		body.progress_state = progress
		add_child(body)
	_restore_carried_world_items()

func _rebind_carried_world_items(_hero_id: String) -> void:
	var progress := _progress()
	if progress == null or progress.combat_party_locked: return
	var held: Array[Dictionary] = []
	for body in get_tree().get_nodes_in_group("ember_world_item_bodies"):
		if not is_ancestor_of(body) or body.is_queued_for_deletion() or not body.is_carried() or body.combat_suspended: continue
		held.append({"body":body,"hero":str(progress.world_items.get(body.pickup_id, {}).get("carrierHeroId", ""))})
	# Player/follower presentation has already switched. Free all occupied sockets
	# before restoring by stable hero identity (also handles two carriers swapping).
	for entry in held: entry.body.restore_carrier(null)
	for entry in held:
		if entry.hero in progress.active_hero_ids:
			progress.world_items[entry.body.pickup_id]["carrierHeroId"] = entry.hero
	_restore_carried_world_items()

func _restore_carried_world_items() -> void:
	if _player == null: return
	var progress := _progress()
	if progress == null or progress.combat_party_locked: return
	var actors: Dictionary = _party_followers.combat_world_actors() if is_instance_valid(_party_followers) else {}
	actors[_player.controlled_hero_id] = _player
	for body in get_tree().get_nodes_in_group("ember_world_item_bodies"):
		if not is_ancestor_of(body) or body.is_queued_for_deletion() or body.is_carried() or body.combat_suspended: continue
		var row: Dictionary = progress.world_items.get(body.pickup_id, {})
		var actor := actors.get(str(row.get("carrierHeroId", ""))) as Node3D
		if actor != null and str(row.get("mapId", "")) == map_id: body.restore_carrier(actor)


func _add_quest_journal_ui() -> void:
	var ui := EmberQuestJournalUi.new()
	ui.name = "QuestJournalUI"
	ui.progress_state = _progress()
	$CanvasLayer.add_child(ui)
	_quest_journal_ui = ui


func _add_pause_ui() -> void:
	var ui := EmberExplorePauseMenu.new()
	ui.name = "ExplorePauseUI"
	ui.progress_state = _progress()
	ui.map_display_name = map_id
	ui.map_loader = _map
	ui.blockers = [_interaction_ui, _inventory_ui, _quest_journal_ui]
	if not _resettable_mechanisms().is_empty():
		ui.reset_mechanisms = _reset_mechanisms
	$CanvasLayer.add_child(ui)
	_pause_ui = ui
	ui.storybook_toggled.connect(_apply_storybook_ui)


func _install_fishing() -> void:
	var water := get_node_or_null("ConnectedWater")
	if water == null or not water.get("nature_water_enabled"): return
	_fishing = FishingSession.new()
	_fishing.name = "FishingSession"
	_fishing.player = _player
	_fishing.progress = _progress()
	_fishing.water = water
	_fishing.require_zone = fishing_requires_zone
	_fishing.can_open = func() -> bool:
		return not _interaction_ui.is_open() and not _pause_ui.is_open() \
			and not _inventory_ui.is_open() and not _quest_journal_ui.is_open() \
			and (not is_instance_valid(_journey) or not _journey.is_open())
	_fishing.phase_changed.connect(func(phase: String): _player.fishing_active = not phase.is_empty())
	_fishing.progress.exploration_leader_changed.connect(func(_id: String): _fishing.stop())
	add_child(_fishing)
	var hud := FishingHud.new()
	hud.name = "FishingHUD"
	hud.session = _fishing
	$CanvasLayer.add_child(hud)


func _add_journey_menu() -> void:
	_journey = JourneyMenu.new()
	_journey.name = "AiryJourney"
	_journey.progress = _progress()
	_journey.pause_owner = _pause_ui
	_journey.journal = _quest_journal_ui
	_journey.can_open = func() -> bool:
		if is_instance_valid(_fishing) and _fishing.is_active(): _fishing.stop()
		return is_instance_valid(_player) and not _player._ui_blocks_movement()
	_journey.fishing_controls_enabled = is_instance_valid(_fishing)
	_journey.keep_fishing_input = func(event: InputEvent) -> bool:
		return is_instance_valid(_fishing) and _fishing.is_active() and event is InputEventKey \
			and event.physical_keycode == KEY_ESCAPE
	_journey.drop_item = _drop_inventory_item
	_journey.run_options = _mount_exploration_tools
	_journey.script_requested.connect(func(id: String) -> void: _interaction_ui.activate_script(id))
	$CanvasLayer.add_child(_journey)
	_pause_ui.attach_journey(_journey.open_page.bind(&"system"))
	_player.journey_menu_active = true
	var saved_scale := float(_journey.progress.ui_preference("scale", 0.0))
	if saved_scale in [1.0, 1.25]:
		get_tree().root.content_scale_factor = saved_scale
	JourneyMenu.Art.warm_journey_art.call_deferred()


func _mount_exploration_tools(parent: VBoxContainer) -> void:
	var diagnostics := CheckButton.new()
	diagnostics.text = "Диагностика исследования"
	diagnostics.button_pressed = _exploration_diagnostics
	diagnostics.toggled.connect(_set_exploration_diagnostics)
	parent.add_child(diagnostics)
	if OS.is_debug_build() and is_instance_valid(_fishing): FishingTools.mount(parent, _fishing)
	if OS.is_debug_build(): AudioWorkshop.mount(parent, self)
	if has_method("mount_journey_run_options"):
		call("mount_journey_run_options", parent)


func _set_exploration_diagnostics(enabled: bool) -> void:
	_exploration_diagnostics = enabled
	_hud.visible = enabled
	_pause_ui.set_exploration_shortcut_visible(enabled)
	_party_mode_button.visible = enabled
	_player.set_exploration_diagnostics(enabled)
	if is_instance_valid(_player.camera_rig):
		var camera_overlay := _player.camera_rig.camera_test_overlay()
		if camera_overlay != null:
			camera_overlay.visible = enabled
	if is_instance_valid(_party_followers):
		_party_followers.set_exploration_diagnostics(enabled)
	for civilian in get_tree().get_nodes_in_group("ember_civilian_activity"):
		if is_ancestor_of(civilian):
			civilian.set_exploration_diagnostics(enabled)
	_interaction_focus.set_badge_enabled(false)


func _install_storybook_hud() -> void:
	_storybook_gate_visible = _hud.visible
	_storybook_hud = StorybookHud.new()
	_storybook_hud.name = "ExploreStorybookHUD"
	_storybook_hud.progress = _progress()
	_storybook_hud.player = _player
	_storybook_hud.fishing = _fishing
	_storybook_hud.location_title = _pause_ui.journey_location()
	_storybook_hud.show_arrival = _last_hud_map != map_id
	_last_hud_map = map_id
	if is_instance_valid(_journey):
		_storybook_hud.open_party = _journey.open_page.bind(&"party")
		_storybook_hud.open_menu = _journey.open_page.bind(&"system")
		_storybook_hud.open_bag = _journey.open_page.bind(&"bag")
		_storybook_hud.open_journal = _journey.open_page.bind(&"journal")
		_storybook_hud.menu_is_open = _journey.is_open
	else:
		_storybook_hud.open_menu = _pause_ui.open_menu
		_storybook_hud.open_bag = _inventory_ui.open
		_storybook_hud.open_journal = _quest_journal_ui.open
		_storybook_hud.menu_is_open = func(): return _pause_ui.is_open() or _inventory_ui.is_open() or _quest_journal_ui.is_open()
	$CanvasLayer.add_child(_storybook_hud)
	$CanvasLayer.move_child(_storybook_hud, _inventory_ui.get_index())
	$CanvasLayer.visibility_changed.connect(func():
		if not $CanvasLayer.visible and is_instance_valid(_storybook_hud):
			_storybook_hud.clear_world_transients())
	if is_instance_valid(_journey):
		_journey.input_device_changed.connect(_storybook_hud.set_input_device)
	var tracker := _player.quest_tracker_ui
	tracker.adventure_changed.connect(_storybook_hud.set_adventure)
	tracker.notice_requested.connect(_storybook_hud.notice)
	tracker.use_storybook_presentation(true)


func _apply_storybook_ui(enabled: bool) -> void:
	_storybook_enabled = enabled
	if not enabled and _storybook_hud == null:
		return
	if enabled and _storybook_hud == null:
		_install_storybook_hud()
		_storybook_party_button_index = _party_mode_button.get_index()
	if _storybook_hud != null:
		_storybook_hud.set_enabled(enabled)
	_player.quest_tracker_ui.use_storybook_presentation(enabled)
	_inventory_ui.set_storybook(enabled)
	_pause_ui.set_storybook(enabled)
	_hud.visible = not enabled and _storybook_gate_visible
	_party_mode_button.theme = Storybook.theme_resource() if enabled else null
	$CanvasLayer.move_child(_party_mode_button, _interaction_ui.get_index() if enabled else _storybook_party_button_index)
	if _interaction_focus != null:
		_interaction_focus.set_badge_enabled(not enabled)


func _resettable_mechanisms() -> Array[Node]:
	var circuits: Array[Node] = []
	for circuit in get_tree().get_nodes_in_group(MechanismCircuit.RESET_GROUP):
		if is_ancestor_of(circuit):
			circuits.append(circuit)
	return circuits


func _reset_mechanisms() -> Error:
	var state := _progress()
	var tree := get_tree()
	if state == null or state.combat_party_locked or tree.current_scene != self:
		return ERR_UNAVAILABLE
	var circuits := _resettable_mechanisms()
	if circuits.is_empty():
		return ERR_UNAVAILABLE
	var scene := load(scene_file_path) as PackedScene
	if scene == null or not scene.can_instantiate():
		return ERR_CANT_CREATE
	var flag_keys := PackedStringArray()
	var pickup_ids := PackedStringArray()
	var returned_items := {}
	for circuit in circuits:
		for component in circuit.components():
			if component.kind != "socket": continue
			var item_id := str(state.flags.get(circuit.socket_flag_key(component.component_id), ""))
			if not item_id.is_empty(): returned_items[item_id] = int(returned_items.get(item_id, 0)) + 1
		flag_keys.append_array(circuit.reset_flag_keys())
		pickup_ids.append_array(circuit.reset_pickup_ids)

	var inventory_after: Dictionary = {}
	if not returned_items.is_empty():
		var exchange := state.preview_exchange({}, returned_items)
		if not exchange.ok: return ERR_CANT_ACQUIRE_RESOURCE
		inventory_after = exchange.inventory

	# Keep other live pickups. The old scene exits synchronously and the new
	# one binds its mechanisms later, so only clear records after acceptance.
	state.capture_world_items()
	_reloading_mechanisms = true
	var result := tree.change_scene_to_packed(scene)
	if result != OK:
		_reloading_mechanisms = false
		return result
	if not returned_items.is_empty():
		state.inventory = inventory_after
	for key in flag_keys:
		state.flags.erase(key)
	for id in pickup_ids:
		state.world_items.erase(id)
	tree.scene_changed.connect(state.save_autosave, CONNECT_ONE_SHOT)
	tree.paused = false
	return OK


func _add_party_followers(ts: float) -> void:
	var followers := PartyFollowers.new()
	followers.name = "PartyFollowers"
	followers.leader = _player
	followers.progress_state = _progress()
	followers.tile_size = ts
	followers.mode_changed.connect(_on_party_follow_mode_changed)
	add_child(followers)
	_party_followers = followers
	_player.party_followers = followers

	var button := Button.new()
	button.name = "PartyFollowModeButton"
	button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	button.offset_left = -274
	button.offset_top = 70
	button.offset_right = -18
	button.offset_bottom = 112
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.tooltip_text = "T: формация с живым перестроением / точный след паровозиком"
	button.pressed.connect(followers.toggle_mode)
	$CanvasLayer.add_child(button)
	_party_mode_button = button
	_on_party_follow_mode_changed(followers.mode, followers.mode_label())


func _on_party_follow_mode_changed(_mode: String, label: String) -> void:
	if _party_mode_button != null:
		_party_mode_button.text = "Отряд: %s · T" % label


func _add_benchmark_overlay() -> void:
	var overlay := EmberBenchmarkOverlay.new()
	overlay.name = "LightingBenchmark"
	overlay.map = _map
	$CanvasLayer.add_child(overlay)


func _play_text() -> String:
	return "\n".join([
		"Ember Godot — %s" % map_id,
		"Пропы в сцене. Reimport из пака затирает сдвиги.",
		"WASD ходить/толкать · Tab герой · F действие · G бросить · I сумка · Q задания · T строй отряда · Esc меню · RMB yaw камеры · F2 геометрия · Shift+F2 LOD · F3/F4 тест света",
	])


func _exit_tree() -> void:
	if Engine.is_editor_hint() or _player == null or _reloading_mechanisms:
		return
	var progress := _progress()
	if progress and not progress.has_pending_spawn_restore():
		progress.save_autosave()


func _progress() -> EmberExploreState:
	return get_node_or_null("/root/EmberExploreProgress") as EmberExploreState if is_inside_tree() else null
