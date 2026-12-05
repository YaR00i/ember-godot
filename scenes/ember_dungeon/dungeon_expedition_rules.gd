extends RefCounted
## Expedition-only content selection. Combat, equipment and lessons resolve normally.

const UnitCatalog := preload("res://scripts/prototypes/ember_combat_unit_catalog.gd")
const Room := preload("res://scenes/ember_dungeon/dungeon_room_type.gd")

const ROUTE_LOOT := [
	[["cold_current_manual", "field_dressing", "coin"], ["river_guard_sword", "guide_cloak", "mint_drops", "coin"]],
	[["overflow_ward_manual", "time_healer_charm", "qingxin_tea"], ["frost_line_manual", "scout_laces", "strong_decoction"]],
	[["second_wave_manual", "time_defender_charm", "revival_spark"], ["lamplighter_staff", "sentry_seal"]],
]
const RISK_LOOT := [
	["braced_boots", "strong_decoction"], ["sentry_seal", "rain_flask", "storm_charge"],
	["sluice_apron", "lamp_oil", "field_dressing"],
]
const SECRET_LOOT := [
	["spring_bead", "qingxin_tea"], ["tarred_boots", "frost_salt", "strong_decoction"],
	["leap_boots", "revival_spark", "storm_charge"],
]
const REST_HP := 0.40
const REST_MP := 0.35


static func score(encounter: EmberEncounterResource, room: Room) -> int:
	var points := 0
	var roles := {}
	for enemy_id in encounter.enemy_unit_ids:
		var unit := UnitCatalog.resource(enemy_id)
		if unit == null:
			continue
		points += 3 + unit.combat_level + ceili(float(unit.max_hp) / 30.0) + maxi(0, unit.action_ids.size() - 2)
		if not unit.combat_consumables.is_empty():
			points += 2
		if not unit.ai_profile_id.is_empty():
			roles[unit.ai_profile_id] = true
	points += maxi(0, roles.size() - 1) * 2
	if encounter.charge_action != null or encounter.passage_action != null:
		points += 2
	points += 2 if room.pool_size != Vector2i.ZERO else 0
	points += 1 if encounter.battlefield.blocked.has(1) else 0
	return points


static func tier(floor_number: int, floor_count: int) -> int:
	return mini(2, floor_number - 1) if floor_count <= 3 else mini(2, floori(3.0 * float(floor_number - 1) / float(floor_count)))


static func rewards(role: String, mandatory: int, stage: int, roll: int) -> Array[String]:
	var result: Array[String] = []
	if mandatory >= 0:
		result.assign(ROUTE_LOOT[stage][mandatory])
	elif role == "hard":
		result.assign(RISK_LOOT[(stage + roll % 2) % RISK_LOOT.size()])
	elif role == "secret":
		result.assign(SECRET_LOOT[stage])
	return result
