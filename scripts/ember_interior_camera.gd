extends RefCounted
## One occupied space in the exploration camera. Original layers still own
## shadows and physics stays live on both sides of a doorway or stair.

const FloorView := preload("res://scripts/ember_basement_view.gd")
const StairFlight := preload("res://scripts/ember_stair_flight.gd")
const WallCutout := preload("res://scripts/ember_wall_character_cutout.gd")
const ViewBlend := preload("res://scripts/ember_interior_view_blend.gd")
const ExteriorView := preload("res://scripts/ember_interior_exterior_view.gd")
const Plot := preload("res://addons/ember_import/ember_plot_construction.gd")
const WindowLight := preload("res://scripts/ember_window_light.gd")
const INTERIOR_LAYER := 1 << 16
const BASEMENT_LAYER := 1 << 17
const VIEW_LAYERS := INTERIOR_LAYER | BASEMENT_LAYER
const BOUNCE_SAMPLE_MS := 125
const BOUNCE_RANGE_M := 3.2
const OWNER := &"_ember_interior_view_owner"
const STOREY_META := &"_ember_construction_level"
const SHELL_META := &"_ember_shared_house_outline"
const SHELL_STOREYS_META := &"_ember_shared_house_storeys"
const ARC_ENDS_META := &"_ember_plot_arc_ends"
const CONNECTED_BRANCH := &"_ember_connected_interior"
const ENTRY_INSET_M := 0.21

var _house: Node3D
var _rooms: Node3D
var _rig: EmberFollowCamera
var _camera: Camera3D
var _outdoor_environment: Environment
var _backdrop: Environment
var _outdoor_mask: int
var _original_layers: Dictionary[int, int] = {}
var _npc_parts: Dictionary[int, bool] = {}
var _light_masks: Dictionary[Light3D, int] = {}
var _cut_wall_shadows: Dictionary[GeometryInstance3D, GeometryInstance3D.ShadowCastingSetting] = {}
var _lighting_isolated := false
var _pieces: Dictionary[Node3D, Dictionary] = {}
var _walls: Array[Node3D] = []
var _followers: Dictionary[Node3D, Array] = {}
var _sensors: Array[Node3D] = []
var _entry_outlines: Array[PackedVector2Array] = []
var _hero_parts: Array = []
var _player: EmberPlayer
var _hero_id := ""
var _isolate := false
var _standalone := false
var _wall_cutout: WallCutout
var _sims_walls := false
var _upper_storey_y := 0.0
var _surface_floors := PackedFloat32Array()
var _surface_floor := 0.0
var _layers_dirty := true
var _roof_visible_in_view := false
var _volume: Area3D
var _basement_floors := PackedFloat32Array()
var _basement_floor := 0.0
var _active_mask: int
var _blend: ViewBlend
var _exterior_glimpses := false
var _exterior: ExteriorView
var _facade_openings: Array[Dictionary] = []
var _sun: DirectionalLight3D
var _sun_layers := -1
var _bounce: OmniLight3D
var _bounce_lamps: Array[Light3D] = []
var _next_bounce_sample := 0


func setup(area: Area3D, isolate: bool, character_wall_cutout: bool, upper_storey_y: float, exterior_glimpses := false) -> void:
	_volume = area
	_house = area.get_parent()
	_rooms = _house.get_node_or_null("Комнаты") as Node3D
	var shell: PackedVector2Array = _house.get_meta(SHELL_META, PackedVector2Array())
	_entry_outlines.assign(area.get("connected_entry_outlines"))
	if _entry_outlines.is_empty() and not shell.is_empty(): _entry_outlines.append(shell)
	_isolate = isolate
	_exterior_glimpses = isolate and exterior_glimpses
	_upper_storey_y = upper_storey_y
	if character_wall_cutout: _wall_cutout = WallCutout.new()
	for child in area.get_children():
		if child is CollisionPolygon3D or (child is CollisionShape3D and child.shape is BoxShape3D):
			_sensors.append(child)


func setup_standalone(rooms: Node3D) -> void:
	_rooms = rooms
	_house = rooms.get_parent()
	_standalone = true
	_isolate = true
	_wall_cutout = WallCutout.new()


