extends Node3D
const FieldGeometry = preload("res://scripts/ember_field_geometry.gd")
const MechanismGeometry = preload("res://scripts/ember_mechanism_role_geometry.gd")
const NativeWater = preload("res://addons/ember_import/ember_native_watercourse.gd")
const Storybook := preload("res://scripts/ember_storybook_ui.gd")
const OBJECT_ENTRIES := &"ember_field_battle_entries"
const MAX_WADING_DEPTH_M := 0.45
## Presentation host for the existing combat shell. The world keeps its floor;
## CombatTransition and ExploreState retain all results, loot and saves.

signal battle_returned(victory: bool)
var victory_receipt := {}
var _closing_damage := ""

@export var encounter_id := "shore_boar"
@export var field_corner := Vector3(-304, 12, 256)
@export var field_corner_local := false
## Place roaming actors at contact. Authored puzzle fields use fixed deployment.
@export var deploy_from_world_positions := false
## Unique across the game's maps. An empty ID leaves respawning disabled.
@export var respawn_slot_id := ""
@export_range(1.0, 600.0, 1.0) var respawn_delay_seconds := 20.0
@export var field_respawn_enabled := true
## Empty rules allow spawning immediately, subject to the existing optional area.
@export var spawn_condition: Dictionary = {}
@export_range(0.25, 64.0) var cell_size := 16.0
## Maximum floor height deviation, in cell widths, for fixed deployment.
@export_range(0.125, 1.5, 0.025) var deployment_ground_band := 0.125
@export var unit_visual_scenes: Dictionary = {}
## Authored circuits that take part in this encounter. Bind each circuit once.
@export var mechanism_circuit_paths: Array[NodePath] = []
@export_node_path("MeshInstance3D") var wet_surface_path: NodePath
@export_node_path("Node3D") var dry_leaves_path: NodePath

var battle: Node3D
var battle_seed := 0
## A scenario can lock this encounter until its current stage opens.
var field_enabled := true
## An authored or generated field may carry its exact encounter card directly.
var encounter_override: EmberEncounterResource
## A generated arena may project surface data without altering the shared encounter Resource.
var battlefield_override: EmberBattlefieldResource
var restart_battle_session: Callable
var dungeon_test_context: Callable
var _battle_won := false
var _held: Array[Dictionary] = []
var _camera: Camera3D
var _initiative := "player"
var _entry_attacker_id := ""
var _entry_impact: Variant
var _live_deployment := false
var _camera_size_from := 0.0
var last_error := ""
var presentation_complete := false
var _entry_layer: CanvasLayer
var _entry_cover: ColorRect
var _world_actors: Dictionary = {}
var _reinforcements: Dictionary = {}
var _bindings_ready := false
var _entry_running := false
var _entry_camera: Camera3D
var _camera_from := Transform3D.IDENTITY
var _camera_fov_from := 45.0
var _entry_lens := Vector2.ZERO
var _entry_weight := 0.0
var _arena: EmberCombatGrid3DWorld
var _hud: Control
var _combat_scene: PackedScene
var _world_items: Dictionary={}
var _item_return: Dictionary={}
var _mechanism_circuits := {}
var _entry_retry_at := 0
var _spawn_zone: Area3D
var _spawn_zone_entered := false
var _spawn_zone_flag := ""
var _spawn_condition_met := true
var _field_card: EmberEncounterResource
var _pre_battle_positions := {}
var _exit_camera: Camera3D
var _continuous_return := false

func _ready() -> void:
	if field_corner_local:
		field_corner = to_global(field_corner)
	# Load the existing shell during world preparation, before first contact.
	_combat_scene = load(EmberCombatTransition.COMBAT_SCENE) as PackedScene
	_field_card = encounter_definition()
	var entry := get_node_or_null("BattleEntry") as Area3D
	if entry != null:
		entry.body_entered.connect(_on_entry_body)
	_spawn_zone = get_node_or_null("SpawnZone") as Area3D
	if _spawn_zone != null:
		if not respawn_slot_id.is_empty():
			_spawn_zone_flag = "field_spawn_open." + respawn_slot_id
		_spawn_zone.body_entered.connect(_on_spawn_zone_body)
	if not spawn_condition.is_empty():
		var progress := _progress()
		if progress != null:
			progress.progress_changed.connect(_refresh_spawn_condition)
		_refresh_spawn_condition()


func _on_spawn_zone_body(body: Node3D) -> void:
	if not body is EmberPlayer or _spawn_area_is_open():
		return
	_spawn_zone_entered = true
	var progress := _progress()
	if progress != null and not _spawn_zone_flag.is_empty():
		progress.set_flag(_spawn_zone_flag, true, false)


func field_spawn_is_open() -> bool:
	return field_enabled and _spawn_condition_met and _spawn_area_is_open() \
		and (_field_card == null or _field_card.repeatable or _field_card.can_start(_progress()))


func _spawn_area_is_open() -> bool:
	if _spawn_zone == null:
		return true
	if _spawn_zone_flag.is_empty():
		return _spawn_zone_entered
	var progress := _progress()
	return progress != null and bool(progress.flags.get(_spawn_zone_flag, false))


func _refresh_spawn_condition() -> void:
	var progress := _progress()
	_spawn_condition_met = progress != null and spawn_condition_matches(spawn_condition, progress.flags)


static func spawn_condition_matches(rule: Dictionary, flags: Dictionary) -> bool:
	return EmberQuestCatalog.matches_progress_condition(rule, flags)


func field_member_id(actor: Node, roster: Array[Dictionary]) -> String:
	var template_id: String = actor.combat_unit_id
	var index: int = actor.encounter_member_index
	if index < 0:
		return template_id
	if index >= roster.size() or roster[index].templateId != template_id:
		return ""
	return roster[index].id


