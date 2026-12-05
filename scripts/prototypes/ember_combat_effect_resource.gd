@tool
class_name EmberCombatEffectResource
extends Resource
## One reusable, authored effect step. Actions may compose several steps, while
## the combat resolver remains the only owner of their runtime semantics.

const StatusCatalog := preload("res://scripts/prototypes/ember_combat_status_catalog.gd")

enum Operation {
	APPLY_STATUS,
	REMOVE_STATUS,
	PUSH,
	CELL_PATCH,
	SPREAD,
	RESTORE_HP,
	MOVE_ACTOR,
	ACTIVATE_FOCUS,
}
enum BlockMode { KEEP, OPEN, BLOCK }
enum Removal { IDS, DEBUFFS, BUFFS }

const OPERATION_IDS := [
	"apply_status", "remove_status", "push", "cell_patch", "spread",
	"restore_hp", "move_actor", "activate_focus",
]
const OPERATION_LABELS := [
	"Наложить статус", "Снять статусы", "Толчок", "Изменить клетку", "Распространить стихию",
	"Восстановить HP", "Переместить применяющего", "Активировать узел",
]
const BLOCK_MODE_IDS := ["keep", "open", "block"]
const BLOCK_MODE_LABELS := ["Не менять", "Убрать преграду", "Поставить преграду"]

@export_group("Эффект")
@export var effect_id := ""
@export var display_name := "Новый эффект"
@export_multiline var description := ""
@export_enum(
	"Наложить статус", "Снять статусы", "Толчок", "Изменить клетку",
	"Распространить стихию", "Восстановить HP", "Переместить применяющего",
	"Активировать узел",
) var operation: int = Operation.APPLY_STATUS

@export_group("Статус")
@export var status_id := ""
@export_range(0, 12, 1) var status_duration := 0
@export var status_on_actor := false
@export var remove_status_ids := PackedStringArray()
@export_enum("Выбранные статусы", "Все ослабления", "Все усиления") var remove_status_kind: int = Removal.IDS

@export_group("Условия эффекта · до применения приёма")
## All required statuses must be present and all forbidden statuses absent on
## the original target. Earlier steps and the base preset do not change this test.
@export var target_required_status_ids := PackedStringArray()
@export var target_forbidden_status_ids := PackedStringArray()

@export_group("Толчок")
@export_range(0, 8, 1) var force := 0

@export_group("Клетка и террейн")
## The same canonical elevation used by movement, LOS and AI is changed. The
## authored Battlefield Resource is never mutated; the patch lives in battle state.
@export_range(-8, 8, 1) var elevation_delta := 0
@export_enum("Не менять", "Убрать преграду", "Поставить преграду") var block_mode: int = BlockMode.KEEP
@export var add_cell_tags := PackedStringArray()
@export var remove_cell_tags := PackedStringArray()

@export_group("Распространение")
@export_range(0, 8, 1) var spread_radius := 0
@export var spread_status_ids := PackedStringArray()
@export var spread_cell_tags := PackedStringArray()
## Used when a terrain tag is the source and there is no unit duration to copy.
@export_range(1, 12, 1) var spread_status_duration := 2
@export var spread_to_units := true
@export var spread_to_cells := true

@export_group("Лечение")
@export_range(0, 999, 1) var restore_hp_amount := 0

const MOVEMENT_KINDS := ["jump", "dash", "teleport"]
@export_group("Особое перемещение")
@export_enum("Прыжок", "Рывок", "Телепортация") var movement_kind := 0
## Maximum absolute height difference of the destination. Range and line of
## sight still belong to the action, while occupancy belongs to the battlefield.
@export_range(0, 16, 1) var move_max_height_delta := 0

@export_group("Вид")
@export var ui_color := Color("d8dee9")
@export var icon: Texture2D


func operation_id() -> String:
	return str(OPERATION_IDS[clampi(operation, 0, OPERATION_IDS.size() - 1)])


func operation_label() -> String:
	return str(OPERATION_LABELS[clampi(operation, 0, OPERATION_LABELS.size() - 1)])


func block_mode_id() -> String:
	return str(BLOCK_MODE_IDS[clampi(block_mode, 0, BLOCK_MODE_IDS.size() - 1)])


func block_mode_label() -> String:
	return str(BLOCK_MODE_LABELS[clampi(block_mode, 0, BLOCK_MODE_LABELS.size() - 1)])


