extends RefCounted
## Dungeon-only envelope around the canonical ExploreState location snapshot.

const Layout := preload("res://scenes/ember_dungeon/dungeon_layout.gd")
const VERSION := 1
const KIND := "ember_dungeon_run"
const MAP_ID := "ember_dungeon"

## Explicit compatible revisions of the same encounter card after action additions.
## Geometry, encounter ID and every other field must still match exactly.
const CARD_RECIPE_HISTORY := {
	"lake_beaver_dam": ["fb29cc35c1760f8897987823efa7d8363ca899f0daad5b40771bf103b8c1ff91",
		"b9e25d19c2ba4c15dc4fa104a280d921c169b0c77d37fa27cf9e2038bea51a12",
		"6912c265e738e6cf6b35281e68d3570da6a85a4bdfc28334feeb650fe1d2813d",
		"10325264b9d79888694b533c76cbdb09b96f9ce86a1e5b3196e4e8b270544e00"],
	"lake_beetle_pass": ["045510de52d768a036b944ef60a77b6f4714bda9c20ad626c96d9ff7676b2be6",
		"78a7ea686d916bd98cd8636175d31ecc94a1d806ea45634d06aa18b871ce427d",
		"a50b1de59bd378ee762c69728e0665396eb141545c5e7fd0a8fe663bc3b76f18",
		"9a815bff87a835acee14b3d4f9001a87182d7aeda8956326b7b8c3ab5bf362ac"],
	"lake_fox_copse": ["da093c295edda591d19d358056f5a7a302cb3ad5c3df5b4cb9fa7ae31a84b9b1",
		"b31a2858ad448f737a9fbcbd9d7e282b4324fff0d0a4db4cf5e2260bcd3dda74",
		"3992372f550ff643ad68deaaf1e6f403faa00cc90296310a17d7a33d19f5bae0",
		"ef010d24559e421f1f2bf0e9bd3d0bc311bcad3ab387cda6112bec4e4d3b18f6"],
	"lake_tactics": ["58de5421624cb07a7c435dfd39e8eb7c4ee71c102c2f37848044bb0f36664c8f",
		"3aecd69b28115eaa409fa66226ed3ed574c98d66760a8d98adf2b02e844a7ad4",
		"48cce58427abb31be0abf51f0fb6b5b7c77ec820daeb0114f6886f1edf242f3e",
		"f4e29920a4a4fc52578bf237d7bd97a7331b21c442bdc5844105b58d41a3052e"],
	"workshop_lakeside_boar": ["9e9884bb9686314129b1f13cb4d914b912405161e43c15f71d88d6832db0fcf4",
		"375211dbc199824c6037b120910d87a264e6a88091693f4068c5a6ee74e41470",
		"a8d6a95380bea7982017f145b317b46f98484431728c589517a26ae48994dc21",
		"3ea1230d29e5e394e4ad45d4ad154a774a37c705a91ccb00abcde4bc688c66be"],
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
	if data.get("version") != VERSION:
		return "Версия сохранения забега не поддерживается."
	if data.get("layoutRevision") != Layout.REVISION:
		return "Забег создан другой версией генератора подземелья."
	if data.get("checksum") != _checksum(data):
		return "Проверка содержимого файла забега не прошла."
	if not _integer_in(data.get("seed"), 1, 2147483647) or not _integer_in(data.get("galleryMode"), 0, 2):
		return "В файле забега неверный сид или режим галереи."
	if not data.get("cards") is Dictionary or not data.get("structure") is String or not data.get("completed") is bool:
		return "В файле нет структуры забега."
	if not _valid_victories(data.get("victories"), data.completed) or not _valid_loot(data.get("chestLoot")):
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
		if not row.get("encounterId") is String or not row.get("xpRows") is Array or not _valid_loot(row.get("loot")):
			return false
		for xp: Variant in row.xpRows:
			if not xp is Dictionary or not xp.has_all(["heroId", "nameRu", "xpGained", "levelBefore", "levelAfter"]):
				return false
	return true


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