func encounter_definition() -> EmberEncounterResource:
	return encounter_override if encounter_override != null else EmberEncounterCatalog.definition(encounter_id)


static func authored_roster_errors(host: Node3D, encounter: EmberEncounterResource) -> Array[String]:
	var roster := encounter.enemy_instances()
	var required := encounter.field_member_indices()
	var assigned := {}
	var indexed := false
	for actor in host.get_children():
		if not "encounter_member_index" in actor or actor.encounter_member_index < 0:
			continue
		indexed = true
		var index: int = actor.encounter_member_index
		if index not in required or roster[index].templateId != actor.combat_unit_id or assigned.has(index):
			return ["%s: расставленные враги больше не совпадают с составом встречи." % host.name]
		assigned[index] = true
	if indexed and assigned.size() != required.size():
		return ["%s: на карте %d участников, в полевом составе %d. Обновите расстановку." % [host.name, assigned.size(), required.size()]]
	return []


func _on_entry_body(body: Node3D) -> void:
	if body is EmberPlayer and Time.get_ticks_msec() >= _entry_retry_at:
		_engage_at_entry.call_deferred()


func _engage_at_entry() -> void:
	if not field_entry_ready():
		return
	for binding in get_tree().get_nodes_in_group(OBJECT_ENTRIES):
		if binding.field_host() == self:
			return
	engage("player")


func field_entry_ready() -> bool:
	var state := _progress()
	var world := get_tree().current_scene
	return (
		field_enabled and state != null and not state.combat_party_locked and world != null
		and battle == null and Time.get_ticks_msec() >= _entry_retry_at
		and (not world.has_method("is_world_preparation_complete") or world.is_world_preparation_complete())
	)

static func with_initiative(state: Dictionary, advantage: String, attacker_id := "") -> Dictionary:
	var result := state.duplicate(true)
	var delayed_team := "hero" if advantage == "enemy" else "enemy"
	var delay := 40.0 if advantage == "rear" else 20.0
	for unit in result.get("units", {}).values():
		if str(unit.get("team", "")) == delayed_team:
			unit["nextAt"] = float(unit.get("nextAt", 0.0)) + delay
	var attacker: Dictionary = result.units.get(attacker_id, {})
	var first_id := preload("res://scripts/prototypes/ember_combat_prototype.gd").current_unit_id(result)
	if not first_id.is_empty() and first_id != attacker_id and int(attacker.get("hp", 0)) > 0:
		attacker["nextAt"] = float(result.units[first_id].nextAt) - 1.0
	var enemy_name := str(attacker.get("name", "Противник"))
	result.log.append({"enemy":"%s атакует первым: преимущество противника." % enemy_name,
		"rear":"Удар со спины: двойное преимущество группы.",
		"player":"Первый удар: преимущество группы."}.get(advantage, "Первый удар: преимущество группы."))
	return result

func engage(advantage := "player", attacker_id := "", impact: Variant = null, attacker: Node = null) -> Error:
	if battle != null or (_progress() != null and _progress().combat_party_locked):
		return ERR_BUSY
	_initiative = advantage
	_entry_attacker_id = attacker_id
	if is_instance_valid(attacker) and attacker.encounter_member_index >= 0:
		var encounter := encounter_definition()
		if encounter != null:
			_entry_attacker_id = field_member_id(attacker, encounter.enemy_instances())
	_entry_impact = impact
	last_error = ""
	var error := EmberCombatTransition.change_scene(get_tree(), encounter_id, _progress(), self)
	if error != OK and last_error.is_empty():
		last_error = EmberCombatTransition.last_start_error
	return error

func _progress() -> EmberExploreState:
	return get_node_or_null("/root/EmberExploreProgress") as EmberExploreState

