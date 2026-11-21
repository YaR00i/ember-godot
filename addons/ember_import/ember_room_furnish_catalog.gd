@tool
extends RefCounted

const Warehouse = preload("res://addons/ember_import/ember_scene_asset_warehouse.gd")
const Assets = preload("res://addons/ember_import/ember_scene_asset_library.gd")
const Rooms = preload("res://addons/ember_import/ember_native_rooms.gd")
const RoomKind = preload("res://addons/ember_import/ember_room_furnisher.gd").RoomKind
const SETS := "res://content/editor/furnishing_sets.cfg"
const DEFAULT_SET := "Деревянная мебель"
const PASS_NAMES := ["Основная мебель", "Утварь и мелочи"]
const PROFILES := ["Скромный", "Обычный", "Зажиточный"]
const CORE := {
	"bed": ["builtin:bed", "warehouse:abo_b0719snksy"],
	"storage": ["builtin:chest", "warehouse:abo_b0075uryk2"],
	"chest": ["builtin:chest"],
	"wardrobe": ["builtin:wardrobe"],
	"sideboard": ["builtin:sideboard", "warehouse:abo_b07gfsj68g"],
	"nightstand": ["warehouse:abo_b01d3c7z4a", "warehouse:abo_b07177355j", "builtin:side_table"],
	"counter": ["builtin:counter"],
	"table": ["builtin:table", "warehouse:abo_b075ymxwzc"],
	"chair": ["warehouse:abo_b00eul2b16", "builtin:chair", "warehouse:abo_b075ymxwzm"],
	"dish": ["warehouse:gso_footed_bowl_sand", "warehouse:gso_cole_hardware_mug_classic_blue", "builtin:plate"],
	"bench": ["builtin:bench", "warehouse:abo_b07m6pkxbb"],
	"dresser": ["builtin:dresser", "warehouse:abo_b07gfsj68g", "warehouse:abo_b0075uryk2"],
	"shelf": ["builtin:shelf", "warehouse:abo_b07b8pxsd2"],
	"light": ["builtin:pendant"],
	"cup": ["warehouse:gso_cole_hardware_mug_classic_blue", "warehouse:gso_room_essentials_mug_white_yellow"],
	"jug": ["warehouse:gso_threshold_porcelain_pitcher_white"],
	"plate": ["builtin:plate", "warehouse:gso_threshold_bistro_ceramic_dinner_plate_ruby_ring"],
	"linen": ["warehouse:gso_tag_dishtowel_18_x_26", "warehouse:gso_cole_hardware_dishtowel_stripe", "warehouse:gso_tag_dishtowel_dobby_stripe_blue_18_x_26"],
	"vessel": ["warehouse:gso_sapota_threshold_4_ceramic_round_planter_red", "warehouse:gso_footed_bowl_sand"],
	"hearth": ["builtin:hearth"], "firewood": ["builtin:firewood"],
	"stool": ["builtin:stool"], "basket": ["builtin:basket"], "hooks": ["builtin:hooks"],
	"cupboard": ["builtin:cupboard"], "rug": ["builtin:rug"],
}
const LABELS := {
	"bed": "Кровать", "storage": "Хранение", "nightstand": "Прикроватная тумба",
	"chest": "Сундук", "wardrobe": "Шкаф", "sideboard": "Буфет",
	"counter": "Кухонная тумба", "table": "Стол", "chair": "Стул", "dish": "Посуда",
	"bench": "Скамья", "dresser": "Комод", "shelf": "Полка", "light": "Светильник",
	"cup": "Кружка", "jug": "Кувшин", "plate": "Тарелка", "linen": "Ткань", "vessel": "Керамика",
	"hearth": "Печь", "firewood": "Дрова", "stool": "Табурет", "basket": "Корзина",
	"hooks": "Вешалка", "cupboard": "Навесной шкафчик", "rug": "Ковёр",
}
const SURFACE_ROLES := ["dish", "cup", "jug", "plate", "linen", "vessel"]
const BASIC := {
	"builtin:bed": ["bed", "Кровать", Rooms.BED_VARIANT],
	"builtin:chest": ["chest", "Сундук", 1],
	"builtin:wardrobe": ["wardrobe", "Деревянный шкаф", Rooms.WARDROBE_VARIANT],
	"builtin:sideboard": ["sideboard", "Деревянный буфет", Rooms.SIDEBOARD_VARIANT],
	"builtin:counter": ["counter", "Кухонная тумба", Rooms.COUNTER_VARIANT],
	"builtin:table": ["table", "Стол", Rooms.TABLE_VARIANT],
	"builtin:chair": ["chair", "Деревянный стул", Rooms.CHAIR_VARIANT],
	"builtin:plate": ["dish", "Тарелка", 0],
	"builtin:bench": ["bench", "Деревянная скамья", 0],
	"builtin:side_table": ["nightstand", "Столик", Rooms.SIDE_TABLE_VARIANT],
	"builtin:shelf": ["shelf", "Деревянная полка", 0],
	"builtin:pendant": ["light", "Потолочный светильник", 0],
	"builtin:hearth": ["hearth", "Каменная печь", Rooms.HEARTH_VARIANT],
	"builtin:firewood": ["firewood", "Дровница", Rooms.FIREWOOD_VARIANT],
	"builtin:stool": ["stool", "Деревянный табурет", Rooms.STOOL_VARIANT],
	"builtin:basket": ["basket", "Плетёная корзина", Rooms.BASKET_VARIANT],
	"builtin:dresser": ["dresser", "Деревянный комод", Rooms.DRESSER_VARIANT],
	"builtin:hooks": ["hooks", "Деревянная вешалка", Rooms.HOOKS_VARIANT],
	"builtin:cupboard": ["cupboard", "Навесной шкафчик", Rooms.CUPBOARD_VARIANT],
	"builtin:large_table": ["table", "Большой обеденный стол", Rooms.LARGE_TABLE_VARIANT],
	"builtin:rug": ["rug", "Ковёр с каймой", Rooms.RUG_VARIANT],
}
# Only stock models with checked, unobstructed tops. Author models use Blender markers.
const STOCK_TOPS := ["abo_b01d3c7z4a", "abo_b07177355j", "abo_b075ymxwzc", "abo_b07gfsj68g", "abo_b0075uryk2"]
const FURNITURE := [
	[
		["bed", "bed", true], ["storage", "chest", false, "bed", "foot"],
		["bedside", "stool", true, "bed", "bedside"], ["hooks", "hooks", true, "bed", "head_wall"],
		["dresser", "dresser", true, "bed", "prefer_head_wall"], ["basket", "basket", true, "dresser"],
	],
	[
		["hearth", "hearth", true], ["firewood", "firewood", false, "hearth", "stove_side"],
		["counter", "counter", true], ["table", "table", false],
		["chair_a", "chair", false, "table"], ["chair_b", "chair", false, "table"],
		["shelf", "shelf", true, "counter"],
	],
	[
		["hearth", "hearth", true], ["bed", "bed", true], ["firewood", "firewood", false, "hearth", "stove_side"],
		["counter", "counter", true], ["table", "table", false],
		["chair_a", "stool", false, "table", "seat"], ["storage", "chest", false, "bed", "foot"],
		["hooks", "hooks", true, "bed", "head_wall"],
	],
	[
		["storage", "chest", true], ["table", "table", true],
		["chair_a", "chair", false, "table"], ["dresser", "dresser", true],
		["basket", "basket", true, "dresser"], ["shelf", "shelf", true, "table"],
	],
	[
		["table", "nightstand", true], ["chair_a", "chair", false, "table"],
		["bench", "bench", true], ["storage", "chest", true], ["hooks", "hooks", true, "bench"],
	],
]
const UTENSILS := [
	[
		["chest_linen", "linen", false, "storage"], ["chest_bowl", "dish", false, "storage"],
		["dresser_jug", "jug", false, "dresser"], ["dresser_cup", "cup", false, "dresser"],
	],
	[
		["dish", "dish", false, "counter"],
		["counter_jug", "jug", false, "counter"], ["counter_linen", "linen", false, "counter"],
		["counter_cup", "cup", false, "counter"], ["counter_plate", "plate", false, "counter"],
		["table_plate_a", "plate", false, "table"], ["table_plate_b", "plate", false, "table"],
		["table_cup_a", "cup", false, "table"], ["table_cup_b", "cup", false, "table"],
		["table_jug", "jug", false, "table"], ["buffet_bowl", "dish", false, "sideboard"],
		["buffet_linen", "linen", false, "sideboard"],
	],
	[
		["dish", "dish", false, "counter"], ["table_cup_a", "cup", false, "table"],
		["table_plate_a", "plate", false, "table"], ["chest_linen", "linen", false, "storage"],
	],
	[
		["table_jug", "jug", false, "table"], ["table_cup_a", "cup", false, "table"],
		["chest_linen", "linen", false, "storage"], ["dresser_bowl", "dish", false, "dresser"],
	],
	[
		["table_jug", "jug", false, "table"], ["table_cup_a", "cup", false, "table"],
		["chest_linen", "linen", false, "storage"],
	],
]


