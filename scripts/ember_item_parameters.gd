extends RefCounted
## Shared definitions and typed values belonging to an individual item.

const Definition := preload("res://scripts/ember_item_parameter_resource.gd")
const ROOT := "res://content/item_parameters"
const DEFAULTS := {"element": "neutral", "code": 0}
static var _library: Dictionary[String, Definition] = {}
static var _loaded := false


static func refresh() -> void:
	_library.clear()
	var files := ResourceLoader.list_directory(ROOT)
	files.sort()
	for file in files:
		if file.get_extension() != "tres": continue
		var resource := ResourceLoader.load(ROOT.path_join(file)) as Definition
		if resource != null and resource.parameter_id == file.get_basename():
			_library[resource.parameter_id] = resource
	_loaded = true


static func definitions() -> Dictionary[String, Definition]:
	if not _loaded: refresh()
	return _library


static func definition(property: String) -> Definition:
	return definitions().get(property)


static func normalize(raw: Variant) -> Dictionary:
	var result := {}
	if raw is Dictionary:
		for property in raw:
			if property is String and valid(property, raw[property]):
				result[property] = int(raw[property]) if is_integer(property) else raw[property]
	return result


static func valid(property: String, value: Variant) -> bool:
	var entry := definition(property)
	if entry == null: return false
	if entry.kind == Definition.Kind.INTEGER: return Definition.integer_valid(value)
	return value is String and not entry.value_entry(value).is_empty()


static func is_integer(property: String) -> bool:
	var entry := definition(property)
	return entry != null and entry.kind == Definition.Kind.INTEGER


static func rule_is_valid(rule: Variant) -> bool:
	return rule is Dictionary and valid(str(rule.get("property", "")), rule.get("value"))


static func matches(values: Dictionary, rule: Dictionary) -> bool:
	if not rule_is_valid(rule): return false
	return values.get(rule.property, DEFAULTS.get(rule.property)) == rule.value


static func with_assignment(values: Dictionary, rule: Dictionary) -> Dictionary:
	var result := normalize(values)
	if rule_is_valid(rule):
		result[rule.property] = int(rule.value) if is_integer(rule.property) else rule.value
	return result


static func description(rule: Dictionary) -> String:
	if not rule_is_valid(rule): return "Выбери параметр"
	var entry := definition(rule.property)
	var id := _value_id(entry, rule.value)
	var label := str(entry.value_entry(id).get("label", "")).strip_edges()
	return "%s = %s" % [entry.display_name, id if label.is_empty() else label]


static func effects(values: Dictionary) -> Dictionary[String, PackedScene]:
	var result: Dictionary[String, PackedScene] = {}
	for property in values:
		var entry := definition(property)
		if entry == null: continue
		var effect := entry.value_entry(_value_id(entry, values[property])).get("effect") as PackedScene
		if effect != null: result[property] = effect
	return result


static func _value_id(entry: Definition, value: Variant) -> String:
	return str(int(value)) if entry.kind == Definition.Kind.INTEGER else str(value)
