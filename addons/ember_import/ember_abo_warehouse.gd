@tool
extends RefCounted

const PACK := "Amazon Berkeley Objects"
const DIRECTORY := "../Проекты/Общие-библиотеки-3D/2026-11-08_030927_библиотеки-GLB-Sand3D_31a81172/данные/abo-glb"
const SOURCE := "https://amazon-berkeley-objects.s3.amazonaws.com/index.html"
const GROUPS := {
	"Стулья и кресла": ["chair", "bean bag chair"],
	"Диваны": ["sofa"],
	"Табуреты, пуфы и скамьи": ["stool seating", "ottoman", "bench"],
	"Столы и столики": ["table", "desk"],
	"Шкафы, комоды и полки": ["cabinet", "dresser", "shelf", "storage rack", "clothes rack", "storage drawer"],
	"Кровати": ["bed", "bed frame", "headboard", "mattress"],
	"Светильники": ["lamp", "light fixture", "home lighting and lamps"],
	"Ковры и текстиль": ["rug", "pillow", "curtain", "furniture cover", "home bed and bath"],
	"Картины и зеркала": ["wall art", "home mirror", "picture frame"],
	"Вазы и кашпо": ["planter", "vase"],
	"Мебель и декор": ["home furniture and decor", "furniture"],
}
const FLOOR_GROUPS := [
	"Стулья и кресла", "Диваны", "Табуреты, пуфы и скамьи", "Столы и столики",
	"Шкафы, комоды и полки", "Кровати",
]

static var _indexed_path := ""
static var _indexed_time := 0
static var _models: Array[Dictionary] = []


static func models(root: String) -> Array[Dictionary]:
	var path := root.path_join(DIRECTORY).path_join("metadata.jsonl").simplify_path()
	var changed_at := FileAccess.get_modified_time(path)
	if path == _indexed_path and changed_at == _indexed_time:
		return _models
	_indexed_path = path
	_indexed_time = changed_at
	_models = []
	if not FileAccess.file_exists(path):
		return _models
	var groups := {}
	for category: String in GROUPS:
		for type: String in GROUPS[category]:
			groups[type] = category
	var lines := FileAccess.get_file_as_string(path).split("\n", false)
	for line in lines:
		var row: Variant = JSON.parse_string(line)
		if not row is Dictionary:
			continue
		var id := str(row.get("id", ""))
		var filename := "objects/%s/%s.glb" % [id, id]
		if id.length() != 10 or not ("abo_" + id).is_valid_identifier() or row.get("file", "") != filename:
			continue
		var type := str(row.get("product_type", "")).to_lower()
		var group: String = groups.get(type, "Прочее")
		var title: String = row.name.strip_edges() if row.get("name") is String else ""
		_models.append({
			"key": "abo_" + id.to_lower(),
			"title": title if not title.is_empty() else "%s · %s" % [group, id],
			"file": DIRECTORY.path_join(filename),
			"pack": PACK,
			"category": group,
			"product_type": type,
			"size_metres": row.get("size_metres", []),
			"usage_default": "furnish" if group in FLOOR_GROUPS else "",
			"meshopt": true,
			"license": "CC BY 4.0",
			"source": SOURCE,
			"credit": "Amazon.com · Amazon Berkeley Objects (%s), CC BY 4.0. Repacked by CodePawl as abo-glb (WebP, meshopt). Ember converts to engine-compatible GLB using gltfpack." % id,
		})
	return _models
