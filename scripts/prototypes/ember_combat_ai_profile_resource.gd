@tool
class_name EmberCombatAiProfileResource
extends Resource
## Reusable deterministic decision policy. It ranks previews produced by the
## shared resolver; it never applies damage/statuses or owns movement rules.

enum TargetPriority { LOWEST_HP, HIGHEST_HP, NEAREST, FARTHEST, ISOLATED }
enum ActionPriority { UNIT_ORDER, HIGHEST_POWER, FASTEST }
enum LowHpBehavior { KEEP_FIGHTING, DEFEND_IF_AVAILABLE }
enum TacticalRole { STANDARD, DEFENDER, ASSAULT, FLANKER, ARCHER, MAGE, CONTROLLER, SUPPORT, SABOTEUR }
enum PositioningBehavior { HOLD_POSITION, MOVE_TO_ACTION, KEEP_DISTANCE }

const ROLE_IDS := ["standard", "defender", "assault", "flanker", "archer", "mage", "controller", "support", "saboteur"]
const ROLE_LABELS := ["Обычная", "Защитник", "Штурмовик", "Манёвренный", "Стрелок", "Маг", "Контролёр", "Поддержка", "Диверсант"]
const TARGET_IDS := ["lowest_hp", "highest_hp", "nearest", "farthest", "isolated"]
const TARGET_LABELS := ["Самая раненая цель", "Самая стойкая цель", "Ближайшая цель", "Дальняя цель", "Цель вдали от союзников"]
const ACTION_IDS := ["unit_order", "highest_power", "fastest"]
const ACTION_LABELS := ["Порядок карточек бойца", "Максимальная сила", "Минимальная задержка"]
const LOW_HP_IDS := ["keep_fighting", "defend_if_available"]
const LOW_HP_LABELS := ["Продолжать бой", "Защищаться, если возможно"]
const POSITIONING_IDS := ["hold_position", "move_to_action", "keep_distance"]
const POSITIONING_LABELS := ["Держать позицию", "Искать клетку для действия", "Держать дистанцию"]

@export_group("Профиль AI")
@export var profile_id := ""
@export var display_name := "Новый профиль"
@export_multiline var description := ""

@export_group("Решение хода")
@export_enum("Обычная", "Защитник", "Штурмовик", "Манёвренный", "Стрелок", "Маг", "Контролёр", "Поддержка", "Диверсант") var tactical_role: int = TacticalRole.STANDARD
@export_enum("Нет", "Защитник", "Штурмовик", "Манёвренный", "Стрелок", "Маг", "Контролёр", "Поддержка", "Диверсант") var secondary_role: int = TacticalRole.STANDARD
@export_enum("Самая раненая", "Самая стойкая", "Ближайшая", "Дальняя", "Вдали от союзников") var target_priority: int = TargetPriority.LOWEST_HP
@export_enum("Порядок карточек", "Максимальная сила", "Минимальная задержка") var action_priority: int = ActionPriority.UNIT_ORDER
@export var prefer_elemental_reactions := false
@export var avoid_ally_chains := false
@export_enum("Держать позицию", "Искать клетку для действия", "Держать дистанцию") var positioning_behavior: int = PositioningBehavior.MOVE_TO_ACTION

@export_group("Низкое здоровье")
@export_range(0, 100, 1, "suffix:%") var low_hp_threshold_percent := 0
@export_enum("Продолжать бой", "Защищаться при возможности") var low_hp_behavior: int = LowHpBehavior.KEEP_FIGHTING

@export_group("Вид")
@export var accent_color := Color("ef8d78")
@export var icon: Texture2D


func tactical_role_id() -> String:
	return ROLE_IDS[clampi(tactical_role, 0, ROLE_IDS.size() - 1)]


func target_priority_id() -> String:
	return str(TARGET_IDS[clampi(target_priority, 0, TARGET_IDS.size() - 1)])


func target_priority_label() -> String:
	return str(TARGET_LABELS[clampi(target_priority, 0, TARGET_LABELS.size() - 1)])


func action_priority_id() -> String:
	return str(ACTION_IDS[clampi(action_priority, 0, ACTION_IDS.size() - 1)])