func to_definition() -> Dictionary:
	return {
		"id": effect_id.strip_edges(),
		"name": display_name.strip_edges(),
		"description": description.strip_edges(),
		"operation": operation_id(),
		"statusId": status_id.strip_edges(),
		"statusDuration": status_duration,
		"statusOnActor": status_on_actor,
		"removeStatusIds": Array(remove_status_ids),
		"removeStatusKind": ["", "debuff", "buff"][clampi(remove_status_kind, 0, Removal.BUFFS)],
		"targetRequiredStatusIds": Array(target_required_status_ids),
		"targetForbiddenStatusIds": Array(target_forbidden_status_ids),
		"force": force,
		"elevationDelta": elevation_delta,
		"blockMode": block_mode_id(),
		"addCellTags": Array(add_cell_tags),
		"removeCellTags": Array(remove_cell_tags),
		"spreadRadius": spread_radius,
		"spreadStatusIds": Array(spread_status_ids),
		"spreadCellTags": Array(spread_cell_tags),
		"spreadStatusDuration": spread_status_duration,
		"spreadToUnits": spread_to_units,
		"spreadToCells": spread_to_cells,
		"restoreHpAmount": restore_hp_amount,
		"moveMaxHeightDelta": move_max_height_delta,
		"movementKind": MOVEMENT_KINDS[clampi(movement_kind, 0, MOVEMENT_KINDS.size() - 1)],
		"uiColor": ui_color,
		"icon": icon,
		"iconPath": icon.resource_path if icon != null else "",
	}


func validation_errors() -> Array[String]:
	var errors: Array[String] = []
	if not _valid_id(effect_id):
		errors.append("ID эффекта: используйте a-z, 0-9, _ или -.")
	if display_name.strip_edges().is_empty():
		errors.append("Укажите понятное название эффекта.")
	if description.strip_edges().is_empty():
		errors.append("Опишите результат эффекта для библиотеки.")
	_validate_status_list(target_required_status_ids, "Обязательный статус цели", errors)
	_validate_status_list(target_forbidden_status_ids, "Запрещённый статус цели", errors)
	for values in [target_required_status_ids, target_forbidden_status_ids]:
		for id in values:
			if id != id.strip_edges(): errors.append("Условие эффекта: ID статуса не должен содержать пробелы по краям.")
	for id in target_required_status_ids:
		if id.strip_edges() in target_forbidden_status_ids:
			errors.append("Условие эффекта: статус %s одновременно требуется и запрещён." % id)
	match operation:
		Operation.APPLY_STATUS:
			if not _valid_id(status_id):
				errors.append("Для наложения укажите стабильный ID статуса.")
			elif StatusCatalog.resource(status_id) == null:
				errors.append("Статус %s отсутствует в боевом каталоге." % status_id)
			if status_duration < 0 or status_duration > 12:
				errors.append("Длительность: 0 использует настройку статуса, иначе от 1 до 12 ходов.")
			var status := StatusCatalog.resource(status_id)
			if status != null:
				for error in status.call("validation_errors"): errors.append("Статус %s: %s" % [status_id, error])
		Operation.REMOVE_STATUS:
			if remove_status_kind < Removal.IDS or remove_status_kind > Removal.BUFFS:
				errors.append("Выберите правило снятия состояний.")
			elif remove_status_kind == Removal.IDS:
				_validate_status_list(remove_status_ids, "Снимаемый статус", errors)
				if remove_status_ids.is_empty():
					errors.append("Добавьте хотя бы один снимаемый статус.")
		Operation.PUSH:
			if force <= 0:
				errors.append("Сила толчка должна быть больше нуля.")
		Operation.CELL_PATCH:
			_validate_id_list(add_cell_tags, "Добавляемый тег клетки", errors)
			_validate_id_list(remove_cell_tags, "Удаляемый тег клетки", errors)
			if (
				elevation_delta == 0
				and block_mode == BlockMode.KEEP
				and add_cell_tags.is_empty()
				and remove_cell_tags.is_empty()
			):
				errors.append("Изменение клетки пока ничего не меняет.")
		Operation.SPREAD:
			_validate_status_list(spread_status_ids, "Распространяемый статус", errors)
			_validate_id_list(spread_cell_tags, "Распространяемый тег клетки", errors)
			if spread_radius <= 0:
				errors.append("Радиус распространения должен быть больше нуля.")
			if spread_status_ids.is_empty() and spread_cell_tags.is_empty():
				errors.append("Укажите хотя бы один статус или тег для распространения.")
			if not spread_to_units and not spread_to_cells:
				errors.append("Распространение должно затрагивать бойцов, клетки или оба варианта.")
		Operation.RESTORE_HP:
			if restore_hp_amount <= 0:
				errors.append("Лечение должно восстанавливать больше нуля HP.")
		Operation.MOVE_ACTOR:
			if movement_kind < 0 or movement_kind >= MOVEMENT_KINDS.size():
				errors.append("Выберите допустимый тип особого перемещения.")
			if not target_required_status_ids.is_empty() or not target_forbidden_status_ids.is_empty():
				errors.append("Перемещение выбирает свободную клетку: условия статусов цели неприменимы. Очистите условия.")
			if move_max_height_delta < 0 or move_max_height_delta > 16:
				errors.append("Перепад высоты должен быть от 0 до 16.")
		Operation.ACTIVATE_FOCUS:
			pass
	return errors


