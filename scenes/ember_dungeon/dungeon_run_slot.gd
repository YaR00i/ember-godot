extends RefCounted
## Dungeon-only envelope around the canonical ExploreState location snapshot.

const Layout := preload("res://scenes/ember_dungeon/dungeon_layout.gd")
const Floor := preload("res://scenes/ember_dungeon/dungeon_floor.gd")
const Cartography := preload("res://scenes/ember_dungeon/dungeon_cartography.gd")
const VERSION := 1
const EXPEDITION_VERSION := 2
const MAX_FLOORS := 12
const KIND := "ember_dungeon_run"
const MAP_ID := "ember_dungeon"

## Explicit compatible revisions after action additions and presentation copy edits.
## Geometry, encounter ID and every other field must still match exactly.
const CARD_RECIPE_HISTORY := {
	"expedition_last_watch": ["3cce8bcb4c1b664b95383a83e8a18339199e86656c511c0a4c96f406cd82a21d",
		"e12d4dee5205a96d3aacfc602bf5060d9052897db5f84f02e8c31215233a22f1",
		"65e4e04530a9fc3c581c5841c1d5ea7d013aff1ddec97618d54d6b596ed26014"],
	"lake_beaver_dam": ["fb29cc35c1760f8897987823efa7d8363ca899f0daad5b40771bf103b8c1ff91",
		"b9e25d19c2ba4c15dc4fa104a280d921c169b0c77d37fa27cf9e2038bea51a12",
		"6912c265e738e6cf6b35281e68d3570da6a85a4bdfc28334feeb650fe1d2813d",
		"10325264b9d79888694b533c76cbdb09b96f9ce86a1e5b3196e4e8b270544e00",
		"1d0a9ccb7787a920d31508db411262259c69d60f70a08f59140f1cf345613213",
		"2a77633d4f4a2ae5a5050d476f7e060454b676619b14c32693ec958f5a898c71"],
	"lake_beetle_pass": ["045510de52d768a036b944ef60a77b6f4714bda9c20ad626c96d9ff7676b2be6",
		"78a7ea686d916bd98cd8636175d31ecc94a1d806ea45634d06aa18b871ce427d",
		"a50b1de59bd378ee762c69728e0665396eb141545c5e7fd0a8fe663bc3b76f18",
		"9a815bff87a835acee14b3d4f9001a87182d7aeda8956326b7b8c3ab5bf362ac",
		"0395bf4a84c271fc7b254bdab8605c3b4fba0cb73d899968a953ef325440e873",
		"8255756e5fefa01475acbc0f6d3073f5dc2ee53221e100092ca2f255cb534ad8"],
	"lake_fox_copse": ["da093c295edda591d19d358056f5a7a302cb3ad5c3df5b4cb9fa7ae31a84b9b1",
		"b31a2858ad448f737a9fbcbd9d7e282b4324fff0d0a4db4cf5e2260bcd3dda74",
		"3992372f550ff643ad68deaaf1e6f403faa00cc90296310a17d7a33d19f5bae0",
		"ef010d24559e421f1f2bf0e9bd3d0bc311bcad3ab387cda6112bec4e4d3b18f6",
		"d21314ada7508b9f32a1c9b4d239eaf581828146ddacbed46467c9aadc845402",
		"08431de9d9609a05971ae0e9ee247f1cdd54af530d46407025693c1b8d678729"],
	"lake_tactics": ["58de5421624cb07a7c435dfd39e8eb7c4ee71c102c2f37848044bb0f36664c8f",
		"3aecd69b28115eaa409fa66226ed3ed574c98d66760a8d98adf2b02e844a7ad4",
		"48cce58427abb31be0abf51f0fb6b5b7c77ec820daeb0114f6886f1edf242f3e",
		"f4e29920a4a4fc52578bf237d7bd97a7331b21c442bdc5844105b58d41a3052e",
		"f7612b85c94ff2374c7570fbcbc6c0c6b510d1fb48a77a9f82784f2ebde0b095",
		"3b302f0329127a2fa7ed8ed8b2805f0950feee41d0f641a8f127c15184c9abea"],
	"workshop_lakeside_boar": ["9e9884bb9686314129b1f13cb4d914b912405161e43c15f71d88d6832db0fcf4",
		"375211dbc199824c6037b120910d87a264e6a88091693f4068c5a6ee74e41470",
		"a8d6a95380bea7982017f145b317b46f98484431728c589517a26ae48994dc21",
		"3ea1230d29e5e394e4ad45d4ad154a774a37c705a91ccb00abcde4bc688c66be",
		"2e5aa661d75c934e5b76b8a72b729ecdc0a965f615b97cf0d8092dec6269b5ba",
		"98349ddbceb4dcdb2e6b811d8b35c9fe35cb3457c9238d93e7ea0c7cd748d65f"],
	"lake_reed_patrol": ["d28a076148015cc3922a656d5ceeb9f2e1f6520dd309a8e480ce7f95e088ee01",
		"aea16148889c2c17456dc7187e8537d7e3cdfff95ad4258ad601eae474da0640"],
}

