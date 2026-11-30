extends RigidBody3D
## Physical presentation of one ExploreState.world_items record, never a save owner.

const Records = preload("res://scripts/ember_world_items.gd")
const Interact = preload("res://scripts/ember_world_item_interact.gd")
const PickupEffect = preload("res://scripts/ember_item_pickup_effect.gd")
const Presentation = preload("res://scripts/ember_item_presentation.gd")
const MechanismCircuit = preload("res://scripts/ember_mechanism_circuit.gd")
@export var pickup_id := ""
@export var item_id := ""
@export var map_id := "landscape_compact"
@export var authored_pickup := true
@export var available_flag_id := ""
@export_node_path("Node3D") var spawn_circuit_path: NodePath
@export var spawn_component_id := ""
@export var carryable := false
@export var breakable := false
@export var break_effect: PackedScene
@export_range(1.0,200.0,1.0) var break_impact_speed := 36.0
@export_range(1,100,1) var throw_damage := 8
@export var pushable := false
@export_range(0.05, 1000.0, 0.05) var item_mass := 0.25
@export_range(1.0, 128.0, 1.0) var visual_size := 16.0
## Zero disables the quest tether. Distance is in world units from authored origin.
@export_range(0.0, 4096.0, 16.0) var return_radius := 0.0
@export var start_quest_id := ""
var _carrier: WeakRef
var progress_state: EmberExploreState
var display_name := "Предмет"
var _waiting_for_world := true
var _suspension: Node3D
var _attached_rope: WeakRef
var _awaiting_landing := false
var _suspension_origin := Vector3.ZERO
var _physics_support_requested := false
var _authored_transform := Transform3D.IDENTITY
var _release_pending := false
var combat_suspended := false
var _impact_queued := false
var _release_velocity := Vector3.ZERO
var _release_spin := Vector3.ZERO
var _carry_visual_bottom := 0.0
var _parameter_effects := {}
var crate_action := ""
var crate_action_phase := 0.0
var _crate_carry_reverse := false
var _crate_pose_from := Transform3D.IDENTITY
var _crate_place_at := Transform3D.IDENTITY
var _crate_hover_yaw := INF

func _ready() -> void:
	_authored_transform = global_transform
	_suspension_origin = global_position
	freeze = true
	gravity_scale = 16.0
	mass = item_mass
	linear_damp = 1.0
	angular_damp = 2.0
	collision_layer = 4
	collision_mask = 1 | 4
	continuous_cd = true
	max_contacts_reported=8 if breakable else 0
	if progress_state == null: progress_state = get_node_or_null("/root/EmberExploreProgress")
	if progress_state == null or pickup_id.is_empty(): return
	var item := EmberItemCatalog.definition(item_id)
	display_name = str(item.get("nameRu",item_id))
	var path := str(item.get("worldScene",""))
	if path.is_empty(): return
	var packed := load(path) as PackedScene
	if packed == null: return
	var visual := get_node_or_null("ItemVisual") as Node3D
	if visual == null:
		visual = packed.instantiate() as Node3D
		visual.name = "ItemVisual"
		add_child(visual)
	visual.scale = Vector3.ONE * visual_size
	var bounds := AABB()
	var first := true
	var meshes := visual.find_children("*","MeshInstance3D",true,false)
	if visual is MeshInstance3D: meshes.append(visual)
	for mesh in meshes:
		if mesh.mesh == null: continue
		var box: AABB = (global_transform.affine_inverse()*mesh.global_transform)*mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	var collider := CollisionShape3D.new()
	_carry_visual_bottom = bounds.position.y
	collider.name = "BodyShape"
	var shape := BoxShape3D.new()
	shape.size = bounds.size.max(Vector3.ONE*0.3)
	collider.shape = shape
	collider.position = bounds.get_center()
	if visual is Presentation:
		var errors: Array[String]=visual.validation_errors()
		if errors.is_empty():
			linear_damp=visual.linear_damping; angular_damp=visual.angular_damping
			physics_material_override=visual.surface
			if visual.body_shape!=null:
				collider.shape=visual.scaled_body_shape(visual_size)
				collider.position=visual.body_center*visual_size
		else:push_warning("Invalid item presentation physics: "+str(errors))
	if is_heavy_crate():
		lock_rotation = true
		linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		linear_damp = 7.0
	if has_node("BodyShape"): collider.free()
	else: add_child(collider)
	var interact := Interact.new()
	interact.kind = "custom"
	interact.name = "Pickup"
	var reach := CollisionShape3D.new()
	reach.name = "Shape"
	var sphere := SphereShape3D.new()
	var map := _physics_map()
	var tile_size := map.imported_tile_size if map != null and map.imported_tile_size > 0.0 else 16.0
	sphere.radius = tile_size * 0.25
	reach.shape = sphere
	reach.position = bounds.get_center()
	interact.add_child(reach)
	add_child(interact)
	add_to_group("ember_world_item_bodies")
	refresh_availability()
	var ancestor := get_parent()
	while ancestor != null:
		if authored_pickup and ancestor is EmberMapLoader: map_id = ancestor.map_id
		if authored_pickup and ancestor.has_method("_refresh_world_items"): map_id = str(ancestor.get("map_id"))
		# WorldCanvas selects its save context after child _ready. Its existing
		# exploration setup registers authored items once that context is final.
		if authored_pickup and ancestor.has_method("_startup_status"): return
		ancestor = ancestor.get_parent()
	register_authored_item()
	restore_progress()