func begin_in_place(encounter: EmberEncounterResource) -> Error:
	var world := get_tree().current_scene
	if _combat_scene == null:
		last_error = "Боевая сцена недоступна."
		return ERR_UNAVAILABLE
	if world == null or not world.get("_player") is EmberPlayer or battle != null:
		return ERR_UNAVAILABLE
	if not field_spawn_is_open():
		last_error = "Отряд ещё не появился."
		return ERR_UNAVAILABLE
	var roster_errors := authored_roster_errors(self, encounter)
	if not roster_errors.is_empty():
		last_error = roster_errors[0]
		return ERR_INVALID_DATA
	var mechanisms := mechanism_bindings_for(self, encounter, field_corner)
	if mechanisms.size() != mechanism_circuit_paths.size():
		last_error = "Проверь привязки схем механизмов и положение их объектов на поле."
		return ERR_INVALID_DATA
	var leader := world.get("_player") as EmberPlayer
	var footprint := (leader.get_node("Shape") as CollisionShape3D).shape as CapsuleShape3D
	var excluded: Array[RID] = []
	for entry: Dictionary in mechanisms.values():
		for row: Dictionary in entry.snapshot.document.nodes:
			if row.kind != "door" or not entry.snapshot.cells.has(row.id):
				continue
			var door: Node = entry.circuit.component(row.id)
			var target := door.binding(door.target_path) as Node3D
			var body := target as CollisionObject3D
			if body == null and target != null:
				var helper := MechanismGeometry.helper_for(target, row.id)
				if helper != null:
					body = helper.get_node_or_null("Body") as CollisionObject3D
			if body != null:
				excluded.append(body.get_rid())
	var initial := encounter.initial_state({}, 1, _progress().active_hero_ids)
	var roster := encounter.enemy_instances()
	_reinforcements.clear()
	for index in encounter.field_reinforcement_indices:
		var id: String = roster[index].id
		_reinforcements[id] = initial.units[id].cell
	_world_actors = world.get("_party_followers").combat_world_actors()
	_world_actors[leader.controlled_hero_id] = leader
	for enemy in get_tree().get_nodes_in_group("ember_field_enemies"):
		if not is_ancestor_of(enemy):
			continue
		var id := field_member_id(enemy, roster)
		if enemy.encounter_member_index >= 0 and (
			id.is_empty() or _world_actors.has(id) or not enemy.field_ready_for_battle()
		):
			last_error = "Отряд ещё не готов или расстановка отличается от состава встречи."
			return ERR_UNAVAILABLE
		if initial.units.has(id):
			_world_actors[id] = enemy
	for unit_id in _world_actors.keys():
		if not initial.units.has(unit_id):
			_world_actors.erase(unit_id)
	_pre_battle_positions.clear()
	for id in _world_actors:
		if initial.units[id].team == "hero":
			_pre_battle_positions[id] = _world_actors[id].global_position

	_live_deployment = deploy_from_world_positions and mechanisms.is_empty()
	var space := get_world_3d().direct_space_state
	var field := battlefield_override if battlefield_override != null else encounter.battlefield
	var placement: Dictionary
	if _live_deployment:
		# Reserve the controlled hero and the engaged enemies before the followers.
		var positions := {leader.controlled_hero_id: leader.global_position}
		for id: String in initial.units:
			if initial.units[id].team == "enemy" and _world_actors.has(id):
				positions[id] = _world_actors[id].global_position
		for id: String in _world_actors:
			positions[id] = _world_actors[id].global_position
		if positions.size() + _reinforcements.size() == initial.units.size():
			var keep_field_positions := encounter.passage_action != null or field.blocked.has(1)
			placement = FieldGeometry.find_actor_placement(
				space, field_corner, field, footprint, positions, cell_size,
				_reinforcements, keep_field_positions)
	else:
		var enemy_cells: Array[Vector2i] = []
		for unit: Dictionary in initial.units.values():
			if unit.get("team") == "enemy":
				enemy_cells.append(unit.cell)
		placement = FieldGeometry.find_placement(space, field_corner, field,
			footprint, excluded, enemy_cells, _progress().active_hero_ids.size(),
			not mechanisms.is_empty(), cell_size, deployment_ground_band)
	if placement.is_empty():
		last_error = "Рядом нет свободной расстановки для боя."
		return ERR_INVALID_DATA
	var active_corner: Vector3 = placement.corner
	var geometry: Dictionary = placement.geometry
	var projected_passage: Dictionary = initial.get("passageRule", {})
	if encounter.passage_action != null:
		var offset: Vector2i = placement.get("authoredOffset", Vector2i.ZERO)
		var candidates: Array[Vector2i] = []
		for cell in encounter.passage_candidates:
			candidates.append(cell + offset)
		projected_passage.candidates = candidates
		if candidates.is_empty():
			projected_passage.closeCell += offset
			projected_passage.openCell += offset
		var blocks: Dictionary = geometry.get("blocked", {})
		var passages := candidates
		if passages.is_empty():
			passages = [projected_passage.closeCell, projected_passage.openCell]
		for cell: Vector2i in passages:
			if blocks.has(cell):
				last_error = "Клетка перестройки занята физической преградой. Проверьте поле и объекты у проходов."
				return ERR_INVALID_DATA
	var party_slots: Array = placement.get("partySlots", [])
	var actor_cells: Dictionary = placement.get("actorCells", {})
	var ground: float = geometry.ground
	var active_field := placement.get("battlefield", field) as EmberBattlefieldResource
	var combat_root := _combat_scene.instantiate()
	battle = combat_root as Node3D
	var hud := battle.get_node_or_null("CombatHUDLayer/CombatHUD") if battle != null else null
	if hud == null:
		if combat_root != null:
			combat_root.free()
		battle = null
		last_error = "Не удалось открыть интерфейс боя."
		return ERR_INVALID_DATA
	battle.name = "WorldBattle"
	battle.process_mode = Node.PROCESS_MODE_ALWAYS
	_camera = get_viewport().get_camera_3d()
	var occupied := actor_cells.values()
	if occupied.is_empty():
		for unit: Dictionary in initial.units.values():
			occupied.append(unit.cell)
	var item_snapshot := _capture_world_items(active_field, active_corner, geometry.blocked, occupied)
	if not mechanisms.is_empty():
		var snapshots := {}
		for id in mechanisms:
			var entry: Dictionary = mechanisms[id]
			snapshots[id] = entry.snapshot
			_mechanism_circuits[id] = entry.circuit
			entry.circuit.begin_battle_projection(entry.snapshot)
		item_snapshot["mechanisms"] = snapshots
	var camera_rig := leader.camera_rig
	var held_nodes: Array = [leader, world.get("_party_followers"), world.get_node_or_null("CanvasLayer"), camera_rig]
	if is_instance_valid(camera_rig):
		held_nodes.append(camera_rig.camera_test_overlay())
	held_nodes.append_array(get_tree().get_nodes_in_group("ember_field_enemies"))
	for node in held_nodes:
		if not is_instance_valid(node): continue
		_held.append({"node":node, "mode":node.process_mode, "visible":node.get("visible")})
		node.process_mode = Node.PROCESS_MODE_DISABLED
	_hud = hud
	hud.request_fullscreen = false
	hud.entry_transition_active = true
	var scale_factor := cell_size / 1.2
	var label_offsets := {}
	for unit_id in _world_actors:
		var actor: Node3D = _world_actors[unit_id]
		var label := actor.get_node_or_null("Status") as Node3D
		if label == null: label = actor.get_node_or_null("Prompt") as Node3D
		if label != null: label_offsets[unit_id] = label.position.y/scale_factor-0.36
	var cover_map := world.get("_map") as EmberMapLoader
	var painted := painted_surface_cells(cover_map, active_field.width, active_field.height, active_corner, geometry)
	var water_at := _terrain_water_query(cover_map)
	var shallow := _shallow_water_cells(cover_map, active_corner, geometry, water_at)
	var combat_visuals := unit_visual_scenes.duplicate()
	var reinforcement_names := PackedStringArray()
	for member: Dictionary in roster:
		if not _reinforcements.has(member.id):
			continue
		reinforcement_names.append(initial.units[member.id].name)
		var unit := EmberCombatUnitCatalog.resource(member.templateId)
		if (
			not combat_visuals.has(member.templateId) and unit != null and unit.field_profile != null
			and unit.field_profile.visual_scene != null
		):
			combat_visuals[member.templateId] = unit.field_profile.visual_scene
	hud.in_place_context = {"initiative":_initiative, "unitVisuals":combat_visuals,
		"worldItems":item_snapshot,
		"fieldGeometry": geometry, "fieldPartySlots": party_slots, "fieldActorCells": actor_cells,
		"wetCells": _wet_surface_cells(active_field, active_corner, geometry),
		"shallowWaterCells": shallow,
		"waterSurface": water_at,
		"paintedSurfaceCells": painted,
		"surfaceFloor": Callable(world.get("_map"), "surface_floor_sample"),
		"surfacePaint": func(point: Vector3, kind: int) -> float:
			return preload("res://scripts/ember_surface_cover.gd").painted_density_at(cover_map, point, kind),
		"dryLeavesCell": _dry_leaves_cell(active_corner),
		"continuousEntry":true,"worldActorIds":_world_actors.keys(),"labelOffsets":label_offsets,
		"transform":Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*scale_factor),Vector3(active_corner.x,ground-0.32*scale_factor,active_corner.z))}
	# Explicit outcome scripts retain their authored stopping point.
	_continuous_return = encounter.action_for_outcome("victory").is_empty() and mechanisms.is_empty()
	if _continuous_return:
		hud.in_place_context["continuousVictory"] = _present_field_victory
	if not projected_passage.is_empty():
		hud.in_place_context["passageRule"] = projected_passage
	if not reinforcement_names.is_empty():
		hud.in_place_context["reinforcementNames"] = reinforcement_names
	if _live_deployment or battlefield_override != null:
		hud.in_place_context["battlefield"] = active_field
	if battlefield_override != null:
		hud.in_place_context["fieldIntro"] = active_field.preview_intro
	if _live_deployment:
		hud.in_place_context["entryAttacker"] = _entry_attacker_id
		hud.in_place_context["fieldView"] = _camera
		hud.in_place_context["fieldEntryImpact"] = _entry_impact
	var actor_visuals := {}
	for id in _world_actors:
		var actor := _world_actors[id] as Node3D
		var visual: Node = actor
		if actor is EmberPlayer:
			visual = actor.get("_hoshi_visual")
		elif not actor is EmberFieldEnemy:
			visual = actor.get_node_or_null("HeroVisual")
		if is_instance_valid(visual) and visual.has_method("enter_combat_pose"):
			visual.enter_combat_pose()
			actor_visuals[id] = visual
	hud.in_place_context["actorVisuals"] = actor_visuals
	for path in ["Arena/WorldEnvironment", "Arena/CombatKeyLight"]:
		var node := battle.get_node_or_null(path)
		if node != null: node.free()
	(battle.get_node("Arena/CameraRig/CombatCamera3D") as Camera3D).current = false
	presentation_complete = false
	_entry_layer = CanvasLayer.new()
	_entry_layer.layer = 100
	_entry_layer.name = "BattleEntryTransition"
	add_child(_entry_layer)
	_entry_cover = ColorRect.new()
	# Transparent input shield while the existing world remains visible.
	_entry_cover.color = Color(0,0,0,0)
	_entry_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_entry_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	_entry_layer.add_child(_entry_cover)
	_camera_from = _camera.global_transform
	_camera_fov_from = _camera.fov
	_camera_size_from = _camera.size
	_entry_camera = Camera3D.new()
	_entry_camera.name = "BattleEntryCamera"
	_entry_camera.fov = _camera.fov
	_entry_camera.projection = _camera.projection
	_entry_camera.keep_aspect = _camera.keep_aspect
	_entry_camera.size = _camera.size
	_entry_camera.near = _camera.near
	_entry_camera.far = _camera.far
	_entry_camera.cull_mask = _camera.cull_mask
	add_child(_entry_camera)
	_entry_camera.global_transform = _camera_from
	_entry_camera.make_current()
	_bind_authored_terrain_camera(_entry_camera)
	_entry_running = true
	process_priority = 100
	hud.presentation_ready.connect(_settle_into_battle, CONNECT_ONE_SHOT)
	if "burning_leaves" in painted.values():
		preload("res://scripts/ember_surface_cover.gd").set_fire_battle_area(cover_map,
			Rect2(Vector2(active_corner.x, active_corner.z), Vector2(active_field.width, active_field.height) * cell_size))
	_install_visible_battle.call_deferred()
	return OK

