@tool
extends RefCounted

const PACK := "Google Scanned Objects"
const DIRECTORY := "../Проекты/Общие-библиотеки-3D/2026-11-08_030927_библиотеки-GLB-Sand3D_31a81172/данные/scanned-objects-glb"
const CATEGORIES := {
	"kitchen": "Кухня и посуда", "bottles and cups": "Бутылки и чашки",
	"household": "Бытовые предметы", "food and drink": "Еда и напитки",
	"toy": "Игрушки", "board game": "Настольные игры", "shoe": "Обувь",
	"electronics": "Электроника", "health and beauty": "Уход и гигиена",
	"bag": "Сумки", "media": "Медиа", "baby gear": "Детские принадлежности",
	"clothing": "Одежда", "other": "Прочее",
}

static var _indexed_path := ""
static var _indexed_time := 0
static var _models: Array[Dictionary] = []


static func models(root: String) -> Array[Dictionary]:
	var path := root.path_join(DIRECTORY).path_join("metadata.jsonl").simplify_path()
	var changed := FileAccess.get_modified_time(path)
	if path == _indexed_path and changed == _indexed_time:
		return _models
	_indexed_path = path
	_indexed_time = changed
	_models = []
	if not FileAccess.file_exists(path):
		return _models
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var row: Variant = JSON.parse_string(line)
		if not row is Dictionary:
			continue
		var id := str(row.get("id", ""))
		var file := "objects/%s/%s.glb" % [id, id]
		if id.is_empty() or not id.is_valid_filename() or id in [".", ".."] or row.get("file", "") != file:
			continue
		var key := "gso_%s" % id.to_lower()
		if not key.is_valid_identifier():
			key = "gso_" + id.sha256_text().left(20)
		var category := str(row.get("category", ""))
		var title := str(row.get("name", id))
		_models.append({
			"key": key, "title": title, "pack": PACK,
			"file": DIRECTORY.path_join(file), "category": CATEGORIES.get(category, "Прочее"),
			"product_type": category, "meshopt": true,
			"size_metres": row.get("size_metres", []),
			"usage_default": "room_surface" if is_tableware(title, category) else "",
			"license": "CC BY 4.0",
			"source": str(row.get("source", "")),
			"credit": "Google Research · Google Scanned Objects (%s), © 2020 Google LLC, CC BY 4.0. Repacked by CodePawl; Ember converts the mesh to engine-compatible GLB." % id,
		})
	return _models


static func is_tableware(title: String, category: String) -> bool:
	if category == "bottles and cups":
		return true
	if category != "kitchen":
		return false
	var name := title.to_lower()
	for word: String in ["bowl", "plate", "mug", "pitcher", "cup", "jug", "pan"]:
		if word in name:
			return true
	return false