func register_authored_item() -> void:
	if authored_pickup: progress_state.ensure_authored_item(pickup_id,item_id,map_id,_authored_transform)

func placement_settings() -> Dictionary:
	return {"transform":_authored_transform,"availableFlagId":available_flag_id,"itemId":item_id,"carryable":carryable,"startQuestId":start_quest_id,"pushable":pushable,"itemMass":item_mass,"visualSize":visual_size,"returnRadius":return_radius,"breakable":breakable,"breakEffect":break_effect,"breakImpactSpeed":break_impact_speed,"throwDamage":throw_damage}

func portable_settings() -> Dictionary:
	return Records.normalized_physical({"carryable":carryable,"pushable":pushable,"breakable":breakable,
		"itemMass":item_mass,"visualSize":visual_size,"returnRadius":return_radius,
		"breakImpactSpeed":break_impact_speed,"throwDamage":throw_damage,
		"availableFlagId":available_flag_id,"startQuestId":start_quest_id,
		"breakEffect":break_effect.resource_path if break_effect != null else "",
		"returnOrigin":Records.packed(_authored_transform.origin)})

func apply_portable_settings(raw: Dictionary) -> void:
	var settings := Records.normalized_physical(raw)
	if settings.is_empty(): return
	carryable = settings.carryable; pushable = settings.pushable; breakable = settings.breakable
	item_mass = settings.itemMass; visual_size = settings.visualSize; return_radius = settings.returnRadius
	break_impact_speed = settings.breakImpactSpeed; throw_damage = settings.throwDamage
	available_flag_id = settings.availableFlagId; start_quest_id = settings.startQuestId
	if not str(settings.breakEffect).is_empty(): break_effect = load(settings.breakEffect) as PackedScene

func restore_progress() -> void:
	if progress_state == null: return
	_release_pending=false
	_clear_carrier()
	if carryable:
		freeze = false
		collision_layer = 4
		collision_mask = 1 | 4
	var row: Dictionary = progress_state.world_items.get(pickup_id,{})
	if int(row.get("count",0)) <= 0 or str(row.get("mapId", map_id)) != map_id:
		queue_free()
		return
	_refresh_item_parameters()
	if is_instance_valid(_suspension):
		# The intact rope supplies the authoritative placement. Older saves
		# can still contain the loose crate from before the hoist was installed.
		global_position = _suspension_origin
		freeze = true
		get_node("Pickup").refresh_runtime_binding()
		return
	var settings := Records.normalized_physical(row.get("physical", {}))
	if not settings.is_empty(): _authored_transform.origin = Records.vector(settings.returnOrigin)
	var destination:=Records.vector(row.position)
	var rotation_radians := Records.vector(row.rotation)
	if is_in_socket():
		global_position = destination
		global_rotation = rotation_radians
		_park_socket_item()
		return
	if not row.has("carrierHeroId"):
		var map := _physics_map()
		var rope_shape := crate_box() if _attached_rope != null else null
		var hull := rope_shape if rope_shape != null else get_node_or_null("BodyShape") as CollisionShape3D
		if map != null and hull != null and hull.shape != null and (rope_shape != null or is_instance_valid(map.authored_terrain3d)):
			var support := map.surface_floor_sample(destination + Vector3.UP * map.imported_tile_size)
			if support.get("solid", false) and absf(float(support.position.y) - destination.y) < map.imported_tile_size * 1.5:
				# A resting hull can reload on the wrong side of a terrain triangle.
				# Lift only if its saved pose intersects the local support.
				var local_bounds := hull.shape.get_debug_mesh().get_aabb()
				if rope_shape != null:
					var box := rope_shape.shape as BoxShape3D
					local_bounds = AABB(-box.size * 0.5, box.size)
				var bounds := (Transform3D(Basis.from_euler(rotation_radians), Vector3.ZERO) * hull.transform) * local_bounds
				var clearance := (0.18 if rope_shape != null else 0.025) * map.imported_tile_size
				destination.y = maxf(destination.y, float(support.position.y) - bounds.position.y + clearance)
	if is_item_available():_request_physics_support(destination)
	else:
		_waiting_for_world=true;_physics_support_requested=false;freeze=true
	global_position = destination
	global_rotation = rotation_radians
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	if return_radius > 0.0 and global_position.distance_to(_authored_transform.origin) > return_radius:
		recover_from_void()

