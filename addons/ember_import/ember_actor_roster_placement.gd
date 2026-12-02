@tool
extends RefCounted

const Placement := preload("res://addons/ember_import/ember_native_actor_placement.gd")
const Store := preload("res://addons/ember_import/ember_game_systems_store.gd")

var host: Node3D
var encounter: EmberEncounterResource
var signature := ""
var rows: Array[Dictionary] = []


func next_row() -> int:
	for index in rows.size():
		if not rows[index].get("reserve", false) and rows[index].actor == null and not rows[index].has("position"):
			return index
	return -1


func reserved_positions() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for row in rows:
		var actor := row.actor as Node3D
		if is_instance_valid(actor):
			result.append(actor.global_position)
		elif row.has("position"):
			result.append(row.position)
	return result


func prepare(root: Node) -> Dictionary:
	if not is_instance_valid(host) or not root.is_ancestor_of(host):
		return {"error": "Отряд больше не находится на этой карте."}
	var current := EmberEncounterCatalog.definition(str(host.get("encounter_id")))
	if current == null or Store.signature(current.resource_path) != signature:
		return {"error": "Встреча изменилась. Снова откройте состав."}
	var previous := _scene_state(current.encounter_id)
	var next := {"id": current.encounter_id, "members": [], "indices": {}, "markers": []}
	var units := {}
	var retained := {}
	for unit in EmberCombatUnitCatalog.resources("enemy"):
		units[unit.unit_id] = unit
	for row in rows:
		if not units.has(row.unit_id):
			return {"error": "Боец или размещение больше недоступны. Снова откройте состав."}
		if row.get("reserve", false):
			continue
		if row.actor == null:
			if not row.has("position"):
				return {"error": "Укажите места всех новых врагов."}
			var unit := units[row.unit_id] as EmberCombatUnitResource
			if unit.field_profile == null or not unit.field_profile.validation_errors().is_empty():
				return {"error": "Назначьте полевой профиль бойцу «%s»." % unit.display_name}
		elif not previous.members.has(row.actor) or row.actor.get("combat_unit_id") != row.unit_id or retained.has(row.actor):
			return {"error": "Боец или размещение больше недоступны. Снова откройте состав."}
		else:
			retained[row.actor] = true
	if current.enemy_unit_ids != encounter.enemy_unit_ids \
			or current.field_reinforcement_indices != encounter.field_reinforcement_indices:
		var copy_id := "map_roster_" + Crypto.new().generate_random_bytes(10).hex_encode()
		encounter.encounter_id = copy_id
		encounter.display_name = current.display_name.trim_suffix(" · вариант карты") + " · вариант карты"
		var path := Store.path_for("encounter", copy_id)
		if FileAccess.file_exists(path) or Store.write("encounter", encounter, path) != OK:
			return {"error": "Не удалось записать вариант встречи."}
		next.id = copy_id
	for index in rows.size():
		var row := rows[index]
		if row.get("reserve", false):
			continue
		var actor := row.actor as CharacterBody3D
		if actor == null:
			var entry := Placement.new_enemy(units[row.unit_id], index, host.to_local(row.position), true)
			actor = entry.body
			next.markers.append(entry.home)
		next.members.append(actor)
		next.indices[actor] = index
	var used := {}
	for actor in next.members:
		if actor in previous.members:
			for path: NodePath in actor.get("patrol_points"):
				var marker: Node = actor.get_node_or_null(path)
				if marker != null:
					used[marker] = true
	for actor in previous.members:
		if actor in next.members:
			continue
		for path: NodePath in actor.get("patrol_points"):
			var marker: Node = actor.get_node_or_null(path)
			if (
				marker is Marker3D and marker.get_parent() == host
				and marker.get_meta(Placement.ROUTE_POINT, false)
				and not used.has(marker) and marker not in previous.markers
			):
				previous.markers.append(marker)
	return {"previous": previous, "next": next}


func _scene_state(id: String) -> Dictionary:
	var members := Placement.members(host)
	var indices := {}
	for actor in members:
		indices[actor] = actor.get("encounter_member_index")
	return {"id": id, "members": members, "indices": indices, "markers": []}