func _install_visible_battle() -> void:
	if battle_seed != 0:
		_hud.in_place_context["battleSeed"] = battle_seed
	if restart_battle_session.is_valid():
		_hud.in_place_context["restartBattleSession"] = restart_battle_session
	if dungeon_test_context.is_valid():
		_hud.in_place_context["dungeonTestContext"] = dungeon_test_context
	for entry in _held:
		if is_instance_valid(entry.node) and entry.node is CanvasLayer: entry.node.visible = false
	battle.get_node("CombatHUDLayer").visible = false
	get_tree().current_scene.add_child(battle)

func _settle_into_battle() -> void:
	_arena = battle.get_node("Arena") as EmberCombatGrid3DWorld
	_arena.projected_actor_moved.connect(_sync_world_actor)
	_arena.face_battle_formation()
	for label: Node3D in get_tree().get_nodes_in_group("ember_battle_redundant_labels"):
		if get_tree().current_scene.is_ancestor_of(label):
			_held.append({"node": label, "mode": label.process_mode, "visible": label.visible})
			label.hide()
	for unit_id in _world_actors:
		var actor: Node3D = _world_actors[unit_id]
		for path in ["Status","Prompt"]:
			var label := actor.get_node_or_null(path) as Node3D
			if label != null:
				_held.append({"node":label,"mode":label.process_mode,"visible":label.visible})
				label.hide()
	_entry_weight = 0
	var combat_rig := _arena.get_node("CameraRig") as OrbitCamera
	var destination_view := combat_rig.get_node("CombatCamera3D") as Camera3D
	_entry_lens = _matched_camera_lens(_entry_camera, destination_view, combat_rig.target)
	if _live_deployment:
		_arena.play_field_entry_wave()
		for id in _reinforcements:
			var projected := _arena._unit_roots.get(id) as Node3D
			if projected != null:
				_impact_ring(projected.global_position)
	else:
		_impact_ring(get_tree().current_scene.get("_player").global_position)
	var tween := create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "_entry_weight", 1.0, 0.46 if _live_deployment else 0.85)
	var index := 0
	for unit_id in _world_actors:
		var actor := _world_actors[unit_id] as Node3D
		var projected := _arena._unit_roots.get(unit_id) as Node3D
		if projected == null: continue
		var destination := projected.to_global(Vector3(0,-0.36,0))
		var local_destination: Vector3 = actor.get_parent().to_local(destination)
		if _live_deployment:
			tween.tween_property(actor, "position", local_destination, 0.30).set_ease(Tween.EASE_IN_OUT)
		else:
			tween.tween_method(_arena._set_arc_position.bind(actor,actor.position,local_destination,cell_size * 0.5),0.0,1.0,0.58).set_delay(0.06+index*0.025)
			index += 1
	await tween.finished
	_entry_running = false
	_bindings_ready = true
	_sync_world_actors()
	var combat_camera := _arena.get_node("CameraRig/CombatCamera3D") as Camera3D
	combat_camera.make_current()
	_bind_authored_terrain_camera(combat_camera)
	_entry_camera.queue_free()
	if not _live_deployment:
		for actor in _world_actors.values():
			if actor.visible: _impact_ring(actor.global_position)
	battle.get_node("CombatHUDLayer").visible = true
	if is_instance_valid(_entry_layer): _entry_layer.queue_free()
	_hud.finish_world_entry()
	presentation_complete = true

