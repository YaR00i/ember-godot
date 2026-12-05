class_name EmberEquipment
extends RefCounted
## Pure inventory/equipment rules. EmberExploreState remains the mutable owner.

const SLOTS: Array[String] = [
	"weapon",
	"armor",
	"shoes",
	"accessory1",
	"accessory2",
]
const SLOT_LABELS := {
	"weapon": "Оружие",
	"armor": "Броня",
	"shoes": "Обувь",
	"accessory1": "Аксессуар 1",
	"accessory2": "Аксессуар 2",
}
const UNARMED_ATK := 4
const UNARMED_DEF := 0
const TimeModifiers := preload("res://scripts/prototypes/ember_combat_time_modifiers.gd")
const SHOE_BONUS_LIMITS := {
	"moveBonus": Vector2i(-12, 12),
	"jumpBonus": Vector2i(-8, 8),
	"pushResistanceBonus": Vector2i(0, 12),
	"wetResistanceBonus": Vector2i(0, 12),
}


static func footwear_bonuses(equipment: Dictionary, items: Dictionary) -> Dictionary:
	var shoe: Dictionary = items.get(str(equipment.get("shoes", "")), {})
	var result := {}
	for key in SHOE_BONUS_LIMITS:
		var value: Variant = shoe.get(key, 0) if shoe.get("kind", "") == "shoes" else 0
		var bounds: Vector2i = SHOE_BONUS_LIMITS[key]
		result[key] = clampi(int(value), bounds.x, bounds.y) if typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) else 0
	return result