func enter(player: EmberPlayer, distance: float, polar: float) -> void:
	leave(true)
	_rig = player.camera_rig
	if not is_instance_valid(_rig): return
	_camera = _rig.view_camera()
	if not is_instance_valid(_camera): return
	var previous: RefCounted = _camera.get_meta(OWNER) if _camera.has_meta(OWNER) else null
	if previous != null and previous != self: previous.leave(true)
	_camera.set_meta(OWNER, self)
	_player = player
	_rig.set_interior_view(distance, polar)
	if _isolate:
		_outdoor_mask = _camera.cull_mask
		_outdoor_environment = _camera.environment
		_backdrop = _isolated_environment()
	_register_house()
	if _isolate and not _standalone: _register_daylight_openings()
	_set_wall_materials()
	_refresh_party()
	update()


func set_wall_view(remove_foreground: bool) -> void:
	if _sims_walls == remove_foreground: return
	_sims_walls = remove_foreground
	_layers_dirty = true
	if not is_instance_valid(_player): return
	_set_wall_materials()
	update()


func update() -> void:
	if not is_instance_valid(_camera) or not is_instance_valid(_player): return
	if _isolate and not _lighting_isolated and _camera.cull_mask in [INTERIOR_LAYER, BASEMENT_LAYER]:
		_isolate_room_lighting()
		_refresh_party()
		_layers_dirty = true
	if _hero_id != _player.controlled_hero_id: _refresh_party()
	var relative_y := _house.to_local(_player.global_position).y
	var previous_surface := _surface_floor
	var previous_basement := _basement_floor
	_surface_floor = _above_floor(relative_y)
	_basement_floor = _below_floor(relative_y)
	var actors: Array[Node3D] = [_player]
	if _isolate:
		var show_roof: bool = is_instance_valid(_volume) and not _volume.is_revealed() and _basement_floor >= 0.0
		if show_roof != _roof_visible_in_view:
			_roof_visible_in_view = show_roof
			_layers_dirty = true
		if _layers_dirty or previous_surface != _surface_floor or previous_basement != _basement_floor:
			_update_house_layers()
		elif _sims_walls:
			_update_foreground_walls()
	for follower: Node3D in _followers:
		if not is_instance_valid(follower): continue
		var inside := contains_point(follower.global_position)
		var floor_y := _house.to_local(follower.global_position).y
		var mask := BASEMENT_LAYER if floor_y < -0.30 else INTERIOR_LAYER
		var on_floor := _above_floor(floor_y) == _surface_floor if mask == INTERIOR_LAYER \
			else _below_floor(floor_y) == _basement_floor
		if _isolate: _set_layers(_followers[follower], mask if inside and on_floor else 0)
		if inside and on_floor and follower.visible and (mask == BASEMENT_LAYER) == (_basement_floor < 0.0):
			actors.append(follower)
	if _wall_cutout != null and not _sims_walls: _wall_cutout.set_actors(actors, _player.tile_size)
	if _isolate:
		_update_npc_layers()
		var mask := BASEMENT_LAYER if _basement_floor < 0.0 else INTERIOR_LAYER
		if _active_mask != mask:
			_stop_exterior_view()
			_active_mask = mask
			_next_bounce_sample = 0
			if is_instance_valid(_bounce): _bounce.hide()
			_blend_to(mask, _backdrop)
		if _exterior_glimpses and _camera.cull_mask == INTERIOR_LAYER and mask == INTERIOR_LAYER \
				and DisplayServer.get_name() != "headless":
			_update_exterior_view()
		_update_daylight(mask == INTERIOR_LAYER and _camera.cull_mask == INTERIOR_LAYER)
		if _camera.cull_mask == mask: _update_bounce(mask)


func _update_exterior_view() -> void:
	if not is_instance_valid(_exterior):
		_exterior = ExteriorView.new()
		_rig.add_child(_exterior)
		_exterior.setup(_camera, _outdoor_environment, _outdoor_mask, INTERIOR_LAYER, BASEMENT_LAYER, _walls, _house)
	var map := _rig.occlusion_map as EmberMapLoader
	var reach := map.exterior_view_distance_m if map != null else ExteriorView.DEFAULT_REACH_M
	var blur := map.exterior_blur_percent if map != null else 36.0
	var darkness := map.exterior_darkness_percent if map != null else 45.0
	_exterior.update_view(_player, _house, _surface_floor, reach, blur, darkness)


func _stop_exterior_view() -> void:
	if not is_instance_valid(_exterior): return
	_exterior.stop()
	_exterior.queue_free()
	_exterior = null


