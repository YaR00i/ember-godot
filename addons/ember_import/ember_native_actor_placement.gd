@tool
extends RefCounted

const FIELD_ENCOUNTER := preload("res://scripts/ember_field_encounter.gd")
const FIELD_ENEMY := preload("res://scripts/ember_shore_boar.gd")
const CIVILIAN_ACTIVITY := preload("res://scripts/ember_civilian_activity.gd")
const QUEST_GIVER := preload("res://scripts/ember_quest_giver_interact.gd")
const BOAR_PROFILE := preload("res://content/animals/boar.tres")
const CIVILIAN_MODEL := preload("res://prefabs/items/shore_keeper_visual.tscn")
const FOX_MODEL := preload("res://prefabs/creatures/forest_fox.tscn")
const BEAVER_MODEL := preload("res://prefabs/creatures/bank_beaver.tscn")
const PLACEMENT := &"ember_actor_placement"
const ROUTE_POINT := &"ember_actor_route_point"


static func library(enemies: bool) -> Array[Dictionary]:
	if not enemies:
		var civilians: Array[Dictionary] = [
			{"name": "Мирный житель", "tip": "Стоит на месте до задания маршрута.", "dialogue": ""},
			{"name": "Путник", "tip": "Готовый разговор. Маршрут задаётся на карте.", "dialogue": "lake_milen_chat"},
		]
		for card in EmberCivilianCard.library():
			civilians.append({"name": card.display_name, "tip": card.civilian_id, "civilian": card})
		return civilians
	var result: Array[Dictionary] = []
	var units := {}
	for unit in EmberCombatUnitCatalog.resources("enemy"):
		units[unit.unit_id] = unit
	for file in ResourceLoader.list_directory(EmberEncounterCatalog.ROOT):
		if file.get_extension() != "tres":
			continue
		var encounter := load(EmberEncounterCatalog.ROOT.path_join(file)) as EmberEncounterResource
		if (
			encounter == null or not encounter.repeatable or encounter.enemy_unit_ids.is_empty()
			or encounter.battlefield == null or not encounter.passage_unit_id.is_empty()
			or encounter.arena_scene == null or encounter.encounter_id.is_empty()
		):
			continue
		var roster: Array[EmberCombatUnitResource] = []
		var names := PackedStringArray()
		for id in encounter.enemy_unit_ids:
			var unit := units.get(id) as EmberCombatUnitResource
			if unit != null:
				roster.append(unit)
				names.append(unit.display_name)
		if roster.size() == encounter.enemy_unit_ids.size():
			var title := names[0] if names.size() == 1 else encounter.display_name
			result.append({"name": title, "tip": "%s · %s" % [encounter.display_name, ", ".join(names)],
				"encounter": encounter, "roster": roster})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.name < b.name)
	return result


static func create(card: Dictionary, local_positions: Array[Vector3] = []) -> Node3D:
	var placement_id := Crypto.new().generate_random_bytes(12).hex_encode()
	var root := _enemy(card, placement_id, local_positions) if card.has("encounter") else _civilian(card)
	root.name = "%s_%s" % ["Enemy" if card.has("encounter") else "NPC", placement_id.left(8)]
	root.set_meta(PLACEMENT, true)
	return root


static func actor(root: Node3D) -> CharacterBody3D:
	var placed := members(root)
	return placed[0] if not placed.is_empty() else null


static func members(root: Node3D) -> Array[CharacterBody3D]:
	if root is CharacterBody3D:
		return [root]
	var result: Array[CharacterBody3D] = []
	for child in root.get_children():
		if child is CharacterBody3D:
			result.append(child)
	result.sort_custom(func(a: CharacterBody3D, b: CharacterBody3D) -> bool:
		return int(a.get("encounter_member_index")) < int(b.get("encounter_member_index")))
	return result


static func route_property(root: Node3D) -> StringName:
	return &"route" if root is CharacterBody3D else &"patrol_points"


static func marker(local_position: Vector3) -> Marker3D:
	var point := Marker3D.new()
	point.name = "Point_%s" % Crypto.new().generate_random_bytes(4).hex_encode()
	point.set_meta(ROUTE_POINT, true)
	point.position = local_position
	return point


static func _civilian(card: Dictionary) -> CharacterBody3D:
	var npc := CharacterBody3D.new()
	npc.set_script(CIVILIAN_ACTIVITY)
	npc.collision_mask = 3
	npc.set("map_path", ^"../..")
	var civilian := card.get("civilian") as EmberCivilianCard
	if civilian != null:
		npc.set("civilian_card", civilian)
		var visual := Node3D.new()
		visual.name = "Visual"
		npc.add_child(visual)
	else:
		npc.set("activity_text", card.name)
		_add_model(npc, CIVILIAN_MODEL)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.24
	shape.height = 1.38
	_add_shape(npc, "BodyShape", shape, 0.69)
	_add_label(npc, "Activity", card.name, 1.82)
	var talk := QUEST_GIVER.new() as EmberInteract
	talk.name = "Talk"
	talk.kind = "talk"
	talk.set("display_name", str(card.name))
	talk.script_id = card.get("dialogue", "")
	talk.collision_layer = 0
	talk.collision_mask = 0
	talk.monitoring = false
	npc.add_child(talk)
	var reach := SphereShape3D.new()
	reach.radius = 0.58
	_add_shape(talk, "Shape", reach, 0.76)
	return npc