func content_signature() -> String:
	var signature := "|".join([
		effect_id, display_name, description, operation_id(), status_id,
		str(status_duration), ",".join(remove_status_ids), str(remove_status_kind), str(force),
		",".join(target_required_status_ids), ",".join(target_forbidden_status_ids),
		str(elevation_delta), block_mode_id(), ",".join(add_cell_tags),
		",".join(remove_cell_tags), str(spread_radius),
		",".join(spread_status_ids), ",".join(spread_cell_tags),
		str(spread_status_duration), str(spread_to_units), str(spread_to_cells),
		str(restore_hp_amount), str(move_max_height_delta),
		ui_color.to_html(true), icon.resource_path if icon != null else "",
	])
	if movement_kind != 0: signature += "|movement:" + str(movement_kind)
	if status_on_actor: signature += "|status-on-actor"
	return signature


func behavior_summary() -> String:
	var conditions := PackedStringArray()
	if not target_required_status_ids.is_empty(): conditions.append("есть все: " + ", ".join(target_required_status_ids))
	if not target_forbidden_status_ids.is_empty(): conditions.append("нет ни одного: " + ", ".join(target_forbidden_status_ids))
	var prefix := ""
	if not conditions.is_empty():
		prefix = "Только если у цели " + "; ".join(conditions) + ". Проверка до применения приёма; пустая клетка не подходит. Иначе пропускается только этот эффект.\n"
	return prefix + _operation_summary()


func _operation_summary() -> String:
	match operation:
		Operation.APPLY_STATUS:
			return "Наложить %s. Длительность: %s. Повтор и модификаторы задаются карточкой статуса; устойчивость цели сокращает длительность." % [status_id if not status_id.is_empty() else "выбранный статус", "из карточки статуса" if status_duration == 0 else "%d хода бойца" % status_duration]
		Operation.REMOVE_STATUS:
			return ["Снять выбранные статусы.", "Очистить цель от всех ослаблений.", "Рассеять все усиления цели."][clampi(remove_status_kind, 0, Removal.BUFFS)]
		Operation.PUSH: return "Оттолкнуть цель на соседнюю допустимую клетку. Сила сравнивается со стойкостью цели; высота и падение проверяются общим расчётом."
		Operation.CELL_PATCH: return "Изменить высоту, преграду или теги клетки до конца этого боя. Исходное боевое поле не перезаписывается."
		Operation.SPREAD: return "Перенести выбранные состояния/теги из источника в заданный радиус. Для источника-клетки длительность задаётся отдельно."
		Operation.RESTORE_HP: return "Восстановить %d HP живой цели, не превышая её максимум." % restore_hp_amount
		Operation.MOVE_ACTOR: return "Переместить применяющего на свободную клетку. Дальность задаётся приёмом; этот эффект ограничивает перепад высоты."
		Operation.ACTIVATE_FOCUS: return "Активировать узел боевого поля. Цель и дальность задаются приёмом."
	return "Выберите поддерживаемую операцию."


func _validate_id_list(values: PackedStringArray, label: String, errors: Array[String]) -> void:
	var seen := {}
	for raw_value in values:
		var value := str(raw_value).strip_edges()
		if not _valid_id(value):
			errors.append("%s: используйте a-z, 0-9, _ или -." % label)
		elif seen.has(value):
			errors.append("%s %s добавлен дважды." % [label, value])
		seen[value] = true


func _validate_status_list(values: PackedStringArray, label: String, errors: Array[String]) -> void:
	_validate_id_list(values, label, errors)
	for raw_value in values:
		var value := str(raw_value).strip_edges()
		if _valid_id(value) and StatusCatalog.resource(value) == null:
			errors.append("%s %s отсутствует в боевом каталоге." % [label, value])


func _valid_id(value: String) -> bool:
	var clean := value.strip_edges()
	if clean.is_empty():
		return false
	var expression := RegEx.new()
	return expression.compile("^[a-z0-9][a-z0-9_-]*$") == OK and expression.search(clean) != null