func leave(immediate := false) -> void:
	if is_instance_valid(_blend): _blend.finish()
	_stop_exterior_view()
	for opening in _facade_openings:
		var fill := opening.get("fill") as SpotLight3D
		if is_instance_valid(fill):
			fill.hide()
			fill.queue_free()
	_facade_openings.clear()
	if is_instance_valid(_bounce):
		_bounce.hide()
		_bounce.queue_free()
	_bounce = null
	_bounce_lamps.clear()
	_next_bounce_sample = 0
	if not is_instance_valid(_camera) or not _camera.is_inside_tree():
		_restore()
		return
	if is_instance_valid(_rig): _rig.set_interior_view(0.0, 0.0)
	_player = null
	if _wall_cutout != null: _wall_cutout.restore()
	if _isolate:
		_blend_to(_outdoor_mask, _outdoor_environment, _restore, immediate, _release_room_lighting)
	else:
		_restore()


func _restore() -> void:
	_release_room_lighting()
	_sun = null
	for id in _original_layers:
		var instance := instance_from_id(id) as VisualInstance3D
		if is_instance_valid(instance): instance.layers = _original_layers[id]
	_original_layers.clear()
	_npc_parts.clear()
	_pieces.clear()
	_walls.clear()
	_followers.clear()
	_hero_parts.clear()
	_basement_floors.clear()
	_surface_floors.clear()
	_basement_floor = 0.0
	_surface_floor = 0.0
	_layers_dirty = true
	_active_mask = 0
	_rig = null
	if is_instance_valid(_camera) and _camera.has_meta(OWNER) and _camera.get_meta(OWNER) == self:
		_camera.remove_meta(OWNER)
	_camera = null


func _isolate_room_lighting() -> void:
	_lighting_isolated = true
	if is_instance_valid(_sun) and _sun.shadow_enabled and (_sun.layers & _outdoor_mask) != 0:
		_sun_layers = _sun.layers
		_sun.layers |= INTERIOR_LAYER
	var scene := _house.get_tree().current_scene
	if scene == null: return
	for node in scene.find_children("*", "Light3D", true, false):
		var light := node as Light3D
		if light is DirectionalLight3D or light.light_cull_mask == 0: continue
		var original := light.light_cull_mask
		var indoors := _house.is_ancestor_of(light) and contains_point(light.global_position)
		light.light_cull_mask = original | VIEW_LAYERS if indoors else original & ~VIEW_LAYERS
		if indoors and (light is OmniLight3D or light is SpotLight3D): _bounce_lamps.append(light)
		_light_masks[light] = original


func _release_room_lighting() -> void:
	if not _lighting_isolated: return
	if _sun_layers != -1 and is_instance_valid(_sun): _sun.layers = _sun_layers
	_sun_layers = -1
	for mesh in _cut_wall_shadows:
		if is_instance_valid(mesh): mesh.cast_shadow = _cut_wall_shadows[mesh]
	_cut_wall_shadows.clear()
	for light in _light_masks:
		if is_instance_valid(light): light.light_cull_mask = _light_masks[light]
	_light_masks.clear()
	for id in _original_layers:
		var instance := instance_from_id(id) as VisualInstance3D
		if is_instance_valid(instance): instance.layers |= _original_layers[id]
	_lighting_isolated = false


func _isolated_environment() -> Environment:
	var source := _outdoor_environment
	if source == null: source = _camera.get_world_3d().environment
	var backdrop := source.duplicate() as Environment if source != null else Environment.new()
	if backdrop.sky != null and backdrop.background_mode == Environment.BG_SKY:
		if backdrop.ambient_light_source == Environment.AMBIENT_SOURCE_BG:
			backdrop.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		if backdrop.reflected_light_source == Environment.REFLECTION_SOURCE_BG:
			backdrop.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	backdrop.background_mode = Environment.BG_COLOR
	backdrop.background_color = Color.BLACK
	backdrop.fog_enabled = false
	backdrop.volumetric_fog_enabled = false
	if backdrop.ambient_light_source != Environment.AMBIENT_SOURCE_DISABLED:
		backdrop.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		backdrop.ambient_light_sky_contribution = 0.0
		backdrop.ambient_light_energy *= 0.62
	if not backdrop.ssao_enabled:
		backdrop.ssao_enabled = true
		backdrop.ssao_radius = 0.42 * _player.tile_size
		backdrop.ssao_intensity = 1.35
	return backdrop


