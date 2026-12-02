extends RefCounted
## Dungeon-only envelope around the canonical ExploreState location snapshot.

const Layout := preload("res://scenes/ember_dungeon/dungeon_layout.gd")
const VERSION := 1
const KIND := "ember_dungeon_run"
const MAP_ID := "ember_dungeon"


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