static func role_for(title: String, product_type: String) -> String:
	var name := title.to_lower()
	if "wardrobe" in name or "armoire" in name: return "wardrobe"
	if "sideboard" in name or ("buffet" in name and product_type == "cabinet"): return "sideboard"
	if ("storage chest" in name or "storage trunk" in name) and "drawer" not in name: return "chest"
	if "nightstand" in name or "bedside" in name or "тумбоч" in name:
		return "nightstand"
	if "dining set" in name or "dining table with" in name:
		return "table"
	if "towel" in name and product_type in ["household", "kitchen"]:
		return "linen"
	if Warehouse.Scans.is_tableware(title, product_type):
		if "pitcher" in name or "jug" in name: return "jug"
		if "mug" in name or "cup" in name: return "cup"
		if "plate" in name: return "plate"
		return "dish"
	if product_type in ["vase", "planter"] or ("planter" in name and product_type == "household"):
		return "vessel"
	match product_type:
		"bed", "bed frame": return "bed"
		"chair": return "chair"
		"table": return "dresser" if "chest of drawers" in name else "table"
		"cabinet": return "storage"
		"dresser": return "dresser"
		"bench": return "bench"
		"light fixture", "lamp": return "light" if "pendant" in name else ""
		"shelf": return "shelf" if "wall" in name or "modern wood shelf" in name else ""
	return ""