func capture_progress(target_records: Variant = null) -> void:
	if combat_suspended:return
	if progress_state == null: return
	var records: Dictionary = progress_state.world_items if target_records == null else target_records
	if not records.has(pickup_id): return
	var row: Dictionary = records[pickup_id]
	if int(row.get("count",0)) <= 0 or str(row.get("mapId", map_id)) != map_id: return
	row.position = Records.packed(global_position)
	row.rotation = Records.packed(global_rotation)
	if carryable:
		row["physical"] = portable_settings()
		if is_carried():
			var actor: Node3D = _carrier.get_ref()
			row["carrierHeroId"] = str(actor.get("controlled_hero_id")) if actor is EmberPlayer else str(actor.get_meta("hero_id", ""))
		else: row.erase("carrierHeroId")

func is_item_available() -> bool:
	if progress_state != null and progress_state.world_items.has(pickup_id) and str(progress_state.world_items[pickup_id].get("mapId", map_id)) != map_id: return false
	if _has_spawn_condition() and (progress_state == null or not progress_state.flags.get(_spawn_release_key(), false)):
		return false
	return available_flag_id.is_empty() or (progress_state != null and progress_state.flags.get(available_flag_id,false) == true)


func _has_spawn_condition() -> bool:
	return authored_pickup and (not spawn_circuit_path.is_empty() or not spawn_component_id.is_empty())


func _spawn_release_key() -> String:
	return "mechanism_spawn_" + pickup_id


func _check_spawn_condition() -> void:
	if not _has_spawn_condition() or progress_state == null or spawn_circuit_path.is_empty():
		return
	if progress_state.combat_party_locked or progress_state.has_pending_spawn_restore() or not progress_state.world_items.has(pickup_id):
		return
	if int(progress_state.world_items[pickup_id].get("count", 0)) <= 0 or progress_state.flags.get(_spawn_release_key(), false):
		return
	var circuit := get_node_or_null(spawn_circuit_path)
	if circuit != null and circuit.get_script() == MechanismCircuit and circuit.output_active(spawn_component_id):
		progress_state.set_flag(_spawn_release_key(), true)
		refresh_availability()

func restore_carrier(actor: Node3D) -> void:
	if not carryable or not is_item_available() or is_in_socket(): return
	if actor == null:
		_clear_carrier()
		collision_layer = 4; collision_mask = 1 | 4
		_request_physics_support(global_position)
		capture_progress()
		return
	if actor.has_meta("ember_carried_item"):
		var held: WeakRef = actor.get_meta("ember_carried_item")
		if is_instance_valid(held.get_ref()) and held.get_ref() != self: return
	_clear_carrier()
	_carrier = weakref(actor); actor.set_meta("ember_carried_item", weakref(self))
	freeze = true; visible = true; collision_layer = 0; collision_mask = 0
	linear_velocity = Vector3.ZERO; angular_velocity = Vector3.ZERO
	_sync_carried_pose(actor)
	capture_progress()

func refresh_availability() -> void:
	if combat_suspended:return
	if is_in_socket():
		_park_socket_item()
		return
	visible = is_item_available()
	collision_layer = 4 if visible and not is_carried() else 0
	if not visible:
		freeze=true;_waiting_for_world=true;_physics_support_requested=false
		_release_pending=false
	elif not is_carried() and not is_instance_valid(_suspension):
		if _waiting_for_world and not _physics_support_requested:_request_physics_support(global_position)
		elif not _waiting_for_world:freeze=false
	if has_node("Pickup"): get_node("Pickup").refresh_runtime_binding()

func _request_physics_support(point:Vector3)->void:
	# Re-arm on every hidden -> available transition, including remote reveals.
	# Prepare once, then poll readiness without resubmitting work each physics tick.
	_waiting_for_world=true;_physics_support_requested=true;freeze=true
	var map:=_physics_map()
	if map!=null:map.prepare_physics_destination(point)