static func time_modifiers(equipment: Dictionary, items: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for slot in SLOTS:
		var id := str(equipment.get(slot, ""))
		var item: Dictionary = items.get(id, {})
		var rows: Variant = item.get("timeModifiers", [])
		if not rows is Array:
			continue
		for row in rows:
			if not TimeModifiers.valid(row):
				continue
			var source := {"sourceKind": "equipment", "sourceId": id, "sourceSlot": slot,
				"sourceName": str(item.get("nameRu", id))}
			result.append(source.merged(row))
	return result


static func empty() -> Dictionary:
	return {
		"weapon": null,
		"armor": null,
		"shoes": null,
		"accessory1": null,
		"accessory2": null,
	}


static func normalize(raw: Variant) -> Dictionary:
	var result := empty()
	if typeof(raw) != TYPE_DICTIONARY:
		return result
	for slot in SLOTS:
		var value: Variant = raw.get(slot, null)
		var item_id := str(value).strip_edges() if value != null else ""
		result[slot] = (item_id as Variant) if not item_id.is_empty() else null
	return result


static func slot_for_item(item: Dictionary) -> String:
	var slots := slots_for_item(item)
	return slots[0] if not slots.is_empty() else ""


static func slots_for_item(item: Dictionary) -> Array[String]:
	match str(item.get("kind", "")):
		"weapon_jrpg":
			return ["weapon"]
		"armor":
			var slot := str(item.get("slot", ""))
			# Existing native body armor keeps its meaning without rewriting sources.
			if slot in ["armor", "body"]: return ["armor"]
			return []
		"shoes":
			return ["shoes"]
		"accessory":
			return ["accessory1", "accessory2"]
	return []


static func import_saved(raw: Variant) -> Dictionary:
	var result := normalize(raw)
	var returned: Array[String] = []
	if typeof(raw) != TYPE_DICTIONARY: return {"equipment": result, "returnedItems": returned}
	for raw_slot in raw:
		var slot := str(raw_slot)
		if slot in SLOTS: continue
		var value: Variant = raw[raw_slot]
		if value == null or str(value).strip_edges().is_empty(): continue
		var item_id := str(value).strip_edges()
		var mapped := str({"body": "armor", "accessory": "accessory1"}.get(slot, ""))
		if not mapped.is_empty() and result[mapped] == null:
			result[mapped] = item_id
		else:
			# Retired arena_weapon/head and unknown saved slots return every instance.
			returned.append(item_id)
	return {"equipment": result, "returnedItems": returned}


static func has_legacy_slots(raw: Variant) -> bool:
	if not raw is Dictionary: return false
	for slot in ["arena_weapon", "head", "body", "accessory"]:
		if raw.has(slot): return true
	return false


static func inventory_views(inventory: Dictionary, items: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for raw_id in inventory:
		var item_id := str(raw_id).strip_edges()
		var count := int(inventory[raw_id])
		if item_id.is_empty() or count <= 0:
			continue
		var item: Dictionary = items.get(item_id, {})
		var kind := str(item.get("kind", "material"))
		rows.append({
			"itemId": item_id,
			"nameRu": str(item.get("nameRu", item.get("name", item_id))),
			"count": count,
			"kind": kind,
			"slot": str(item.get("slot", "none")),
			"atk": int(item.get("atk", 0)),
			"def": int(item.get("def", 0)),
			"hpRestore": int(item.get("hpRestore", 0)),
			"mpRestore": int(item.get("mpRestore", 0)),
			"reviveHp": int(item.get("reviveHp", 0)),
			"arenaOnly": kind == "weapon_arena",
			"canEquip": not slot_for_item(item).is_empty(),
			"canUse": (
				str(item.get("useIn", "explore")) in ["explore", "both"]
				and (
					int(item.get("hpRestore", 0)) > 0
					or int(item.get("mpRestore", 0)) > 0
					or int(item.get("reviveHp", 0)) > 0
					or not item.get("teachesAbility", {}).is_empty()
				)
			),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("nameRu", "")).naturalnocasecmp_to(str(b.get("nameRu", ""))) < 0
	)
	return rows


static func combat_stats(equipment: Dictionary, items: Dictionary) -> Dictionary:
	var eq := normalize(equipment)
	var explore_atk := UNARMED_ATK
	var defense := UNARMED_DEF
	explore_atk += _stat(items, eq.get("weapon"), "atk")
	for slot in ["accessory1", "accessory2"]: explore_atk += _stat(items, eq.get(slot), "atk")
	for slot in ["armor", "shoes", "accessory1", "accessory2"]: defense += _stat(items, eq.get(slot), "def")
	# Compatibility projection only: the same weapon now serves both modes.
	return {"atk": explore_atk, "def": defense, "arenaAtk": explore_atk}


static func equip(
	inventory: Dictionary,
	equipment: Dictionary,
	item_id: String,
	items: Dictionary,
	preferred_slot := "",
) -> Dictionary:
	var inv := EmberEconomy.compact_counts(inventory)
	var eq := normalize(equipment)
	var item: Dictionary = items.get(item_id, {})
	if item.is_empty():
		return _failure("missing_item", inv, eq)
	var slots := slots_for_item(item)
	if slots.is_empty():
		return _failure("cannot_equip", inv, eq)
	var slot := preferred_slot
	if slot.is_empty():
		slot = slots[0]
		for candidate in slots:
			if eq.get(candidate) == null:
				slot = candidate
				break
	if slot not in slots: return _failure("wrong_slot", inv, eq)
	if int(inv.get(item_id, 0)) < 1:
		return _failure("not_in_bag", inv, eq)
	_set_count(inv, item_id, int(inv.get(item_id, 0)) - 1)
	var previous: Variant = eq.get(slot, null)
	if previous != null and not str(previous).is_empty():
		inv[str(previous)] = int(inv.get(str(previous), 0)) + 1
	eq[slot] = item_id
	return {"ok": true, "reason": "", "inventory": inv, "equipment": eq}


static func unequip(
	inventory: Dictionary,
	equipment: Dictionary,
	slot: String,
	_items: Dictionary,
) -> Dictionary:
	var inv := EmberEconomy.compact_counts(inventory)
	var eq := normalize(equipment)
	if slot not in SLOTS:
		return _failure("empty_slot", inv, eq)
	var item_id: Variant = eq.get(slot, null)
	if item_id == null or str(item_id).is_empty():
		return _failure("empty_slot", inv, eq)
	inv[str(item_id)] = int(inv.get(str(item_id), 0)) + 1
	eq[slot] = null
	return {"ok": true, "reason": "", "inventory": inv, "equipment": eq}


static func use_item(
	inventory: Dictionary,
	equipment: Dictionary,
	item_id: String,
	items: Dictionary,
) -> Dictionary:
	var inv := EmberEconomy.compact_counts(inventory)
	var eq := normalize(equipment)
	var item: Dictionary = items.get(item_id, {})
	if item.is_empty():
		return _failure("missing_item", inv, eq)
	var heal := int(item.get("hpRestore", 0))
	var mana := int(item.get("mpRestore", 0))
	var revive_hp := int(item.get("reviveHp", 0))
	if (
		str(item.get("useIn", "explore")) not in ["explore", "both"]
		or (heal <= 0 and mana <= 0 and revive_hp <= 0 and item.get("teachesAbility", {}).is_empty())
	):
		return _failure("cannot_use", inv, eq)
	if int(inv.get(item_id, 0)) < 1:
		return _failure("not_in_bag", inv, eq)
	_set_count(inv, item_id, int(inv.get(item_id, 0)) - 1)
	return {
		"ok": true,
		"reason": "",
		"inventory": inv,
		"equipment": eq,
		"heal": heal,
		"mana": mana,
		"reviveHp": revive_hp,
	}


static func failure_ru(reason: String) -> String:
	match reason:
		"missing_item":
			return "Нет такого предмета"
		"not_in_bag":
			return "Нет в сумке"
		"empty_slot":
			return "Слот пуст"
		"cannot_use":
			return "Нельзя использовать"
		"wrong_hero":
			return "Этот герой не может надеть предмет"
		"missing_hero":
			return "Герой не найден"
		"target_alive":
			return "Предмет предназначен для павшего героя"
		_:
			return "Нельзя надеть"


static func _stat(items: Dictionary, raw_id: Variant, key: String) -> int:
	if raw_id == null:
		return 0
	var item: Dictionary = items.get(str(raw_id), {})
	return int(item.get(key, 0))


static func _set_count(counts: Dictionary, item_id: String, value: int) -> void:
	if value > 0:
		counts[item_id] = value
	else:
		counts.erase(item_id)


static func _failure(reason: String, inventory: Dictionary, equipment: Dictionary) -> Dictionary:
	return {
		"ok": false,
		"reason": reason,
		"inventory": inventory,
		"equipment": equipment,
	}
