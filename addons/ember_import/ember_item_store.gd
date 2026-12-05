@tool
class_name EmberItemStore
extends RefCounted
## Validation/writer boundary for the shared Godot-native item catalog.

const Catalog = preload("res://scripts/ember_item_catalog.gd")
const KINDS := ["material", "consumable", "weapon_jrpg", "armor", "shoes", "accessory", "key"]
const LEGACY_KINDS := ["weapon_arena"]
const SLOTS := ["none", "weapon", "armor", "shoes", "accessory"]
const LEGACY_SLOTS := ["head", "body"]
const RARITIES := ["common", "uncommon", "rare", "epic"]
const USE_TARGETS := ["explore", "arena", "both"]
const Equipment = preload("res://scripts/ember_equipment.gd")
const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
const CombatActions = preload("res://scripts/prototypes/ember_combat_action_catalog.gd")


static func document(item_id: String) -> Dictionary:
	return Catalog.definition(item_id)


static func owner(item_id: String) -> String:
	return Catalog.owner(item_id)


static func source_path(item_id: String) -> String:
	return Catalog.native_path(item_id) if owner(item_id) == "native" else ""


static func ids() -> Array[String]:
	return Catalog.ids()


static func icon_ids() -> Array[String]:
	return Catalog.icon_ids()


static func exists(item_id: String) -> bool:
	return not owner(item_id).is_empty()


static func combat_action_options() -> Dictionary:
	var result := {}
	for action in CombatActions.resources():
		if Combat.supports_item_action(action.to_definition()):
			result[action.action_id] = action.display_name
	return result


static func suggested_id(source: String) -> String:
	var clean := source.strip_edges().to_lower()
	var expression := RegEx.new()
	expression.compile("[^a-z0-9_-]+")
	clean = expression.sub(clean, "_", true).strip_edges().trim_prefix("_").trim_suffix("_")
	return "%s_item" % (clean if not clean.is_empty() else "new")


static func normalized_document(raw: Dictionary) -> Dictionary:
	var result := raw.duplicate(true)
	result["id"] = str(raw.get("id", "")).strip_edges()
	result["name"] = str(raw.get("name", "")).strip_edges()
	result["nameRu"] = str(raw.get("nameRu", "")).strip_edges()
	result["kind"] = str(raw.get("kind", "material")).strip_edges()
	result["slot"] = str(raw.get("slot", "none")).strip_edges()
	if result.kind == "armor" and result.slot == "body": result.slot = "armor"
	result["rarity"] = str(raw.get("rarity", "common")).strip_edges()
	result["useIn"] = str(raw.get("useIn", "explore")).strip_edges()
	result["stackMax"] = maxi(1, roundi(float(raw.get("stackMax", 1))))
	result["iconId"] = str(raw.get("iconId", "")).strip_edges()
	for key in ["atk", "def", "hpRestore", "mpRestore", "reviveHp", "sellPrice"]:
		result[key] = maxi(0, roundi(float(raw.get(key, 0))))
	result["combatRange"] = clampi(roundi(float(raw.get("combatRange", 1))), 0, 99)
	result["unsellable"] = bool(raw.get("unsellable", false))
	result["notesRu"] = str(raw.get("notesRu", "")).strip_edges()
	if raw.has("combatActionId"):
		result["combatActionId"] = str(raw.combatActionId).strip_edges()
	if raw.has("animationItemId"):
		result["animationItemId"] = str(raw.animationItemId).strip_edges()
	var tags: Array[String] = []
	var raw_tags: Variant = raw.get("tags", [])
	if typeof(raw_tags) == TYPE_ARRAY or typeof(raw_tags) == TYPE_PACKED_STRING_ARRAY:
		for raw_tag in raw_tags:
			var tag := str(raw_tag).strip_edges()
			if not tag.is_empty() and tag not in tags:
				tags.append(tag)
	result["tags"] = tags
	for key in ["hpBonus", "mpBonus", "combatDelay"]:
		if raw.has(key): result[key] = int(raw[key])
	for key in Equipment.SHOE_BONUS_LIMITS:
		# Preserve malformed values for validation instead of silently coercing them.
		if raw.has(key) and typeof(raw[key]) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(raw[key])) and float(raw[key]) == floor(float(raw[key])):
			result[key] = int(raw[key])
	if raw.has("allowedHeroIds") and typeof(raw.allowedHeroIds) in [TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY]:
		var allowed: Array[String] = []
		for raw_id in raw.allowedHeroIds:
			var hero_id := str(raw_id).strip_edges()
			if not hero_id.is_empty() and hero_id not in allowed: allowed.append(hero_id)
		result["allowedHeroIds"] = allowed
	return result