func _physics_process(_delta: float) -> void:
	if combat_suspended:return
	if is_in_socket(): return
	if not is_item_available():
		_check_spawn_condition()
		return
	if is_instance_valid(_suspension): return
	if _awaiting_landing and not _waiting_for_world and sleeping:
		_awaiting_landing = false
		get_node("Pickup").refresh_runtime_binding()
	if not _waiting_for_world and return_radius > 0.0 and global_position.distance_to(_authored_transform.origin) > return_radius:
		recover_from_void()
		return
	if _attached_rope != null and not _waiting_for_world and not is_carried() and _below_rope_load_support():
		recover_from_void()
		return
	if is_carried():
		var actor := _carrier.get_ref() as Node3D
		_tick_crate_action(actor, _delta)
		if is_carried():
			capture_progress()
		return
	if _carrier != null:
		_clear_carrier()
		freeze = false
		collision_layer = 4
		collision_mask = 1 | 4
	if _waiting_for_world:
		var scene := get_tree().current_scene
		if scene != null and scene.has_method("_startup_status") and not scene.get("_startup_complete"): return
		if not _physics_support_requested:_request_physics_support(global_position)
		var map:=_physics_map()
		if map!=null and not map.physics_destination_ready(global_position):return
		_waiting_for_world = false
		freeze = false
	if _release_pending and not freeze:
		_release_pending=false; sleeping=false
		apply_central_impulse(_release_velocity*mass)
		angular_velocity+=_release_spin
	if sleeping: capture_progress()

func queue_release_motion(velocity: Vector3,spin: Vector3) -> void:
	if not velocity.is_finite() or not spin.is_finite() or is_carried() or not is_item_available():return
	# Gated authored pickups thaw on their first available physics tick.
	_release_velocity=velocity; _release_spin=spin; _release_pending=true

func take(actor: Node3D = null) -> String:
	if combat_suspended:return "Предмет участвует в бою"
	if not can_pick_up(): return "Дождись, пока груз опустится"
	if carryable:
		_release_pending=false
		return _toggle_carry(actor)
	if is_heavy_crate() and is_instance_valid(actor) and actor.has_method("uses_crate_magic") and actor.uses_crate_magic():
		return actor.begin_magic_crate_push(self)
	if pushable: return "Этот ящик можно только толкать"
	if progress_state == null: return "Предмет недоступен"
	var result := progress_state.pickup_world_item(pickup_id)
	if not result.ok: return "Нет места в стопке" if result.reason == "stack_full" else "Предмет уже подобран"
	if is_instance_valid(actor) and actor.has_method("animation_pickup_confirmed"):actor.animation_pickup_confirmed()
	# Disable the prompt immediately, before deferred deletion or another F press.
	get_node("Pickup").remove_from_group("ember_interact")
	var visual := get_node_or_null("ItemVisual") as Node3D
	if is_instance_valid(actor) and visual != null:
		var effect := PickupEffect.new()
		effect.name = "ItemPickupEffect"
		get_tree().current_scene.add_child(effect)
		effect.play(visual,actor)
	queue_free()
	return "Получено: %s ×%d" % [result.nameRu,result.count]

func receive_world_hit(_actor: Node3D, direction: Vector3) -> bool:
	if not breakable or is_carried() or not is_item_available() or progress_state == null: return false
	var pose := global_transform
	if not progress_state.destroy_world_item(pickup_id): return false
	_clear_carrier()
	collision_layer = 0; collision_mask = 0; freeze = true
	visible = false
	if has_node("Pickup"): get_node("Pickup").remove_from_group("ember_interact")
	if break_effect != null:
		var effect := break_effect.instantiate() as Node3D
		get_tree().current_scene.add_child(effect)
		effect.play(pose, visual_size, direction)
	queue_free()
	return true

func is_heavy_crate() -> bool:
	return item_id == "quest_crate" and pushable and not carryable

func heavy_crate_face(at: Vector3) -> Vector3:
	var box := crate_box()
	var local := box.to_local(at)
	var half: Vector3 = box.shape.size * 0.5
	if absf(local.x) / half.x > absf(local.z) / half.z:
		return box.global_basis.x.normalized() * signf(local.x)
	# An overhead carry can put the actor directly below the centre.
	return box.global_basis.z.normalized() * (-1.0 if local.z <= 0.0 else 1.0)

func push_from(direction: Vector3, speed: float) -> void:
	if not pushable or is_carried() or freeze or not is_item_available(): return
	var forward := Vector3(direction.x, 0, direction.z).normalized()
	if forward.is_zero_approx(): return
	# Sustained contact uses a force, not a frame-dependent repeated impulse.
	var along := linear_velocity.dot(forward)
	if is_heavy_crate():
		if along < speed:
			apply_central_force(forward * mass * minf(310.0, (speed - along) * 28.0))
		return
	if along < speed: apply_central_force(forward * minf(500.0, (speed - along) * 20.0))