static func spawn_zone(center: Vector3, size: Vector3) -> Area3D:
	var zone := Area3D.new()
	zone.name = "SpawnZone"
	zone.position = center
	zone.collision_layer = 0
	zone.collision_mask = 2
	zone.monitorable = false
	var shape := BoxShape3D.new()
	shape.size = size
	_add_shape(zone, "Shape", shape, 0.0)
	return zone


static func _enemy(card: Dictionary, placement_id: String, local_positions: Array[Vector3]) -> Node3D:
	var encounter: EmberEncounterResource = card.encounter
	var roster: Array[EmberCombatUnitResource] = card.roster
	var host := Node3D.new()
	host.set_script(FIELD_ENCOUNTER)
	host.set("encounter_id", encounter.encounter_id)
	host.set("field_corner", Vector3.ZERO)
	host.set("field_corner_local", true)
	host.set("cell_size", 1.0)
	host.set("deploy_from_world_positions", true)
	host.set("respawn_slot_id", "map_actor_" + placement_id)
	var visuals := {}
	for index in roster.size():
		var position := local_positions[index] if index < local_positions.size() else Vector3.ZERO
		var entry := new_enemy(roster[index], index, position, visuals)
		host.add_child(entry.body)
		host.add_child(entry.home)
	host.set("unit_visual_scenes", visuals)
	return host


static func new_enemy(unit: EmberCombatUnitResource, index: int, position: Vector3, visuals: Dictionary, unique := false) -> Dictionary:
	var body := _enemy_member(unit, index, position, visuals)
	if unique:
		var token := Crypto.new().generate_random_bytes(10).hex_encode()
		body.name = "Actor_" + token
		body.set("encounter_member_key", token)
	var home := marker(position)
	var route: Array[NodePath] = [NodePath("../" + str(home.name))]
	body.set("patrol_points", route)
	return {"body": body, "home": home}


static func _enemy_member(unit: EmberCombatUnitResource, index: int, position: Vector3, visuals: Dictionary) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.name = "Actor" if index == 0 else "Actor_%d" % (index + 1)
	body.position = position
	body.set_script(FIELD_ENEMY)
	body.collision_layer = 0
	body.set("encounter_member_index", index)
	if index > 0:
		body.set("encounter_member_key", str(index + 1))
	body.set("available_flag_id", "")
	body.set("defeat_flag_id", "")
	body.set("combat_unit_id", unit.unit_id)
	body.set("field_display_name", unit.display_name)
	var model := CIVILIAN_MODEL
	if unit.unit_id == "shore_boar":
		model = BOAR_PROFILE.model
		body.set("profile", BOAR_PROFILE)
	elif unit.unit_id == "lake_forest_fox":
		model = FOX_MODEL
	elif unit.unit_id == "lake_bank_beaver":
		model = BEAVER_MODEL
	var visual := Node3D.new()
	visual.name = "Visual"
	body.add_child(visual)
	var skin := model.instantiate() as Node3D
	visual.add_child(skin)
	if unit.unit_id == "shore_boar":
		skin.scale *= BOAR_PROFILE.model_scale
		skin.rotation.y += BOAR_PROFILE.model_yaw
		skin.position.y += BOAR_PROFILE.ground_offset
	else:
		visuals[unit.unit_id] = model
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.625, 0.75, 1.25) if unit.unit_id == "shore_boar" else Vector3(0.48, 0.65, 0.55)
	_add_shape(body, "Shape", shape, shape.size.y * 0.5)
	_add_label(body, "Prompt", unit.display_name, 1.35)
	return body


static func _add_model(parent: Node3D, model: PackedScene) -> void:
	var visual := model.instantiate() as Node3D
	visual.name = "Visual"
	parent.add_child(visual)


static func _add_shape(parent: Node3D, node_name: String, shape: Shape3D, height: float) -> void:
	var collision := CollisionShape3D.new()
	collision.name = node_name
	collision.shape = shape
	collision.position.y = height
	parent.add_child(collision)


static func _add_label(parent: Node3D, node_name: String, title: String, height: float) -> void:
	var label := Label3D.new()
	label.name = node_name
	label.text = title
	label.position.y = height
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.004
	parent.add_child(label)