static func cards_match(saved: Dictionary, current: Dictionary) -> bool:
	if saved == current:
		return true
	if saved.size() != current.size():
		return false
	for slot in current:
		var before: Variant = saved.get(slot)
		var after: Dictionary = current[slot]
		if before == after:
			continue
		if not before is Dictionary:
			return false
		var revisions: Array = CARD_RECIPE_HISTORY.get(after.get("encounter", ""), [])
		var old_index := revisions.find(before.get("signature"))
		var new_index := revisions.find(after.get("signature"))
		if old_index < 0 or new_index <= old_index:
			return false
		if before.merged({"signature": after.signature}, true) != after:
			return false
	return true


static func seal(data: Dictionary) -> Dictionary:
	data["checksum"] = _checksum(data)
	return data


static func error_for(data: Dictionary, progress: EmberExploreState) -> String:
	if data.get("kind") != KIND:
		return "Файл забега повреждён или имеет неизвестный формат."
	var expedition: bool = data.get("version") == EXPEDITION_VERSION
	if data.get("version") != VERSION and not expedition:
		return "Версия сохранения забега не поддерживается."
	if not expedition and data.get("layoutRevision") != Layout.REVISION:
		return "Забег создан другой версией генератора подземелья."
	if data.get("checksum") != _checksum(data):
		return "Проверка содержимого файла забега не прошла."
	if not _integer_in(data.get("seed"), 1, 2147483647) or not _integer_in(data.get("galleryMode"), 0, 2):
		return "В файле забега неверный сид или режим галереи."
	if not data.get("completed") is bool:
		return "В файле нет структуры забега."
	if expedition:
		if not _valid_expedition(data):
			return "Не удалось восстановить сохранённые этажи и прохождение."
	elif not data.get("cards") is Dictionary or not data.get("structure") is String or not _valid_victories(data.get("victories"), data.completed):
		return "В файле забега нарушена последовательность встреч или структура."
	elif not valid_cartography(data.get("cartography", {})):
		return "В файле забега повреждена карта исследования."
	if not _valid_loot(data.get("chestLoot")):
		return "В файле забега нарушена последовательность встреч или наград."
	if not _valid_origin(data.get("origin")):
		return "Не удалось прочитать исходную карту забега."
	var explore: Variant = data.get("explore")
	if not explore is Dictionary or not progress.valid_location_snapshot(explore, MAP_ID):
		return "В файле забега повреждён снимок группы."
	if data.get("leader") not in explore.activeHeroIds or data.get("followMode") not in ["formation", "train"]:
		return "В файле забега неверен состав или строй отряда."
	var poses: Variant = data.get("heroPoses")
	if not poses is Dictionary:
		return "В файле забега нет позиций группы."
	for id in poses:
		var pose: Variant = poses[id]
		if id not in explore.activeHeroIds or not pose is Dictionary or not _valid_position(pose.get("position")) or not _finite(pose.get("yaw")):
			return "В файле забега повреждена позиция героя."
	return ""


static func unpack_floor(record: Dictionary) -> Dictionary:
	var encoded: Variant = record.get("geometry")
	if not encoded is String or encoded.length() > 2_500_000:
		return {}
	var decoded: Variant = Marshalls.base64_to_variant(encoded)
	return decoded if decoded is Dictionary else {}


static func _valid_expedition(data: Dictionary) -> bool:
	if (not _integer_in(data.get("layoutRevision"), 1, Floor.REVISION)
		or not _integer_in(data.get("floorCount"), 1, MAX_FLOORS)
		or not _integer_in(data.get("floor"), 1, int(data.floorCount))
		or not data.get("floors") is Array or data.floors.size() != int(data.floor)
		or not data.get("victories") is Array or data.victories.size() > int(data.floor) * 4):
		return false
	var allowed := {}
	var required := {}
	for index in range(data.floors.size()):
		var number := index + 1
		var record: Variant = data.floors[index]
		if not record is Dictionary or not record.get("cards") is Dictionary:
			return false
		var plan := unpack_floor(record)
		if not Floor.valid(plan, number):
			return false
		if (not _integer_in(record.get("room"), -1, plan.rooms.size() - 1)
			or not _valid_discovery(record, plan)):
			return false
		for slot in plan.rooms.size():
			var room: Dictionary = plan.rooms[slot]
			var card: Variant = record.cards.get(str(slot))
			if room.role in ["battle", "hard"]:
				if (not card is Dictionary or not card.get("encounter") is String
					or not _integer_in(card.get("battleSeed"), 1, 4294967296)
					or not _integer_in(card.get("fieldSeed"), 1, 4294967296)):
					return false
				allowed[room.id] = card.encounter
				if slot in plan.required and (number < int(data.floor) or data.completed):
					required[room.id] = true
			if room.role in ["battle", "hard", "puzzle", "cache", "loot", "secret"]:
				if not _valid_expedition_card(card):
					return false
			elif card != null:
				return false
	if data.completed and int(data.floor) != int(data.floorCount):
		return false
	var seen := {}
	for row: Variant in data.victories:
		if (not row is Dictionary or not _integer_in(row.get("floor"), 1, int(data.floor))
			or not _integer_in(row.get("slot"), 0, 7) or not _valid_victory_receipt(row)):
			return false
		var id := Floor.room_id(int(row.floor), int(row.slot))
		if seen.has(id) or not allowed.has(id) or allowed[id] != row.encounterId:
			return false
		seen[id] = true
	return required.keys().all(func(id: String) -> bool: return seen.has(id))