func request_throw(actor: Node3D) -> String:
	if _uses_crate_pose(actor) and is_carried() and _carrier.get_ref() == actor:
		if crate_action.is_empty():
			crate_action = "throw"
			crate_action_phase = 0.0
		return ""
	return throw_from(actor)

func throw_from(actor: Node3D) -> String:
	if actor == null or not carryable or not is_carried() or _carrier.get_ref() != actor:
		return "Сначала возьми ящик"
	var body_shape := get_node("BodyShape") as CollisionShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body_shape.shape
	query.transform = global_transform * body_shape.transform
	query.collision_mask = 1 | 4
	query.exclude = [get_rid()]
	var space := get_world_3d().direct_space_state
	var wall := PhysicsRayQueryParameters3D.create(actor.global_position + Vector3.UP * 12.0, query.transform.origin, 1 | 4)
	wall.exclude = [get_rid()]
	if not space.intersect_ray(wall).is_empty() or not space.intersect_shape(query, 1).is_empty():
		return "Нет места для броска"
	var direction := _carry_direction(actor)
	_clear_carrier()
	collision_layer = 4
	collision_mask = 1 | 4
	freeze = false
	sleeping = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	apply_central_impulse((direction * 64.0 + Vector3.UP * 32.0) * mass)
	capture_progress()
	progress_state.save_autosave()
	return "Брошено: " + display_name

func recover_from_void() -> void:
	if combat_suspended:return
	if progress_state == null or int(progress_state.world_items.get(pickup_id, {}).get("count", 0)) <= 0: return
	_release_pending=false
	_awaiting_landing = false
	_clear_carrier()
	var map:=_physics_map()
	var available:=is_item_available()
	var completed_job:=available and (map==null or map.prepare_physics_destination(_authored_transform.origin))
	_physics_support_requested=available
	global_transform = _authored_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_waiting_for_world=not completed_job
	freeze = not completed_job
	collision_layer = 4 if available else 0
	collision_mask = 1 | 4
	sleeping = false
	get_node("Pickup").refresh_runtime_binding()
	capture_progress()
	progress_state.save_autosave()

func _physics_map()->EmberMapLoader:
	if not is_inside_tree():return null
	var node:=get_parent()
	while node!=null:
		if node is EmberMapLoader:return node
		var map:=node.get_node_or_null("Map") as EmberMapLoader
		if map!=null and map.get_world_3d()==get_world_3d():return map
		node=node.get_parent()
	return null

func is_carried() -> bool:
	return _carrier != null and is_instance_valid(_carrier.get_ref())

func can_pick_up() -> bool:
	return not is_instance_valid(_suspension) and not _awaiting_landing and not is_in_socket()


func is_in_socket() -> bool:
	return progress_state != null and not str(progress_state.world_items.get(pickup_id, {}).get("socketId", "")).is_empty()


func item_parameters() -> Dictionary:
	return progress_state.world_items.get(pickup_id, {}).get("properties", {}) if progress_state != null else {}


func change_carried_parameter(actor: Node3D, rule: Dictionary) -> bool:
	if not is_carried() or _carrier.get_ref() != actor or not Records.Parameters.rule_is_valid(rule):
		return false
	var row: Dictionary = progress_state.world_items.get(pickup_id, {})
	if row.is_empty(): return false
	var current := item_parameters()
	var properties := Records.Parameters.with_assignment(current, rule)
	if properties == current: return true
	row.properties = properties
	_refresh_item_parameters()
	progress_state.notify_world_item_state_changed()
	return true


func dock_carried_item(actor: Node3D, socket: String, pose: Transform3D) -> bool:
	if not is_carried() or _carrier.get_ref() != actor or socket.is_empty() or not pose.is_finite():
		return false
	var row: Dictionary = progress_state.world_items.get(pickup_id, {})
	if int(row.get("count", 0)) <= 0: return false
	_clear_carrier()
	global_transform = pose
	row.socketId = socket
	capture_progress()
	_park_socket_item()
	progress_state.notify_world_item_state_changed()
	return true


func undock_item(actor: Node3D, socket: String) -> bool:
	if not is_instance_valid(actor) or progress_state == null or actor.has_meta("ember_carried_item"):
		return false
	var row: Dictionary = progress_state.world_items.get(pickup_id, {})
	if row.get("socketId", "") != socket or socket.is_empty(): return false
	row.erase("socketId")
	restore_carrier(actor)
	if has_node("Pickup"): get_node("Pickup").refresh_runtime_binding()
	progress_state.notify_world_item_state_changed()
	return true


func _park_socket_item() -> void:
	freeze = true
	visible = true
	collision_layer = 0
	collision_mask = 0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	if has_node("Pickup"): get_node("Pickup").refresh_runtime_binding()