func _process(_dt: float) -> void:
	if _entry_running and is_instance_valid(_entry_camera):
		if is_instance_valid(_arena):
			var camera := _arena.get_node("CameraRig/CombatCamera3D") as Camera3D
			var rotation := _camera_from.basis.orthonormalized().get_rotation_quaternion().slerp(camera.global_basis.orthonormalized().get_rotation_quaternion(),_entry_weight)
			_entry_camera.global_transform = Transform3D(Basis(rotation),_camera_from.origin.lerp(camera.global_position,_entry_weight))
			_entry_camera.fov = lerpf(_camera_fov_from, _entry_lens.x, _entry_weight)
			if _entry_camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
				_entry_camera.size = lerpf(_camera_size_from, _entry_lens.y, _entry_weight)
		_entry_camera.make_current()
	elif _bindings_ready: _sync_world_actors()

func _sync_world_actors() -> void:
	if not is_instance_valid(_arena): return
	var projected_mechanisms: Dictionary = _arena.projected_state().get("mechanisms", {})
	for id in _mechanism_circuits:
		var circuit: Node = _mechanism_circuits[id]
		if is_instance_valid(circuit):
			circuit.present_battle_projection(projected_mechanisms.get(id, {}))
	for unit_id in _world_actors:
		_sync_world_actor(unit_id)

func _sync_world_actor(unit_id: String) -> void:
	if not _bindings_ready or not is_instance_valid(_arena):
		return
	var actor: Variant = _world_actors.get(unit_id)
	if not is_instance_valid(actor):
		return
	var projected := _arena._presentation_root(unit_id)
	actor.visible = projected != null and projected.visible
	if projected != null:
		actor.global_position = projected.to_global(Vector3(0, -0.36, 0))

func _impact_ring(at: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 4.6 * cell_size / 16.0
	mesh.outer_radius = 5.0 * cell_size / 16.0
	mesh.rings = 24
	mesh.ring_segments = 6
	ring.mesh = mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1,0.9,0.64,0.7)
	ring.material_override = material
	add_child(ring)
	ring.global_position = at + Vector3.UP*0.3
	var tween := create_tween().set_parallel(true)
	tween.tween_property(ring,"scale",Vector3(2.2,0.1,2.2),0.25)
	tween.tween_property(material,"albedo_color:a",0.0,0.25)
	tween.chain().tween_callback(ring.queue_free)

func _present_field_victory() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.anchor_right = 1.0
	center.anchor_top = 0.21
	center.anchor_bottom = 0.39
	layer.add_child(center)
	var banner := Label.new()
	banner.text = "◆   Победа   ◆"
	Storybook.heading(banner, 42, Color("fff0d0"))
	banner.add_theme_color_override("font_shadow_color", Color("33253e"))
	banner.add_theme_constant_override("shadow_offset_y", 3)
	banner.modulate.a = 0.0
	center.add_child(banner)
	_arena.present_field_exit(0.44)
	var reveal := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	reveal.tween_property(_hud, "modulate:a", 0.0, 0.26)
	reveal.tween_property(banner, "modulate:a", 1.0, 0.19)
	reveal.chain().tween_property(banner, "modulate:a", 0.0, 0.18).set_delay(0.22)
	await reveal.finished
	layer.queue_free()