static func validation_errors(raw: Dictionary) -> Array[String]:
	var value := normalized_document(raw)
	var errors: Array[String] = []
	if raw.has("timeModifiers"):
		errors.append_array(preload("res://scripts/prototypes/ember_combat_time_modifiers.gd").validation_errors(raw.timeModifiers))
	for key in Equipment.SHOE_BONUS_LIMITS:
		if not raw.has(key): continue
		var number: Variant = raw[key]
		var bounds: Vector2i = Equipment.SHOE_BONUS_LIMITS[key]
		if typeof(number) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(number)) or float(number) != floor(float(number)) or number < bounds.x or number > bounds.y:
			errors.append("%s: укажите целое число от %d до %d." % [key, bounds.x, bounds.y])
	if not _valid_id(str(value.get("id", ""))):
		errors.append("ID: только a-z, 0-9, _ и -, первый символ — буква или цифра.")
	if str(value.get("nameRu", "")).is_empty():
		errors.append("Укажите русское название предмета.")
	if str(value.get("kind", "")) not in KINDS + LEGACY_KINDS:
		errors.append("Выберите поддерживаемый тип предмета.")
	if str(value.get("slot", "")) not in SLOTS + LEGACY_SLOTS:
		errors.append("Выберите поддерживаемый слот.")
	if str(value.get("kind", "")) == "armor" and str(value.get("slot", "")) not in ["armor", "head"]:
		errors.append("Броне нужен слот брони. Старый головной убор хранится в сумке до изменения типа.")
	if raw.has("allowedHeroIds") and typeof(raw.allowedHeroIds) not in [TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY]:
		errors.append("Список героев должен содержать ID; пустой список разрешает экипировку всем.")
	var animation_item_id := str(value.get("animationItemId", ""))
	if value.kind == "weapon_jrpg" and not animation_item_id.is_empty():
		var base_weapon := Catalog.definition(animation_item_id)
		if animation_item_id == value.id or base_weapon.get("kind", "") != "weapon_jrpg" \
				or not str(base_weapon.get("animationItemId", "")).is_empty():
			errors.append("Для модели и хвата выберите существующее базовое оружие.")
	if raw.has("combatDelay") and int(value.get("combatDelay", 100)) < 1:
		errors.append("Задержка применения в бою должна быть не меньше 1.")
	if str(value.get("rarity", "")) not in RARITIES:
		errors.append("Выберите редкость.")
	if str(value.get("useIn", "")) not in USE_TARGETS:
		errors.append("Выберите режим использования.")
	var combat_action_id := str(value.get("combatActionId", ""))
	if not combat_action_id.is_empty() and value.kind == "consumable":
		if value.useIn != "arena" or Combat.item_restores_resources(value):
			errors.append("Предмет с приёмом используется только в бою. Уберите отдельные эффекты HP, MP и воскрешения.")
		var action := CombatActions.resource(combat_action_id)
		if action == null or not Combat.supports_item_action(action.to_definition()) or not action.validation_errors().is_empty():
			errors.append("Выберите приём по бойцу, клетке или области, который выполняется одним бойцом.")
	elif value.kind == "consumable" and value.useIn in ["arena", "both"] and not Combat.item_restores_resources(value):
		errors.append("Боевому расходнику нужен приём, восстановление HP/MP или воскрешение.")
	var icon_id := str(value.get("iconId", ""))
	var contents: Variant = raw.get("openContents",{})
	if not contents is Dictionary:
		errors.append("Содержимое должно быть списком предметов и количеств.")
	else:
		for id in contents:
			var count: Variant = contents[id]
			if not id is String or id == str(value.get("id","")) or Catalog.definition(str(id)).is_empty():
				errors.append("Содержимое: выберите существующий другой предмет.")
			if typeof(count) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(count)) or count < 1 or count > 999 or count != floor(float(count)):
				errors.append("Количество содержимого: целое число от1 до999.")
	var script_id := str(raw.get("useScriptId","")).strip_edges()
	if contents is Dictionary and not contents.is_empty() and not script_id.is_empty(): errors.append("Разделите контейнер и читаемый предмет: открытие выдаёт содержимое, событие принадлежит письму внутри.")
	if not script_id.is_empty() and EmberActionCatalog.document(script_id).is_empty(): errors.append("Выберите существующее действие использования.")
	var world_scene := str(raw.get("worldScene","")).strip_edges()
	if not world_scene.is_empty() and (not world_scene.begins_with("res://") or not ResourceLoader.exists(world_scene) or not load(world_scene) is PackedScene):
		errors.append("Для выбрасывания нужна существующая сцена предмета в проекте.")
	if not icon_id.is_empty() and icon_id not in icon_ids():
		errors.append("Выберите существующую пиксельную иконку.")
	return errors


static func write_document(raw: Dictionary) -> int:
	var value := normalized_document(raw)
	var errors := validation_errors(value)
	if not errors.is_empty():
		push_error("Ember item: %s" % " ".join(errors))
		return ERR_INVALID_DATA
	return Catalog.write_native(value)


static func snapshot(item_id: String) -> Dictionary:
	return Catalog.snapshot(item_id)


static func restore_snapshot(snapshot_value: Dictionary) -> int:
	return Catalog.restore(snapshot_value)


static func _valid_id(value: String) -> bool:
	if value.is_empty():
		return false
	var expression := RegEx.new()
	return expression.compile("^[a-z0-9][a-z0-9_-]*$") == OK and expression.search(value) != null