func _refresh_item_parameters() -> void:
	var visual := get_node_or_null("ItemVisual")
	if visual == null: return
	var values := item_parameters()
	if visual.has_method("apply_item_parameters"): visual.apply_item_parameters(values)
	var wanted := Records.Parameters.effects(values)
	for property in _parameter_effects.keys():
		var active: Dictionary = _parameter_effects[property]
		var effect: Node = active.node
		if is_instance_valid(effect) and active.scene == wanted.get(property): continue
		if is_instance_valid(effect):
			var parent := effect.get_parent()
			if parent != null: parent.remove_child(effect)
			effect.queue_free()
		_parameter_effects.erase(property)
	for property in wanted:
		if _parameter_effects.has(property): continue
		var effect := wanted[property].instantiate()
		if not effect is Node3D:
			if effect != null: effect.free()
			continue
		effect.name = "ParameterEffect_" + property
		visual.add_child(effect, true, Node.INTERNAL_MODE_BACK)
		_parameter_effects[property] = {"node": effect, "scene": wanted[property]}

func suspension_origin() -> Vector3:
	return _suspension_origin

func bind_rope(rope: Node3D) -> void:
	_attached_rope = weakref(rope)

func has_attached_rope() -> bool:
	return _attached_rope != null and is_instance_valid(_attached_rope.get_ref())

func _below_rope_load_support() -> bool:
	if linear_velocity.y > 0.0: return false
	var map := _physics_map()
	if map == null: return false
	var sample := map.surface_floor_sample(global_position + Vector3.UP * map.imported_tile_size * 2.0)
	return sample.get("solid", false) and global_position.y < float(sample.position.y) - map.imported_tile_size * 0.45

func attach_suspension(rope: Node3D) -> bool:
	if not carryable or not can_pick_up() or is_carried() or not is_item_available():
		return false
	_suspension = rope
	global_position = _suspension_origin
	var map := _physics_map()
	if map != null and map.imported_tile_size > 0.0:
		gravity_scale = map.imported_tile_size
	freeze = true
	get_node("Pickup").refresh_runtime_binding()
	return true

func release_suspension(rope: Node3D, recovery: Vector3) -> void:
	if _suspension != rope: return
	_suspension = null
	_awaiting_landing = true
	_authored_transform.origin = recovery
	_request_physics_support(global_position)
	sleeping = false

func restore_suspension_release(recovery: Vector3, suspended_at: Vector3) -> void:
	_authored_transform.origin = recovery
	var map := _physics_map()
	if map != null and map.imported_tile_size > 0.0:
		gravity_scale = map.imported_tile_size
	# A save taken on the cut frame can still contain the hanging transform.
	if not is_carried() and global_position.is_equal_approx(suspended_at):
		_awaiting_landing = true
		get_node("Pickup").refresh_runtime_binding()

func _carry_direction(actor: Node3D) -> Vector3:
	if actor.has_method("interaction_forward"):
		return actor.interaction_forward()
	return actor.global_basis.z if actor.has_meta("hero_id") else -actor.global_basis.z

func _uses_crate_pose(actor: Node3D) -> bool:
	return item_id == "quest_crate" and is_instance_valid(actor) and actor.has_method("uses_crate_animation") and actor.uses_crate_animation()

func crate_box() -> CollisionShape3D:
	return get_node_or_null("BodyShape") as CollisionShape3D

func _tick_crate_action(actor: Node3D, dt: float) -> void:
	if _uses_crate_pose(actor) and actor.uses_crate_magic() and not actor.prepare_crate_magic(_carry_direction(actor)):
		return
	if not crate_action.is_empty():
		var duration := 0.42 if crate_action == "throw" else 0.55
		crate_action_phase = minf(1.0, crate_action_phase + dt / maxf(0.01, actor.crate_motion_duration(crate_action, duration)))
	_sync_carried_pose(actor, dt)
	if crate_action.is_empty() or crate_action_phase < 1.0:
		return
	var action := crate_action
	crate_action = ""
	crate_action_phase = 0.0
	var message := ""
	match action:
		"place": message = _toggle_carry(actor, false)
		"throw": message = throw_from(actor)
	if not message.is_empty():
		actor.report_crate_action(message)
		if is_carried():
			_crate_pose_from = global_transform
			crate_action = "recover"

func _sync_carried_pose(actor: Node3D, dt := 0.0) -> void:
	global_transform = _carried_pose(actor, dt, true)


func project_carried_pose(actor: Node3D) -> Transform3D:
	return _carried_pose(actor, 0.0, false)