func prepare_return(combat_state: Dictionary, victory: bool) -> void:
	_battle_won = victory
	_closing_damage = str(combat_state.get("lastTurnKnockout", "")) if victory else ""
	if victory:
		for id in _mechanism_circuits:
			var circuit: Node = _mechanism_circuits[id]
			if is_instance_valid(circuit):
				circuit.accept_battle_projection(combat_state.get("mechanisms", {}).get(id, {}))
	if victory:
		for entry in _held:
			var actor: Node = entry.node
			if not is_instance_valid(actor) or not actor.has_method("schedule_field_respawn"):
				continue
			if respawn_slot_id.is_empty() and not actor is EmberFieldEnemy:
				continue
			var unit_id: Variant = _world_actors.find_key(actor)
			var defeated: Dictionary = combat_state.get("units", {}).get(unit_id, {}) if unit_id != null else {}
			if defeated.get("team") == "enemy" and int(defeated.hp) <= 0:
				actor.schedule_field_respawn(_progress())
				entry.visible = false
	var world := get_tree().current_scene
	var player := world.get("_player") as EmberPlayer
	var unit: Dictionary = combat_state.get("units", {}).get(player.controlled_hero_id, {})
	if unit.is_empty(): return
	var arena := battle.get_node("Arena") as EmberCombatGrid3DWorld
	_bindings_ready = false
	_restore_hero_positions(world, arena, combat_state)
	player.velocity = Vector3.ZERO
	_item_return.clear()
	for id in _world_items:
		var item: Dictionary=combat_state.get("units",{}).get(id,{})
		if item.is_empty():continue
		var carrier:=preload("res://scripts/prototypes/ember_combat_prototype.gd").carrier_id_for(combat_state,id)
		var at: Vector3=_world_items[id].position
		if not carrier.is_empty() and _world_actors.has(carrier):at=_world_actors[carrier].global_position
		elif item.has("cell"):at=arena.to_global(arena._world_position(item.cell,0.06))
		item["worldItemPosition"]=[at.x,at.y,at.z]
		_item_return[id]={"position":at,"carrier":carrier}


func _restore_hero_positions(world: Node, arena: EmberCombatGrid3DWorld, state: Dictionary) -> void:
	var leader := world.get("_player") as EmberPlayer
	var map := world.get("_map") as EmberMapLoader
	var footprint := (leader.get_node("Shape") as CollisionShape3D).shape as CapsuleShape3D
	var space := get_world_3d().direct_space_state
	var excluded: Array[RID] = [leader.get_rid()]
	var floor_cells: Dictionary = state.get("fieldGeometry", {}).get("offsets", {})
	var reserved := {}
	for id in _pre_battle_positions:
		reserved[state.units[id].cell] = true
	for id in _pre_battle_positions:
		var actor := _world_actors.get(id) as Node3D
		if not is_instance_valid(actor):
			continue
		var cell: Vector2i = state.units[id].cell
		var at := arena.to_global(arena._world_position(cell, 0.06))
		var support := FieldGeometry.return_support(space, at, footprint, excluded, cell_size)
		if not support.is_finite() or not map.physics_destination_ready(support):
			var nearest := INF
			var nearest_cell := cell
			support = Vector3.INF
			for alternative: Vector2i in floor_cells:
				var distance := Vector2(cell - alternative).length_squared()
				if distance >= nearest or reserved.has(alternative):
					continue
				var point := arena.to_global(arena._world_position(alternative, 0.06))
				var candidate := FieldGeometry.return_support(space, point, footprint, excluded, cell_size)
				if candidate.is_finite() and map.physics_destination_ready(candidate):
					support = candidate
					nearest = distance
					nearest_cell = alternative
			reserved[nearest_cell] = true
		if support.is_finite():
			actor.global_position = support + Vector3.UP * (0.1 * cell_size / 16.0)
		else:
			actor.global_position = map.safe_spawn_world(_pre_battle_positions[id])
		actor.reset_physics_interpolation()
	world.get("_party_followers").resume_from_battle_positions()


func finish_in_place() -> void:
	if not is_instance_valid(battle):
		return
	var world := get_tree().current_scene
	var continuous := _continuous_return and _battle_won
	var blend := continuous and is_instance_valid(_camera)
	if blend:
		_begin_return_camera(world)
	for circuit: Node in _mechanism_circuits.values():
		if is_instance_valid(circuit):
			circuit.end_battle_projection()
	_mechanism_circuits.clear()
	_entry_retry_at = Time.get_ticks_msec() + 1200
	_bindings_ready = false
	_arena = null
	_release_bound_visuals()
	battle.hide()
	battle.queue_free()
	battle = null
	for id in _world_items:
		var entry: Dictionary=_world_items[id]
		var body: Node3D=entry.body
		if not is_instance_valid(body) or body.is_queued_for_deletion():continue
		if int(_progress().world_items.get(body.pickup_id,{}).get("count",0))<=0:continue
		var returned: Dictionary=_item_return.get(id,{"position":entry.position,"carrier":entry.carrier})
		body.resume_after_combat(returned.position,_world_actors.get(returned.carrier) as Node3D)
	_world_items.clear();_item_return.clear()
	if is_instance_valid(world):
		preload("res://scripts/ember_surface_cover.gd").set_fire_battle_area(world.get("_map"), Rect2())
	# The run owner records the completed encounter and checkpoints before the
	# camera or reward presentation can be skipped, interrupted or closed.
	if continuous:
		battle_returned.emit(_battle_won)
	if is_instance_valid(_exit_camera):
		var player := world.get("_player") as EmberPlayer
		await _blend_return_camera(player.global_position + Vector3.UP * 0.75 * cell_size)
	_release_world_visuals()
	if is_instance_valid(_camera):
		_camera.make_current()
		_bind_authored_terrain_camera(_camera)
	if is_instance_valid(world) and world.has_method("_resume_combat_return_action"):
		if continuous:
			var presentation := victory_receipt.duplicate()
			if not _closing_damage.is_empty():
				presentation["closingDamage"] = _closing_damage
			world._resume_combat_return_action(presentation)
		else:
			world._resume_combat_return_action()
	if not continuous:
		battle_returned.emit(_battle_won)