func _register_daylight_openings() -> void:
	var map := _rig.occlusion_map as EmberMapLoader
	_sun = map.world_sun_node() if map != null else null
	var unit := _player.tile_size
	for wall in _walls:
		if not Plot.is_exterior_wall(wall, _house): continue
		var kind := Plot.placed_opening_kind(wall)
		var door := wall.get_node_or_null(^"НаружнаяДверь") as EmberInteract
		if kind != Plot.WALL_WINDOW and (door == null or door.swing_leaf() == null): continue
		var shape := Plot.placed_opening_options(wall, unit)
		var center := wall.to_global(Vector3(shape.center, 0.10, 0.0) * unit)
		var normal := wall.global_basis.z.normalized()
		var positive := contains_point(center + normal * 0.36 * unit)
		var negative := contains_point(center - normal * 0.36 * unit)
		if positive == negative: continue
		_facade_openings.append({"wall": wall, "shape": shape, "kind": kind, "door": door,
			"level": _pieces[wall].level, "side": 1.0 if positive else -1.0})


func _update_daylight(surface: bool) -> void:
	# Create the fills after the room has isolated its authored light layers.
	if not _lighting_isolated or _facade_openings.is_empty(): return
	var energy := 0.0
	var tint := Color(0.89, 0.94, 1.0)
	if surface:
		var sky := _outdoor_environment if _outdoor_environment != null else _camera.get_world_3d().environment
		energy = 0.72 * sky.ambient_light_energy if sky != null else 0.0
		if is_instance_valid(_sun) and _sun.is_visible_in_tree():
			energy += 0.63 * _sun.light_energy
			tint = tint.lerp(_sun.light_color, 0.50)
	var map := _rig.occlusion_map as EmberMapLoader
	var door_strength := map.interior_door_fill_percent * 0.01 if map != null else 1.0
	var unit := _player.tile_size
	for opening in _facade_openings:
		var fill := opening.get("fill") as SpotLight3D
		var strength := _opening_fill_strength(opening, door_strength, unit) if energy > 0.0 else 0.0
		if strength <= 0.0:
			if is_instance_valid(fill): fill.hide()
			continue
		if not is_instance_valid(fill):
			fill = _make_daylight(opening, unit)
			opening.fill = fill
		fill.light_energy = energy * strength
		fill.light_color = tint
		fill.show()


func _opening_fill_strength(opening: Dictionary, door_strength: float, unit: float) -> float:
	var wall := opening.wall as Node3D
	if not is_instance_valid(wall) or absf(float(opening.level) - _surface_floor) > 0.12 * unit:
		return 0.0
	if opening.kind == Plot.WALL_WINDOW:
		# An authored window keeps its own light. The shared fill follows the shutters.
		var options: Dictionary = wall.get_meta(Plot.OPENING_META, {})
		return 0.0 if opening.shape.has("daylight") or int(options.get("shutters", 0)) == 2 else 1.0
	var door := opening.door as EmberInteract
	var leaf := door.swing_leaf() if is_instance_valid(door) else null
	return door_strength * _door_light_share(leaf)


func _make_daylight(opening: Dictionary, unit: float) -> SpotLight3D:
	var wall := opening.wall as Node3D
	var shape: Dictionary = opening.shape.duplicate()
	# Position the fill just inside the upper part of the actual opening.
	shape.bottom = float(shape.bottom) + float(shape.height) * 0.40
	var fill := WindowLight.beam(shape, opening.side, 32.0, 0.0, 0.0, Color.WHITE, -0.28)
	fill.name = "InteriorDaylight_%s" % wall.name
	var pose := fill.transform
	pose.origin *= unit
	fill.layers = INTERIOR_LAYER
	fill.light_cull_mask = INTERIOR_LAYER
	fill.light_volumetric_fog_energy = 0.0
	fill.light_specular = 0.0
	fill.shadow_enabled = false
	fill.spot_range = 5.6 * unit
	fill.spot_angle = 70.0
	fill.spot_angle_attenuation = 1.35
	fill.spot_attenuation = 0.85
	_rig.add_child(fill)
	fill.top_level = true
	fill.global_transform = Transform3D(wall.global_basis.orthonormalized(), wall.global_position) * pose
	return fill