func _carried_pose(actor: Node3D, dt: float, update_hover: bool) -> Transform3D:
	var direction := _carry_direction(actor)
	direction.y = 0.0
	if direction.is_zero_approx(): direction = Vector3.FORWARD
	direction = direction.normalized()
	var head_height := 24.0
	var units := 1.0
	var shape_node := actor.get_node_or_null("Shape") as CollisionShape3D
	if shape_node != null and shape_node.shape is CapsuleShape3D:
		head_height = (shape_node.position.y + shape_node.shape.height * 0.5) * actor.global_basis.get_scale().y
	if actor is EmberPlayer:
		units = actor.tile_size / 16.0
	elif actor.has_meta("hero_id"):
		var body := actor.get_node_or_null("Body") as MeshInstance3D
		if body != null and body.mesh is CapsuleMesh:
			head_height = body.mesh.height * actor.global_basis.get_scale().y
			units = head_height / EmberExplorationHeroScale.height(str(actor.get_meta("hero_id")), 16.0)
	if _uses_crate_pose(actor):
		var box := crate_box()
		var half: Vector3 = box.shape.size * 0.5
		var yaw := atan2(direction.x, direction.z)
		var magic: bool = actor.uses_crate_magic()
		if magic:
			var previous_yaw := yaw if is_inf(_crate_hover_yaw) else _crate_hover_yaw
			yaw = lerp_angle(previous_yaw, yaw, 1.0 - exp(-6.0 * dt))
			if update_hover:
				_crate_hover_yaw = yaw
		var travel_basis := Basis(Vector3.UP, yaw)
		var body_basis := travel_basis.rotated(Vector3.UP, PI) if not magic and _crate_carry_reverse else travel_basis
		if not magic:
			body_basis = body_basis.rotated(travel_basis.x, deg_to_rad(-4.0))
		var carry_height: float = head_height + 0.5 if magic else actor.tile_size * 0.786
		var carry_depth: float = actor.tile_size * 0.24 if magic else half.z + actor.tile_size * 0.15
		var center := actor.global_position + Vector3.UP * carry_height + body_basis.y * half.y + travel_basis.z * carry_depth
		if crate_action == "throw":
			var windup := sin(PI * smoothstep(0.0, 0.55, crate_action_phase))
			var launch: float = actor.crate_motion_weight("throw", crate_action_phase, smoothstep(0.48, 1.0, crate_action_phase))
			center += actor.tile_size * (direction * (0.30 * launch - (0.0 if magic else 0.08) * windup) + Vector3.UP * (0.10 * launch))
		var held := Transform3D(body_basis, center - body_basis * box.position)
		match crate_action:
			"lift": held = _crate_lift_arc(_crate_pose_from, held, direction, half.z if magic else 0.0, actor.crate_motion_weight("lift", crate_action_phase, smoothstep(0.20, 1.0, crate_action_phase)))
			"place": held = _crate_lift_arc(_crate_place_at, held, direction, half.z if magic else 0.0, 1.0 - actor.crate_motion_weight("place", crate_action_phase, smoothstep(0.0, 1.0, crate_action_phase)))
			"recover": held = _crate_pose_from.interpolate_with(held, smoothstep(0.0, 1.0, crate_action_phase))
		return held
	var item_scale := global_basis.get_scale()
	var overhead := head_height + 2.0 * units - _carry_visual_bottom * item_scale.y
	return Transform3D(Basis(Vector3.UP, atan2(direction.x,direction.z)).scaled(item_scale), actor.global_position + Vector3.UP * overhead)

func _crate_lift_arc(ground: Transform3D, overhead: Transform3D, direction: Vector3, half_depth: float, weight: float) -> Transform3D:
	var pose := ground.interpolate_with(overhead, weight)
	# Clear the face on the way up and down, then settle above the head.
	pose.origin += direction * (half_depth * 0.80 * sin(PI * weight))
	return pose

func _clear_carrier() -> void:
	_crate_hover_yaw = INF
	crate_action = ""
	crate_action_phase = 0.0
	if is_carried():
		var actor := _carrier.get_ref() as Node3D
		if actor.has_meta("ember_carried_item"):
			var held: WeakRef = actor.get_meta("ember_carried_item")
			if held.get_ref() == self:
				actor.remove_meta("ember_carried_item")
	_carrier = null

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not breakable or combat_suspended or freeze or _impact_queued or progress_state==null or progress_state.combat_party_locked:return
	for i in state.get_contact_count():
		if state.get_contact_impulse(i).length()/maxf(mass,0.05)>=break_impact_speed:
			_impact_queued=true
			_break_on_impact.call_deferred(-state.get_contact_local_normal(i))
			break

func _break_on_impact(direction: Vector3) -> void:
	_impact_queued=false
	if not is_queued_for_deletion() and not combat_suspended:receive_world_hit(null,direction)