static func _valid_expedition_card(card: Variant) -> bool:
	if (not card is Dictionary or not card.get("room") is String
		or not str(card.room).begins_with("res://scenes/ember_dungeon/rooms/")
		or not card.get("pressureCache") is bool or not card.get("rewards") is Array
		or card.rewards.size() > 24 or not card.rewards.all(func(id: Variant) -> bool: return id is String and not id.is_empty())):
		return false
	if not card.has("encounter"):
		return true
	return card.get("encounterCard") is String and not str(card.encounterCard).is_empty() and card.get("fieldTemplate") is String


static func _valid_discovery(record: Dictionary, plan: Dictionary) -> bool:
	var seen := {}
	if not record.get("discovered") is Array or not record.get("secrets") is Array:
		return false
	if not Cartography.valid_records(record.get("survey", []), plan.floor):
		return false
	for slot: Variant in record.discovered:
		if not _integer_in(slot, 0, plan.rooms.size() - 1) or seen.has(int(slot)):
			return false
		seen[int(slot)] = true
	if int(record.room) >= 0 and not seen.has(int(record.room)):
		return false
	seen.clear()
	for id: Variant in record.secrets:
		if not id is String or seen.has(id) or not plan.rooms.any(
			func(room: Dictionary) -> bool: return room.id == id and room.role == "secret"
		):
			return false
		seen[id] = true
	return true


static func valid_cartography(record: Variant, plan := {}) -> bool:
	if not record is Dictionary:
		return false
	if record.is_empty():
		return true
	var visited: Variant = record.get("discovered")
	if not visited is Array or visited.size() > 8:
		return false
	var seen := {}
	var slots: int = plan.get("rooms", []).size() if not plan.is_empty() else 8
	for slot in visited:
		if not _integer_in(slot, 0, slots - 1) or seen.has(int(slot)):
			return false
		seen[int(slot)] = true
	return Cartography.valid_records(record.get("survey"), plan.get("floor", {}))


static func _checksum(data: Dictionary) -> String:
	var body := data.duplicate()
	body.erase("checksum")
	# Normalize the first JSON round trip, including the numeric representation.
	var canonical: Variant = JSON.parse_string(JSON.stringify(body))
	return JSON.stringify(canonical).sha256_text()


static func _valid_victories(raw: Variant, completed: bool) -> bool:
	if not raw is Array or raw.size() > Layout.BATTLE_STAGES.size():
		return false
	if completed and raw.size() != Layout.BATTLE_STAGES.size():
		return false
	for phase in raw.size():
		var row: Variant = raw[phase]
		if not row is Dictionary or not _integer_in(row.get("slot"), 0, Layout.HARD_SLOT):
			return false
		if int(row.slot) not in Layout.BATTLE_STAGES[phase]:
			return false
		if not _valid_victory_receipt(row):
			return false
	return true


static func _valid_victory_receipt(row: Dictionary) -> bool:
	if not row.get("encounterId") is String or not row.get("xpRows") is Array or not _valid_loot(row.get("loot")):
		return false
	return row.xpRows.all(func(xp: Variant) -> bool:
		return xp is Dictionary and xp.has_all(["heroId", "nameRu", "xpGained", "levelBefore", "levelAfter"]))


static func _valid_loot(raw: Variant) -> bool:
	if not raw is Array:
		return false
	for row: Variant in raw:
		if not row is Dictionary or not row.get("itemId") is String or not row.get("nameRu") is String:
			return false
		if not _integer_in(row.get("count"), 1, 2147483647):
			return false
	return true


static func _valid_origin(raw: Variant) -> bool:
	if not raw is Dictionary or not raw.get("mapId") is String or not raw.get("tile") is Dictionary:
		return false
	var map_id: String = raw.mapId
	return map_id.is_valid_identifier() and map_id != MAP_ID and _valid_position([raw.get("x"), raw.get("elev"), raw.get("y")])


static func _valid_position(raw: Variant) -> bool:
	return raw is Array and raw.size() == 3 and _finite(raw[0]) and _finite(raw[1]) and _finite(raw[2])


static func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _integer_in(value: Variant, low: int, high: int) -> bool:
	return _finite(value) and float(value) >= low and float(value) <= high and float(int(value)) == float(value)