func _update_bounce(mask: int) -> void:
	var map := _rig.occlusion_map as EmberMapLoader
	var strength := map.interior_bounce_strength if map != null else 7.0
	if strength <= 0.0:
		if is_instance_valid(_bounce): _bounce.hide()
		_next_bounce_sample = 0
		return
	var now := Time.get_ticks_msec()
	if now < _next_bounce_sample: return
	_next_bounce_sample = now + BOUNCE_SAMPLE_MS
	var unit := _player.tile_size
	var floor_y := _basement_floor if mask == BASEMENT_LAYER else _surface_floor
	var space := _camera.get_world_3d().direct_space_state
	var sample := _sun_bounce(space, unit) if mask == INTERIOR_LAYER else {}
	for lamp in _bounce_lamps:
		sample = _stronger_bounce(sample, _lamp_bounce(lamp, space, mask, floor_y, unit))
	if sample.is_empty():
		if is_instance_valid(_bounce): _bounce.hide()
		return
	if not is_instance_valid(_bounce):
		_bounce = OmniLight3D.new()
		_bounce.name = "InteriorBounce"
		_bounce.light_specular = 0.0
		_bounce.light_volumetric_fog_energy = 0.0
		_bounce.omni_attenuation = 0.85
		_rig.add_child(_bounce)
		_bounce.top_level = true
	_bounce.layers = mask
	_bounce.light_cull_mask = mask
	_bounce.shadow_caster_mask = mask
	_bounce.shadow_enabled = map != null and map.interior_bounce_shadows
	_bounce.omni_range = BOUNCE_RANGE_M * unit
	_bounce.global_position = sample.position
	_bounce.light_energy = minf(2.0, sample.energy) * clampf(strength * 0.01, 0.0, 1.0)
	_bounce.light_color = sample.color * (map.interior_bounce_color if map != null else Color.WHITE)
	_bounce.show()


func _sun_bounce(space: PhysicsDirectSpaceState3D, unit: float) -> Dictionary:
	if _sun_layers == -1 or not is_instance_valid(_sun) or not _sun.is_visible_in_tree() \
			or _sun.light_energy <= 0.0 or _sun.sky_mode == DirectionalLight3D.SKY_MODE_SKY_ONLY \
			or (_sun.light_cull_mask & INTERIOR_LAYER) == 0: return {}
	var ray := -_sun.global_basis.z.normalized()
	if ray.y >= -0.08: return {}
	var best := {}
	for opening in _facade_openings:
		var wall := opening.wall as Node3D
		if not is_instance_valid(wall) or absf(float(opening.level) - _surface_floor) > 0.12 * unit: continue
		var inward := wall.global_basis.z.normalized() * float(opening.side)
		if ray.dot(inward) < 0.10: continue
		var shape: Dictionary = opening.shape
		var x := float(shape.center)
		if opening.kind == Plot.WALL_WINDOW:
			var options: Dictionary = wall.get_meta(Plot.OPENING_META, {})
			if int(options.get("shutters", 0)) == 2: continue
		else:
			var door := opening.door as EmberInteract
			var leaf := door.swing_leaf() if is_instance_valid(door) else null
			if leaf == null: continue
			var clear := _door_light_share(leaf)
			if clear < 0.16: continue
			var hinge := wall.to_local(leaf.global_position).x / unit
			x -= signf(hinge - x) * float(shape.width) * (1.0 - clear) * 0.5
		var center := wall.to_global(Vector3(x, float(shape.bottom) + 0.61 * float(shape.height), 0.0) * unit)
		if center.distance_to(_player.global_position) > 9.0 * unit: continue
		var wall_body := wall.get_node_or_null(^"Wall") as StaticBody3D
		var exclude: Array[RID] = []
		if wall_body != null: exclude.append(wall_body.get_rid())
		var sky := PhysicsRayQueryParameters3D.create(center, center - ray * 120.0 * unit, 1, exclude)
		if not space.intersect_ray(sky).is_empty(): continue
		var hit := PhysicsRayQueryParameters3D.create(center, center + ray * 9.0 * unit, 1, exclude)
		best = _stronger_bounce(best, _bounce_hit(space.intersect_ray(hit), _sun.light_color,
			_sun.light_energy, _surface_floor, unit))
	return best


static func _door_light_share(leaf: AnimatableBody3D) -> float:
	return 1.0 - cos(minf(absf(leaf.rotation.y), PI * 0.5)) if is_instance_valid(leaf) else 0.0


func _lamp_bounce(lamp: Light3D, space: PhysicsDirectSpaceState3D, mask: int,
		floor_y: float, unit: float) -> Dictionary:
	if not is_instance_valid(lamp) or not lamp.is_visible_in_tree() or lamp.light_energy <= 0.0 \
			or (lamp.layers & mask) == 0 or (lamp.light_cull_mask & mask) == 0: return {}
	if lamp.global_position.distance_to(_player.global_position) > 9.0 * unit: return {}
	var spot := lamp as SpotLight3D
	var direction := -spot.global_basis.z.normalized() if spot != null else Vector3.DOWN
	var reach := spot.spot_range if spot != null else (lamp as OmniLight3D).omni_range
	var origin := lamp.global_position
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + direction * reach, 1))
	return _bounce_hit(hit, lamp.light_color, lamp.light_energy, floor_y, unit)