static func entries(parts: Dictionary) -> Dictionary:
	var result := {}
	for id: String in BASIC:
		var basic: Array = BASIC[id]
		var tool := slot_for(basic[0])
		var item := {"tool": tool, "variant": basic[2], "at": Vector2.ZERO}
		result[id] = {"id": id, "role": basic[0], "title": basic[1], "label": str(basic[1]) + "\nEmber",
			"size": Rooms.item_size(item), "item": item}
	var existing := {}
	for tool: String in ["furnish", "room_surface", "room_decor", "pendant"]:
		for part: Dictionary in parts.get(tool, []):
			var info := Assets.metadata(part.previewPath)
			var provenance: Dictionary = info.get("warehouse", {})
			var key := str(provenance.get("key", ""))
			if not key.is_empty():
				existing[Warehouse.ID_PREFIX + key] = part
			var role := str(part.authoring.get("room_role", role_for(part.title, str(provenance.get("product_type", "")))))
			if tool == "room_surface" and role not in SURFACE_ROLES: role = "dish"
			if tool == "room_decor" and role.is_empty(): role = "shelf"
			if tool == "pendant" and role.is_empty(): role = "light"
			result[part.id] = _existing_entry(part.id, part, role)
	for warehouse: Dictionary in Warehouse.entries(Warehouse.root_path()):
		var role := role_for(warehouse.title, str(warehouse.get("product_type", "")))
		if role.is_empty():
			continue
		if existing.has(warehouse.id):
			var part: Dictionary = existing[warehouse.id]
			if part.facade_slot == slot_for(role):
				result[warehouse.id] = _existing_entry(warehouse.id, part, role)
			continue
		var dimensions: Array = warehouse.get("size_metres", [])
		if dimensions.size() != 3:
			continue
		var size := Vector3(float(dimensions[0]), float(dimensions[1]), float(dimensions[2]))
		if not size.is_finite() or minf(size.x, minf(size.y, size.z)) <= 0.0:
			continue
		if role in SURFACE_ROLES and (size.x > 0.46 or size.z > 0.46 or size.y > 0.45):
			continue
		var tool := slot_for(role)
		var item := {"tool": tool, "at": Vector2.ZERO, "variant": 0, "size": size}
		var support := stock_top(warehouse.key, size)
		if not support.is_empty(): item.surface = support
		result[warehouse.id] = {"id": warehouse.id, "role": role, "title": warehouse.title, "label": warehouse.label,
			"size": size, "warehouse": warehouse, "tooltip": warehouse.tooltip, "item": item}
	return result


static func _existing_entry(id: String, part: Dictionary, role: String) -> Dictionary:
	var size: Vector3 = part.bounds.size
	var item := {"tool": part.facade_slot, "at": Vector2.ZERO, "variant": 0, "size": size, "asset": part.previewPath}
	if part.authoring.has("surface"):
		item.surface = part.authoring.surface
	else:
		var support := stock_top(str(part.id).trim_prefix(Assets.PREFIX), size)
		if not support.is_empty(): item.surface = support
	return {"id": id, "role": role, "title": part.title, "label": str(part.title) + "\nВ проекте", "size": size, "item": item}