func _begin_return_camera(world: Node) -> void:
	var source := get_viewport().get_camera_3d()
	if source == null or source == _camera:
		return
	var pose := source.global_transform
	var player := world.get("_player") as EmberPlayer
	_exit_camera = Camera3D.new()
	_exit_camera.name = "BattleExitCamera"
	_exit_camera.projection = source.projection
	_exit_camera.keep_aspect = source.keep_aspect
	_exit_camera.fov = source.fov
	_exit_camera.size = source.size
	_exit_camera.near = source.near
	_exit_camera.far = source.far
	_exit_camera.cull_mask = source.cull_mask | _camera.cull_mask
	add_child(_exit_camera)
	_exit_camera.global_transform = pose
	_exit_camera.make_current()
	_bind_authored_terrain_camera(_exit_camera)
	if is_instance_valid(player.camera_rig):
		player.camera_rig.prepare_battle_return_view()


func _blend_return_camera(focus: Vector3) -> void:
	var pose := _exit_camera.global_transform
	var from_fov := _exit_camera.fov
	var from_size := _exit_camera.size
	var lens := _matched_camera_lens(_exit_camera, _camera, focus)
	var blend := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	blend.tween_method(func(weight: float):
		_exit_camera.global_transform = pose.interpolate_with(_camera.global_transform, weight)
		_exit_camera.fov = lerpf(from_fov, lens.x, weight)
		_exit_camera.size = lerpf(from_size, lens.y, weight)
	, 0.0, 1.0, 0.55)
	await blend.finished
	_exit_camera.queue_free()
	_exit_camera = null


func _matched_camera_lens(from: Camera3D, to: Camera3D, focus: Vector3) -> Vector2:
	var depth := maxf((to.global_position - focus).dot(to.global_basis.z.normalized()), to.near)
	var view_size := get_viewport().get_visible_rect().size
	var aspect := view_size.x / maxf(1.0, view_size.y)
	var span_factor := 1.0
	if from.keep_aspect != to.keep_aspect:
		span_factor = aspect if from.keep_aspect == Camera3D.KEEP_WIDTH else 1.0 / aspect
	# Match the framing at the focus plane before the final projection switch.
	var span := to.size if to.projection == Camera3D.PROJECTION_ORTHOGONAL else 2.0 * depth * tan(deg_to_rad(to.fov * 0.5))
	span *= span_factor
	return Vector2(rad_to_deg(2.0 * atan(span / (2.0 * depth))), span)


func _release_bound_visuals() -> void:
	if is_instance_valid(_hud):
		_hud.release_world_presentation()
		for visual in _hud.in_place_context.get("actorVisuals", {}).values():
			if is_instance_valid(visual):
				visual.leave_combat_pose()
		_hud.in_place_context.erase("actorVisuals")


func _release_world_visuals() -> void:
	_release_bound_visuals()
	for entry in _held:
		if not is_instance_valid(entry.node): continue
		entry.node.process_mode = entry.mode
		if entry.node is Node3D or entry.node is CanvasLayer: entry.node.visible = entry.visible
	_held.clear()


func _exit_tree() -> void:
	if not _held.is_empty():
		_release_world_visuals()


func _bind_authored_terrain_camera(camera: Camera3D) -> void:
	var world := get_tree().current_scene
	var map := world.get_node_or_null("Map") as EmberMapLoader if is_instance_valid(world) else null
	if map != null and is_instance_valid(map.authored_terrain3d):
		map.authored_terrain3d.set_camera(camera)


func _dry_leaves_cell(corner: Vector3) -> Vector2i:
	var leaves := get_node_or_null(dry_leaves_path) as Node3D if not dry_leaves_path.is_empty() else null
	if leaves == null:
		return Vector2i(-1, -1)
	var offset := (leaves.global_position - corner) / cell_size
	return Vector2i(floori(offset.x), floori(offset.z))


static func painted_surface_cells(map: Node3D, width: int, height: int, corner: Vector3, geometry: Dictionary) -> Dictionary:
	var result := {}
	if map == null: return result
	const Cover := preload("res://scripts/ember_surface_cover.gd")
	var unit: float = map.imported_tile_size
	var step := float(geometry.get("cellSize", 16.0))
	var blocked: Dictionary = geometry.get("blocked", {})
	for y in height:
		for x in width:
			var cell := Vector2i(x, y)
			if blocked.has(cell): continue
			var point := corner + Vector3(x + 0.5, 0.0, y + 0.5) * step
			if Cover.painted_at(map, unit, point, Cover.ICE): result[cell] = "frozen"
			elif Cover.painted_at(map, unit, point, Cover.WET): result[cell] = "wet"
			elif Cover.painted_at(map, unit, point, Cover.FIRE): result[cell] = "burning_leaves"
			else:
				for tag: String in Cover.VISUAL_COVERS:
					if Cover.painted_at(map, unit, point, Cover.VISUAL_COVERS[tag]):
						result[cell] = tag
						break
	return result