func _bounce_hit(hit: Dictionary, tint: Color, energy: float, floor_y: float, unit: float) -> Dictionary:
	if hit.is_empty(): return {}
	# Move the secondary emitter into the room so its light can reach near the hit.
	var position: Vector3 = hit.position + Vector3(hit.normal) * 0.46 * unit
	var height := _house.to_local(position).y - floor_y
	if height < 0.0 or height > 3.1 * unit or not contains_point(position): return {}
	var score := minf(2.0, energy) / (1.0 + position.distance_to(_player.global_position) / (BOUNCE_RANGE_M * unit))
	return {"position": position, "color": tint, "energy": energy, "score": score}


func _stronger_bounce(previous: Dictionary, candidate: Dictionary) -> Dictionary:
	return candidate if float(candidate.get("score", 0.0)) > float(previous.get("score", 0.0)) else previous


func _blend_to(mask: int, environment: Environment, done := Callable(), immediate := false,
		switched := Callable()) -> void:
	if is_instance_valid(_blend): _blend.finish()
	if immediate or DisplayServer.get_name() == "headless" or _camera.cull_mask == mask:
		if switched.is_valid(): switched.call()
		_camera.cull_mask = mask
		_camera.environment = environment
		if done.is_valid(): done.call()
		return
	_blend = ViewBlend.new()
	_rig.add_child(_blend)
	_blend.start(_camera, mask, environment, done, switched)


func _register_house() -> void:
	_surface_floors.append(0.0)
	if _rooms != null:
		for part: Node3D in FloorView.part_elevations(_rooms):
			var level := _house.to_local(part.global_position).y
			_register_piece(part, level)
			if not str(part.name).begins_with("Комната"): continue
			if level < -0.10 and not level in _basement_floors: _basement_floors.append(level)
			if level > 0.10 and not level in _surface_floors: _surface_floors.append(level)
		_basement_floors.sort()
		if _surface_floors.size() == 1 and _upper_storey_y > 0.10: _surface_floors.append(_upper_storey_y)
		_surface_floors.sort()
	if _standalone: return
	for part in _house.get_children():
		if not part is Node3D or part == _rooms or part is Area3D or part.name in [&"PlotFloor", &"Подход", &"КаменнаяОтмостка"] 				or part.has_meta(&"_ember_house_balcony") or part.has_meta(&"_ember_house_yard_wall") \
				or part.has_meta(&"gutter_drain") or part.has_node("Column") or part.has_node("Cornice"):
			continue
		if part.has_meta(CONNECTED_BRANCH):
			for section in part.get_children():
				var level_y: float = section.position.y
				var floors := PackedFloat32Array([level_y])
				for rise: float in section.get_meta(SHELL_STOREYS_META, PackedFloat32Array()):
					var current := floors[-1]
					if current > 0.10 and not Array(_surface_floors).any(func(y: float): return absf(y - current) < 0.015):
						_surface_floors.append(current)
					floors.append(floors[-1] + rise)
				for detail in section.get_children():
					if detail.name == &"Комнаты":
						var elevations := FloorView.part_elevations(detail)
						for room: Node3D in elevations: _register_piece(room, level_y + elevations[room])
					elif detail is Node3D and not detail is Area3D:
						var index := int(detail.get_meta(STOREY_META, 0))
						_register_piece(detail, floors[clampi(index, 0, floors.size() - 1)])
			continue
		var level: float = part.position.y
		if part.has_meta(STOREY_META):
			var index := int(part.get_meta(STOREY_META))
			if index >= 0 and index < _surface_floors.size(): level = _surface_floors[index]
		_register_piece(part, level)
	_surface_floors.sort()


func _register_piece(part: Node3D, level: float) -> void:
	if part.is_in_group(EmberMapLoader.WORLD_NPC_GROUP): return
	var wall := part.has_node("Wall")
	if wall: _walls.append(part)
	if _isolate:
		var visuals := _visuals(part, true)
		if wall and part.get_parent() == _house:
			for attachment in part.get_children():
				if attachment.has_meta(&"_ember_wall_decor_asset"):
					visuals = visuals.filter(func(instance: VisualInstance3D) -> bool:
						return instance != attachment and not attachment.is_ancestor_of(instance))
		_pieces[part] = {"parts": visuals, "level": level, "wall": wall, "stair": part is StairFlight}