static func slot_for(role: String) -> String:
	if role in SURFACE_ROLES: return "room_surface"
	if role in ["shelf", "hooks", "cupboard"]: return "room_decor"
	if role == "light": return "pendant"
	return "furnish"


static func stock_top(key: String, size: Vector3) -> Dictionary:
	if key not in STOCK_TOPS: return {}
	var top := Vector2(size.x, size.z) - Vector2.ONE * 0.06
	return {"bounds": Rect2(-top * 0.5, top), "y": size.y}


static func load_sets() -> Dictionary:
	var result := {DEFAULT_SET: CORE}
	var file := ConfigFile.new()
	if file.load(SETS) == OK:
		for section in file.get_sections():
			var rules: Variant = file.get_value(section, "roles", {})
			if rules is Dictionary and not rules.is_empty() and section != DEFAULT_SET:
				result[section] = rules
	return result


static func save_set(title: String, roles: Dictionary) -> String:
	var name := title.strip_edges()
	if name.is_empty() or name == DEFAULT_SET or name.contains("\n") or name.contains("[") or name.contains("]"):
		return "Выбери другое название набора."
	var file := ConfigFile.new()
	var status := file.load(SETS)
	if status != OK and status != ERR_FILE_NOT_FOUND:
		return "Не удалось прочитать сохранённые наборы."
	if file.has_section(name):
		return "Набор с таким названием уже существует."
	file.set_value(name, "roles", roles)
	return "" if file.save(SETS) == OK else "Не удалось сохранить набор."


static func specs(kind: int, profile: int, utensils: bool, sources: Dictionary, furnishing_set: Dictionary,
		picks: Dictionary, seed: int) -> Array[Dictionary]:
	var slots: Array = FURNITURE[kind].duplicate()
	if kind == RoomKind.COMMON and profile > 0:
		slots.append(["sideboard", "sideboard", true])
	if kind == RoomKind.COMMON and profile == 2:
		slots.append_array([["chair_c", "chair", false, "table"], ["chair_d", "chair", false, "table"],
			["cupboard", "cupboard", true, "counter"], ["rug", "rug", false, "table", "under"]])
	if utensils:
		slots.append_array(UTENSILS[kind])
	elif kind == RoomKind.STORAGE and profile > 0:
		slots.append(["storage_extra", "chest", true])
	var result: Array[Dictionary] = []
	var used := {}
	var seats_included := false
	for spec: Array in slots:
		var slot: String = spec[0]
		var role: String = spec[1]
		if utensils and role not in SURFACE_ROLES and slot not in ["storage", "dresser", "counter", "table", "sideboard"]:
			continue
		if role == "chair" and seats_included:
			continue
		var candidates: Array = furnishing_set.get(role, CORE[role]).filter(func(id: String): return sources.has(id))
		if candidates.is_empty():
			candidates = CORE[role].filter(func(id: String): return sources.has(id))
		var wanted := str(picks.get(slot, ""))
		if wanted == "-":
			continue
		if wanted.is_empty():
			if kind == RoomKind.COMMON and profile == 2 and slot == "table" and (furnishing_set == CORE or not furnishing_set.has("table")):
				wanted = "builtin:large_table"
			elif not candidates.is_empty():
				var offset: int = used.get(role, 0) if (role in SURFACE_ROLES and role != "dish") or role == "nightstand" else 0
				wanted = candidates[posmod(seed + offset, candidates.size())]
		var candidate: Dictionary = sources.get(wanted, {})
		if candidate.is_empty():
			continue
		if role == "table":
			seats_included = has_dining_seats(candidate)
		used[role] = int(used.get(role, 0)) + 1
		result.append({"slot": slot, "role": role, "id": wanted, "item": candidate.item,
			"wall": spec[2], "near": spec[3] if spec.size() > 3 else "",
			"position": spec[4] if spec.size() > 4 else "",
			"existing_only": utensils and role not in SURFACE_ROLES,
			"title": candidate.title})
	return result



static func has_dining_seats(entry: Dictionary) -> bool:
	var name := str(entry.title).to_lower()
	return str(entry.id) in ["warehouse:abo_b002cm3j2a", "scene:abo_b002cm3j2a"] or \
		"dining set" in name or ("dining table with" in name and "chair" in name)