func action_priority_label() -> String:
	return str(ACTION_LABELS[clampi(action_priority, 0, ACTION_LABELS.size() - 1)])


func low_hp_behavior_id() -> String:
	return str(LOW_HP_IDS[clampi(low_hp_behavior, 0, LOW_HP_IDS.size() - 1)])


func low_hp_behavior_label() -> String:
	return str(LOW_HP_LABELS[clampi(low_hp_behavior, 0, LOW_HP_LABELS.size() - 1)])


func positioning_behavior_id() -> String:
	return str(POSITIONING_IDS[clampi(positioning_behavior, 0, POSITIONING_IDS.size() - 1)])


func positioning_behavior_label() -> String:
	return str(POSITIONING_LABELS[clampi(positioning_behavior, 0, POSITIONING_LABELS.size() - 1)])


func to_definition() -> Dictionary:
	return {
		"id": profile_id.strip_edges(),
		"name": display_name.strip_edges(),
		"description": description.strip_edges(),
		"tacticalRole": tactical_role_id(),
		"secondaryRole": ROLE_IDS[clampi(secondary_role, 0, ROLE_IDS.size() - 1)],
		"targetPriority": target_priority_id(),
		"actionPriority": action_priority_id(),
		"preferReactions": prefer_elemental_reactions,
		"avoidAllyChains": avoid_ally_chains,
		"positioningBehavior": positioning_behavior_id(),
		"lowHpThresholdPercent": low_hp_threshold_percent,
		"lowHpBehavior": low_hp_behavior_id(),
		"accentColor": accent_color,
		"icon": icon,
	}


func validation_errors() -> Array[String]:
	var errors: Array[String] = []
	if not _valid_id(profile_id):
		errors.append("ID профиля: используйте a-z, 0-9, _ или -.")
	if display_name.strip_edges().is_empty():
		errors.append("Укажите понятное название профиля.")
	if description.strip_edges().is_empty():
		errors.append("Опишите поведение профиля для автора встречи.")
	if low_hp_behavior == LowHpBehavior.DEFEND_IF_AVAILABLE and low_hp_threshold_percent <= 0:
		errors.append("Для защитного поведения задайте порог здоровья выше 0%.")
	if tactical_role not in range(ROLE_IDS.size()) or secondary_role not in range(ROLE_IDS.size()):
		errors.append("Выберите поддерживаемые тактические роли.")
	elif secondary_role != TacticalRole.STANDARD and secondary_role == tactical_role:
		errors.append("Дополнительная роль должна отличаться от основной.")
	return errors


func content_signature() -> String:
	return "|".join([
		profile_id, display_name, description, tactical_role_id(), str(secondary_role), target_priority_id(), action_priority_id(),
		positioning_behavior_id(),
		str(prefer_elemental_reactions), str(avoid_ally_chains), str(low_hp_threshold_percent), low_hp_behavior_id(),
		accent_color.to_html(true), icon.resource_path if icon != null else "",
	])


func behavior_summary() -> String:
	var secondary: String = ROLE_LABELS[clampi(secondary_role, 0, ROLE_LABELS.size() - 1)] if secondary_role != TacticalRole.STANDARD else "нет"
	return "Роль: %s · дополнительная: %s. Цель: %s. Приём: %s.\nПозиция: %s. При HP не выше %d%%: %s.\n%s ИИ выбирает только допустимые команды общего боевого расчёта." % [ROLE_LABELS[clampi(tactical_role, 0, ROLE_LABELS.size() - 1)], secondary, target_priority_label(), action_priority_label(), positioning_behavior_label(), low_hp_threshold_percent, low_hp_behavior_label(), "Предпочитает стихийные реакции и учитывает риск для своего отряда." if prefer_elemental_reactions else "Дополнительного приоритета стихийных реакций нет."]


func _valid_id(value: String) -> bool:
	var clean := value.strip_edges()
	if clean.is_empty():
		return false
	var expression := RegEx.new()
	return expression.compile("^[a-z0-9][a-z0-9_-]*$") == OK and expression.search(clean) != null