func _update_house_layers() -> void:
	_layers_dirty = false
	var below_y := _basement_floor
	if below_y == 0.0 and not _basement_floors.is_empty(): below_y = _basement_floors[-1]
	var storey_index := _surface_floors.find(_surface_floor)
	var below_index := _basement_floors.find(below_y)
	var connecting_surface := _surface_floors[storey_index - 1] if storey_index > 0 else below_y
	var connecting_basement := _basement_floors[below_index - 1] if below_index > 0 else INF
	# Write parent parts before nested pieces such as the guard at a stair opening.
	for part: Node3D in _pieces:
		var entry: Dictionary = _pieces[part]
		var y: float = entry.level
		var stair: bool = entry.stair
		var on_surface := y >= _surface_floor - 0.10 and _surface_floor == _authored_floor(y)
		on_surface = on_surface or (stair and absf(y - connecting_surface) < 0.08)
		if storey_index == 0 and part.has_meta(FloorView.GALLERY_DECK_META): on_surface = true
		if storey_index == 1 and part.has_meta(FloorView.HALL_ROOM_META): on_surface = true
		if _roof_visible_in_view and part.name == &"PlotRoof":
			on_surface = storey_index == _surface_floors.size() - 1
		var below := below_y < 0.0 and (absf(y - below_y) < 0.08 or (stair and absf(y - connecting_basement) < 0.08))
		entry.mask = (INTERIOR_LAYER if on_surface else 0) | (BASEMENT_LAYER if below else 0)
		entry.cut = entry.wall and _sims_walls and _between_camera_and_party(part)
		_apply_piece_layers(entry)


func _update_foreground_walls() -> void:
	for wall in _walls:
		var entry: Dictionary = _pieces[wall]
		var cut := _between_camera_and_party(wall)
		if cut == entry.cut: continue
		entry.cut = cut
		_apply_piece_layers(entry)


func _apply_piece_layers(entry: Dictionary) -> void:
	for instance: VisualInstance3D in entry.parts:
		if not is_instance_valid(instance): continue
		var mesh := instance as GeometryInstance3D
		if mesh != null:
			var shadow: GeometryInstance3D.ShadowCastingSetting = _cut_wall_shadows.get(mesh, mesh.cast_shadow)
			# Open up the camera view while retaining the roof, walls and moving
			# door leaf in the sun's native shadow pass.
			if _sun_layers != -1 and entry.cut and (int(entry.mask) & INTERIOR_LAYER) != 0 \
					and shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				if not _cut_wall_shadows.has(mesh):
					_cut_wall_shadows[mesh] = shadow
					mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				_set_instance_layers(mesh, INTERIOR_LAYER)
				continue
			if _cut_wall_shadows.erase(mesh): mesh.cast_shadow = shadow
			if _sun_layers != -1 and shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				mesh.layers = _original_layers[mesh.get_instance_id()] | INTERIOR_LAYER
				continue
		_set_instance_layers(instance, 0 if entry.cut and not instance is Light3D else entry.mask)


func _authored_floor(y: float) -> float:
	for i in range(_surface_floors.size() - 1, 0, -1):
		if y >= _surface_floors[i] - 0.04: return _surface_floors[i]
	return 0.0


func _above_floor(y: float) -> float:
	for i in range(_surface_floors.size() - 1, 0, -1):
		var floor_y := _surface_floors[i]
		if y >= floor_y - (0.34 if floor_y <= _surface_floor else 0.17): return floor_y
	return 0.0


func _between_camera_and_party(wall: Node3D) -> bool:
	var normal := wall.global_basis.z.normalized()
	var origin := wall.global_position
	var ends: PackedVector3Array = wall.get_meta(ARC_ENDS_META, PackedVector3Array())
	if ends.size() == 4:
		var a := wall.to_global(ends[0])
		var b := wall.to_global(ends[2])
		origin = (a + b) * 0.5
		normal = a.direction_to(b).cross(Vector3.UP).normalized()
	var side := normal.dot(_camera.global_position - origin)
	var party_side := normal.dot(_player.global_position - origin)
	return side * party_side < -0.015


func _below_floor(relative_y: float) -> float:
	if _basement_floors.is_empty() or relative_y >= (-0.14 if _basement_floor < 0.0 else -0.28): return 0.0
	var floor_y := _basement_floors[0]
	for level in _basement_floors:
		if relative_y >= level - (0.30 if level == _basement_floor else 0.17): floor_y = level
	return floor_y


