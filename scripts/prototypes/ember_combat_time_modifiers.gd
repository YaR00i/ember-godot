extends RefCounted
## Shared authoring schema for the first numeric ability modifiers.

const PARAMETERS := {"speed": "SPEED", "windup": "Подготовка", "recovery": "Восстановление"}
const FILTERS := {
	"all": "Все приёмы", "casting": "Требует произнесения", "healing": "Лечение HP",
	"physical": "Физический контакт", "magical": "Магический контакт",
	"basic": "Базовая группа", "skill": "Группа «Умения»",
	"magic": "Группа «Магия»", "item": "Боевой предмет",
}


static func validation_errors(rows: Variant) -> Array[String]:
	var errors: Array[String] = []
	if not rows is Array:
		return ["Поправки времени должны быть списком правил."]
	for row in rows:
		if not valid(row):
			errors.append("Поправка времени: выберите параметр и фильтр, укажите целые поправки. SPEED действует на все приёмы.")
	return errors


static func valid(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	var parameter: Variant = raw.get("parameter", "")
	var filter: Variant = raw.get("filter", "all")
	return PARAMETERS.has(parameter) and FILTERS.has(filter) and (parameter != "speed" or filter == "all") \
		and raw.get("basis", "original") in ["original", "effective"] \
		and _integer(raw.get("flat", 0)) and _integer(raw.get("percent", 0))


static func _integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and absf(float(value)) <= 9999.0 and floorf(float(value)) == float(value)