func suspend_for_combat() -> void:
	capture_progress()
	combat_suspended=true;_release_pending=false
	_clear_carrier();freeze=true;visible=false;collision_layer=0;collision_mask=0
	linear_velocity=Vector3.ZERO;angular_velocity=Vector3.ZERO
	if has_node("Pickup"):get_node("Pickup").remove_from_group("ember_interact")

func resume_after_combat(at: Vector3,carrier: Node3D=null) -> void:
	combat_suspended=false;_impact_queued=false
	global_position=at
	linear_velocity=Vector3.ZERO;angular_velocity=Vector3.ZERO
	if carrier!=null:
		_carrier=weakref(carrier);carrier.set_meta("ember_carried_item",weakref(self))
		freeze=true;visible=true;collision_layer=0;collision_mask=0
		_sync_carried_pose(carrier)
	else:
		collision_mask = 1 | 4
		refresh_availability()
	_refresh_item_parameters()
	capture_progress()

func _toggle_carry(actor: Node3D, animate := true) -> String:
	if actor == null or progress_state == null:
		return "Предмет недоступен"
	if int(progress_state.world_items.get(pickup_id, {}).get("count", 0)) <= 0:
		return "Предмет уже отсутствует в мире"
	if is_carried():
		if _carrier.get_ref() != actor:
			return "Предмет уже несут"
		if not crate_action.is_empty():
			return ""
		var units: float = actor.tile_size / 16.0 if actor is EmberPlayer else 1.0
		var at := actor.global_position + _carry_direction(actor) * (24.0 * units)
		var facing := Basis.IDENTITY
		if _uses_crate_pose(actor):
			var direction := _carry_direction(actor)
			var reverse := PI if not actor.uses_crate_magic() and _crate_carry_reverse else 0.0
			facing = Basis(Vector3.UP, atan2(direction.x, direction.z) + reverse)
			var box := crate_box()
			at = actor.global_position + direction * (box.shape.size.z * 0.5 + actor.tile_size * 0.31) - facing * box.position
		var space := get_world_3d().direct_space_state
		var wall := PhysicsRayQueryParameters3D.create(actor.global_position + Vector3.UP * (12.0 * units), at + Vector3.UP * (12.0 * units), 1)
		var floor_query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * (40.0 * units), at + Vector3.DOWN * (128.0 * units), 1)
		var floor_hit := space.intersect_ray(floor_query)
		if not space.intersect_ray(wall).is_empty() or floor_hit.is_empty() or (floor_hit.normal as Vector3).y < 0.7:
			return "Здесь нет места для ящика"
		at.y = (floor_hit.position as Vector3).y + 0.15 * units
		if _uses_crate_pose(actor): at.y -= _carry_visual_bottom
		var body_shape := get_node("BodyShape") as CollisionShape3D
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = body_shape.shape
		query.transform = Transform3D(facing, at) * body_shape.transform
		query.collision_mask = 1 | 4
		query.exclude = [get_rid()]
		query.margin = 0.01 * units
		if not space.intersect_shape(query, 1).is_empty():
			return "Место занято"
		if animate and _uses_crate_pose(actor):
			_crate_place_at = Transform3D(facing, at)
			crate_action = "place"
			crate_action_phase = 0.0
			return ""
		_clear_carrier()
		global_transform = Transform3D(facing, at)
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		collision_layer = 4
		collision_mask = 1 | 4
		freeze = false
		sleeping = false
		capture_progress()
		progress_state.save_autosave()
		return "Поставлено: " + display_name
	if actor.has_meta("ember_carried_item"):
		var held: WeakRef = actor.get_meta("ember_carried_item")
		if is_instance_valid(held.get_ref()):
			return "Сначала поставьте предмет"
	if _attached_rope != null:
		var rope := _attached_rope.get_ref() as Node3D
		if is_instance_valid(rope):
			rope.untie_for_pickup()
		_attached_rope = null
	_carrier = weakref(actor)
	actor.set_meta("ember_carried_item", weakref(self))
	freeze = true
	collision_layer = 0
	collision_mask = 0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	if _uses_crate_pose(actor):
		_crate_pose_from = global_transform
		_crate_carry_reverse = global_basis.z.dot(_carry_direction(actor)) < 0.0
		crate_action = "lift"
		crate_action_phase = 0.0
	_sync_carried_pose(actor)
	if not start_quest_id.is_empty():
		capture_progress()
		var quest := EmberQuestCatalog.definition(start_quest_id)
		if EmberQuestCatalog.projection(quest, progress_state.flags).get("status", "") == "available":
			progress_state.apply_authored_flag(str(quest.get("statusFlagId", "")), "active")
	capture_progress()
	return "В руках: %s · F — поставить" % display_name

func _exit_tree() -> void:
	_clear_carrier()