func _set_wall_materials() -> void:
	if _wall_cutout == null: return
	_wall_cutout.restore()
	if _sims_walls: return
	for wall in _walls:
		_wall_cutout.include(wall.find_children("*", "MeshInstance3D", true, false))


func _visuals(branch: Node3D, building := false) -> Array:
	var found := branch.find_children("*", "VisualInstance3D", true, false)
	if branch is VisualInstance3D: found.push_front(branch)
	if building:
		found = found.filter(func(instance: Node) -> bool:
			var parent := instance.get_parent()
			while parent != null and parent != branch:
				if parent.is_in_group(EmberMapLoader.WORLD_NPC_GROUP): return false
				parent = parent.get_parent()
			return true)
	for instance: VisualInstance3D in found:
		_remember_layers(instance)
	return found


func _remember_layers(instance: VisualInstance3D) -> void:
	var id := instance.get_instance_id()
	if not _original_layers.has(id): _original_layers[id] = instance.layers


func _update_npc_layers() -> void:
	var current: Dictionary[int, bool] = {}
	for npc: Node3D in _house.get_tree().get_nodes_in_group(EmberMapLoader.WORLD_NPC_GROUP):
		if not npc.is_visible_in_tree() or not contains_point(npc.global_position): continue
		var height := _house.to_local(npc.global_position).y
		var basement := _below_floor(height)
		var mask := BASEMENT_LAYER if basement < 0.0 else INTERIOR_LAYER
		if basement != _basement_floor or (mask == INTERIOR_LAYER and _above_floor(height) != _surface_floor):
			continue
		for part: GeometryInstance3D in npc.find_children("*", "GeometryInstance3D", true, false):
			_remember_layers(part)
			_set_instance_layers(part, mask)
			current[part.get_instance_id()] = true
	# The street view uses the original layers as soon as a civilian goes out.
	# Instance IDs can also be discarded safely when their model streamed out.
	for id in _npc_parts:
		if current.has(id): continue
		var part := instance_from_id(id) as GeometryInstance3D
		if is_instance_valid(part): part.layers = _original_layers[id]
		_original_layers.erase(id)
	_npc_parts = current


func _refresh_party() -> void:
	_hero_id = _player.controlled_hero_id
	if _isolate:
		_set_layers(_hero_parts, 0)
		_hero_parts = _visuals(_player)
		_set_layers(_hero_parts, VIEW_LAYERS)
		for parts: Array in _followers.values(): _set_layers(parts, 0)
	_followers.clear()
	if is_instance_valid(_player.party_followers):
		for child in _player.party_followers.get_children():
			if child is Node3D: _followers[child] = _visuals(child) if _isolate else []


func contains_point(world: Vector3) -> bool:
	if not _entry_outlines.is_empty():
		var local := _house.to_local(world)
		if local.y >= -0.12:
			var point := Vector2(local.x, local.z)
			if not _entry_outlines.any(func(outline: PackedVector2Array): return _past_entry_edge(point, outline)): return false
	var at := world + Vector3.UP * 0.12
	for sensor in _sensors:
		var local: Vector3 = sensor.to_local(at)
		if sensor is CollisionPolygon3D:
			if absf(local.z) <= sensor.depth * 0.5 and Geometry2D.is_point_in_polygon(Vector2(local.x, local.y), sensor.polygon):
				return true
		elif sensor is CollisionShape3D:
			var half := (sensor.shape as BoxShape3D).size * 0.5
			if absf(local.x) < half.x and absf(local.y) < half.y and absf(local.z) < half.z: return true
	if _standalone: return FloorView.contains_underground(_rooms, world)
	return _sensors.is_empty()


func _past_entry_edge(point: Vector2, outline: PackedVector2Array) -> bool:
	if not Geometry2D.is_point_in_polygon(point, outline): return false
	# The body is allowed to touch a sensor while still outside the threshold.
	for i in outline.size():
		var closest := Geometry2D.get_closest_point_to_segment(point, outline[i], outline[(i + 1) % outline.size()])
		if point.distance_squared_to(closest) < ENTRY_INSET_M * ENTRY_INSET_M: return false
	return true


func _set_layers(parts: Array, mask: int) -> void:
	for instance: VisualInstance3D in parts: _set_instance_layers(instance, mask)


func _set_instance_layers(instance: VisualInstance3D, mask: int) -> void:
	if not is_instance_valid(instance): return
	var layers: int = mask if _lighting_isolated and mask != 0 and not instance is Light3D \
		else _original_layers[instance.get_instance_id()] | mask
	if instance.layers != layers: instance.layers = layers