static func install_painted_surfaces(state: Dictionary, surfaces: Dictionary, prefix := "painted_") -> void:
	const Cover := preload("res://scripts/ember_surface_cover.gd")
	var pending := surfaces.duplicate()
	var grid: Dictionary = state.grid.cells
	while not pending.is_empty():
		var origin: Vector2i = pending.keys()[0]
		var tag: String = pending[origin]
		var group := "%s%s_%d_%d" % [prefix, tag, origin.x, origin.y]
		var frontier: Array[Vector2i] = [origin]
		pending.erase(origin)
		while not frontier.is_empty():
			var cell: Vector2i = frontier.pop_back()
			var key := EmberCombatTerrain.cell_key(cell)
			if not grid.has(key) or grid[key].get("blocked", false): continue
			var row: Dictionary = grid[key]
			if Cover.VISUAL_COVERS.has(tag):
				row["visualCover"] = tag
			else:
				var tags: Array = row.get("tags", []).duplicate()
				tags.erase("wet")
				tags.erase("frozen")
				tags.erase("burning_leaves")
				tags.append(tag)
				row["tags"] = tags
				row["group"] = group
				row["terrain"] = {
					"wet": EmberBattlefieldResource.TerrainKind.WET,
					"frozen": EmberBattlefieldResource.TerrainKind.FROZEN,
				}.get(tag, EmberBattlefieldResource.TerrainKind.NEUTRAL)
			for offset: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				var neighbor := cell + offset
				if pending.get(neighbor) != tag: continue
				pending.erase(neighbor)
				frontier.append(neighbor)


static func _terrain_water_query(map: EmberMapLoader) -> Callable:
	if map == null: return Callable()
	var terrain := map.authored_terrain3d as Terrain3D
	if terrain == null: return Callable()
	for controller in map.get_tree().get_nodes_in_group(&"ember_terrain_water"):
		if controller.map == map:
			return Callable(controller, "battle_surface_at")
	var surface := NativeWater.clipmap_surface(terrain)
	if surface.is_empty(): return Callable()
	return func(point: Vector3) -> float:
		return NativeWater.clipmap_surface_at(surface, point, terrain.data.get_surface_height(point))


static func _shallow_water_cells(map: EmberMapLoader, corner: Vector3, geometry: Dictionary, water_at: Callable) -> Dictionary:
	var cells := {}
	if not water_at.is_valid(): return cells
	var step: float = geometry.cellSize
	var max_depth := MAX_WADING_DEPTH_M * map.imported_tile_size
	for cell: Vector2i in geometry.offsets:
		var floor := float(geometry.ground) + float(geometry.offsets[cell])
		var point := Vector3(corner.x + (cell.x + 0.5) * step, floor, corner.z + (cell.y + 0.5) * step)
		var depth := float(water_at.call(point)) - floor
		if depth > 0.01 and depth <= max_depth:
			cells[cell] = "wet"
	return cells


func _wet_surface_cells(field: EmberBattlefieldResource, corner: Vector3, geometry: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if wet_surface_path.is_empty():
		return cells
	var surface := get_node_or_null(wet_surface_path) as MeshInstance3D
	if surface == null or surface.mesh == null or not surface.is_visible_in_tree():
		return cells
	var bounds := surface.get_aabb()
	var footprint := Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))
	var blocked: Dictionary = geometry.get("blocked", {})
	for y in field.height:
		for x in field.width:
			var cell := Vector2i(x, y)
			if blocked.has(cell):
				continue
			var center := corner + Vector3(x + 0.5, 0.0, y + 0.5) * cell_size
			var point := surface.to_local(center)
			if footprint.has_point(Vector2(point.x, point.z)):
				cells.append(cell)
	return cells


static func mechanism_bindings_for(host: Node3D, encounter: EmberEncounterResource, corner: Vector3) -> Dictionary:
	if encounter.battlefield == null:
		return {}
	var bounds := Rect2i(Vector2i.ZERO, Vector2i(encounter.battlefield.width, encounter.battlefield.height))
	var result := {}
	for path: NodePath in host.mechanism_circuit_paths:
		var circuit := host.get_node_or_null(path)
		if circuit == null or not circuit.has_method("battle_snapshot") or not circuit.get("diagnostics").is_empty():
			continue
		var snapshot: Dictionary = circuit.battle_snapshot(corner, host.cell_size, bounds)
		var id: String = circuit.circuit_id
		if snapshot.is_empty() or id.is_empty() or result.has(id):
			continue
		result[id] = {"circuit": circuit, "snapshot": snapshot}
	return result


func _capture_world_items(field: EmberBattlefieldResource, corner: Vector3, blocked: Dictionary, occupied: Array) -> Dictionary:
	var snapshot:={"units":{},"holds":{}}
	for body in get_tree().get_nodes_in_group("ember_world_item_bodies"):
		if body.is_queued_for_deletion() or body.progress_state!=_progress() or not body.is_item_available() or body.visual_size > cell_size:continue
		if body.is_in_socket(): continue
		if not body.carryable and not body.pushable: continue
		if int(_progress().world_items.get(body.pickup_id,{}).get("count",0))<=0:continue
		var carrier:=""
		if body.is_carried():
			var actor: Node3D=body.get("_carrier").get_ref()
			for actor_id in _world_actors:
				if _world_actors[actor_id]==actor:carrier=actor_id;break
		var local: Vector3=(body.global_position-corner)/cell_size
		var cell:=Vector2i(floori(local.x),floori(local.z))
		if carrier.is_empty() and (cell.x<0 or cell.y<0 or cell.x>=field.width or cell.y>=field.height or cell in occupied or blocked.has(cell)):continue
		var value:=preload("res://scripts/ember_combat_world_items.gd").unit(body,cell)
		var id: String=value.id
		snapshot.units[id]=value
		if not carrier.is_empty():snapshot.holds[carrier]=id
		else:occupied.append(cell)
		_world_items[id]={"body":body,"position":body.global_position,"carrier":carrier}
		body.suspend_for_combat()
	return snapshot
