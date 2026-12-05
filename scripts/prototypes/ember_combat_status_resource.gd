@tool
class_name EmberCombatStatusResource
extends Resource
## Canonical status definition. Instances keep ID/turns or independent dose timers;
## supported behavior is executed by the existing StatusRules/resolver.

enum Kind { BUFF, DEBUFF }
enum Reapply { REFRESH, KEEP_LONGEST, EXTEND, IGNORE }
enum Reaction { NONE, BARRIER, COVER, COUNTER }
const REACTION_IDS := ["", "barrier", "cover", "counter"]
const DAMAGE_FILTERS := ["all", "physical", "magical", "fire", "water", "cold", "lightning", "air", "earth"]
const REAPPLY_IDS := ["refresh", "keep_longest", "extend", "ignore"]
const REAPPLY_LABELS := ["Обновить длительность", "Оставить большую", "Добавить ходы", "Не менять активный статус"]

const KIND_IDS := ["buff", "debuff"]
const KIND_LABELS := ["Усиление", "Ослабление"]
const TimeModifiers := preload("res://scripts/prototypes/ember_combat_time_modifiers.gd")
const TICK_ELEMENTS := ["", "fire", "water", "cold", "lightning", "air", "earth"]
const TICK_ELEMENT_LABELS := ["Без сопротивления", "Огонь", "Вода", "Холод", "Молния", "Воздух", "Земля"]
const STAT_LABELS := {
	"str": "Сила", "mag": "Магия", "def": "Физическая защита", "res": "Магическая защита",
	"acc": "Точность", "eva": "Уклонение", "crit": "Критический шанс", "speed": "SPEED", "moveRange": "MOVE",
}

@export_group("Статус")
@export var status_id := ""
@export var display_name := "Новый статус"
@export_multiline var description := ""
@export_enum("Усиление", "Ослабление") var kind: int = Kind.DEBUFF

@export_group("Длительность и повтор")
@export_range(1, 12, 1) var default_duration := 2
@export_enum("Обновить длительность", "Оставить большую", "Добавить ходы", "Не менять активный статус") var reapply: int = Reapply.REFRESH
@export_range(1, 99, 1) var max_duration := 12
## Independent doses multiply only turn-end HP; at cap replace earliest expiry.
@export_range(1, 12, 1) var max_stacks := 1
@export var exclusive_group := ""
## Count subsequent actions for a control effect freshly applied to yourself.
@export var keep_self_application_turn := false

@export_group("Действие в бою")
@export_range(-999, 999, 1) var power_bonus := 0
@export_range(0, 400, 1) var outgoing_damage_percent := 100
@export_range(0, 400, 1) var incoming_damage_percent := 100
@export var remove_on_damage := false
@export var stat_modifiers: Dictionary[String, int] = {}
@export var time_modifiers: Array[Dictionary] = []
@export var blocks_casting := false
@export var blocks_voluntary_movement := false
@export var blocks_body_control := false
@export var blocks_reactions := false

@export_group("Управление бойцом")
@export var blocks_actions := false
@export var interrupts_preparation := false
@export var hard_control := false
@export var wakes_on_direct_damage := false
@export_enum("Свободный выбор", "Берсерк", "Замешательство") var forced_behavior := 0
@export_range(0, 400, 1) var physical_outgoing_percent := 100

@export_group("Защитная реакция")
@export_enum("Нет", "Барьер", "Перехват", "Ответный приём") var reaction_kind: int = Reaction.NONE
@export_range(1, 999, 1) var reaction_capacity := 1
@export_range(-100, 100, 1) var reaction_priority := 0
@export_range(1, 16, 1) var reaction_range := 1
@export_range(0, 100, 1) var reaction_mp_cost := 0
@export_enum("Любой", "Физический", "Магический", "Огонь", "Вода", "Холод", "Молния", "Воздух", "Земля") var reaction_damage_filter := 0
@export var reaction_action_id := ""
@export var refresh_reaction_on_turn := false

@export_group("Конец собственного хода")
@export_range(-999, 999, 1) var turn_end_hp_change := 0
@export_enum("Без сопротивления", "Огонь", "Вода", "Холод", "Молния", "Воздух", "Земля") var turn_end_damage_element := 0

@export_group("Вид")
@export var glyph := "●"
@export var ui_color := Color.WHITE
@export var icon: Texture2D


func kind_id() -> String:
	return str(KIND_IDS[clampi(kind, 0, KIND_IDS.size() - 1)])


func kind_label() -> String:
	return str(KIND_LABELS[clampi(kind, 0, KIND_LABELS.size() - 1)])


func reaction_definition() -> Dictionary:
	if reaction_kind == Reaction.NONE:
		return {}
	return {"kind": REACTION_IDS[clampi(reaction_kind, 0, REACTION_IDS.size() - 1)],
		"capacity": reaction_capacity, "priority": reaction_priority, "range": reaction_range,
		"mpCost": reaction_mp_cost, "damageFilter": DAMAGE_FILTERS[clampi(reaction_damage_filter, 0, DAMAGE_FILTERS.size() - 1)],
		"actionId": reaction_action_id, "refreshOnTurn": refresh_reaction_on_turn}


func to_definition() -> Dictionary:
	return {
		"id": status_id.strip_edges(),
		"name": display_name.strip_edges(),
		"description": description.strip_edges(),
		"kind": kind_id(),
		"icon": glyph.strip_edges(),
		"color": ui_color,
		"texture": icon,
		"texturePath": icon.resource_path if icon != null else "",
		"defaultDuration": default_duration,
		"reapply": REAPPLY_IDS[clampi(reapply, 0, REAPPLY_IDS.size() - 1)],
		"maxDuration": max_duration,
		"maxStacks": max_stacks,
		"exclusiveGroup": exclusive_group.strip_edges(),
		"keepSelfApplicationTurn": keep_self_application_turn,
		"powerBonus": power_bonus,
		"outgoingDamagePercent": outgoing_damage_percent,
		"incomingDamagePercent": incoming_damage_percent,
		"removeOnDamage": remove_on_damage,
		"statModifiers": stat_modifiers.duplicate(),
		"timeModifiers": time_modifiers.duplicate(true),
		"blocksCasting": blocks_casting,
		"blocksVoluntaryMovement": blocks_voluntary_movement,
		"blocksBodyControl": blocks_body_control,
		"blocksReactions": blocks_reactions,
		"blocksActions": blocks_actions,
		"interruptsPreparation": interrupts_preparation,
		"hardControl": hard_control,
		"wakesOnDirectDamage": wakes_on_direct_damage,
		"forcedBehavior": ["", "berserk", "confused"][clampi(forced_behavior, 0, 2)],
		"physicalOutgoingPercent": physical_outgoing_percent,
		"reaction": reaction_definition(),
		"turnEndHpChange": turn_end_hp_change,
		"turnEndDamageElement": TICK_ELEMENTS[clampi(turn_end_damage_element, 0, TICK_ELEMENTS.size() - 1)],
	}


func validation_errors() -> Array[String]:
	var errors: Array[String] = []
	if not _valid_id(status_id):
		errors.append("ID статуса: используйте a-z, 0-9, _ или -.")
	if display_name.strip_edges().is_empty():
		errors.append("Укажите понятное название статуса.")
	if description.strip_edges().is_empty():
		errors.append("Опишите состояние для автора боевого контента.")
	if glyph.strip_edges().is_empty() and icon == null:
		errors.append("Добавьте короткий знак или иконку статуса.")
	if kind not in [Kind.BUFF, Kind.DEBUFF]: errors.append("Выберите усиление или ослабление.")
	if default_duration < 1 or default_duration > 12: errors.append("Длительность по умолчанию: от 1 до 12 ходов бойца.")
	if reapply < 0 or reapply >= REAPPLY_IDS.size(): errors.append("Выберите поддерживаемое правило повторного наложения.")
	if max_duration < 1 or max_duration > 99: errors.append("Предел накопления: от 1 до 99 ходов.")
	if max_stacks == 1 and reapply == Reapply.EXTEND and max_duration < default_duration: errors.append("Предел накопления не должен быть меньше длительности по умолчанию.")
	if max_stacks < 1 or max_stacks > 12: errors.append("Предел доз: от 1 до 12.")
	if max_stacks > 1 and turn_end_hp_change == 0: errors.append("Несколько доз доступны статусам с периодическим изменением HP.")
	if not exclusive_group.is_empty() and not _valid_id(exclusive_group):
		errors.append("Группа замещения: используйте стабильный ID.")
	if keep_self_application_turn and turn_end_hp_change != 0:
		errors.append("Отсчёт со следующего действия предназначен для состояний без периодического HP.")
	if reaction_kind not in [Reaction.NONE, Reaction.BARRIER, Reaction.COVER, Reaction.COUNTER]:
		errors.append("Выберите допустимую реакцию.")
	if reaction_kind != Reaction.NONE and (kind != Kind.BUFF or max_stacks != 1 or reaction_capacity <= 0 or reaction_mp_cost < 0):
		errors.append("Реакция требует одиночного усиления с положительным запасом и допустимой ценой.")
	if reaction_kind == Reaction.BARRIER and (refresh_reaction_on_turn or reaction_mp_cost != 0 or reaction_damage_filter not in range(DAMAGE_FILTERS.size())):
		errors.append("У барьера есть фильтр урона и конечный запас, без цены за поглощение.")
	if reaction_kind == Reaction.COUNTER and not _valid_id(reaction_action_id):
		errors.append("Выберите ID ответного приёма.")
	if reaction_kind in [Reaction.COVER, Reaction.COUNTER] and reaction_range <= 0:
		errors.append("Реакция требует положительной дальности.")
	if power_bonus < -999 or power_bonus > 999: errors.append("Прибавка к силе приёма: от -999 до 999.")
	if turn_end_hp_change < -999 or turn_end_hp_change > 999: errors.append("HP в конце своего хода: от -999 до 999; плюс — лечение, минус — урон.")
	if turn_end_damage_element < 0 or turn_end_damage_element >= TICK_ELEMENTS.size() or (turn_end_damage_element != 0 and turn_end_hp_change >= 0):
		errors.append("Стихия тика применяется только к периодическому урону.")
	if forced_behavior not in [0, 1, 2] or (forced_behavior != 0 and blocks_actions):
		errors.append("Выберите либо блокировку действий, либо одно принудительное поведение.")
	if hard_control and (kind != Kind.DEBUFF or max_stacks != 1):
		errors.append("Жёсткий контроль должен быть ослаблением с одним сроком.")
	for percent in [outgoing_damage_percent, incoming_damage_percent, physical_outgoing_percent]:
		if percent < 0 or percent > 400: errors.append("Множитель урона: от 0 до 400 процентов.")
	for key in stat_modifiers:
		if not STAT_LABELS.has(key) or absi(stat_modifiers[key]) > 99:
			errors.append("Неизвестный модификатор %s или значение вне диапазона −99…99." % key)
	errors.append_array(TimeModifiers.validation_errors(time_modifiers))
	return errors


func content_signature() -> String:
	var signature := "|".join([
		status_id, display_name, description, kind_id(), glyph,
		ui_color.to_html(true), icon.resource_path if icon != null else "",
		str(default_duration), str(reapply), str(max_duration), str(power_bonus),
		str(outgoing_damage_percent), str(incoming_damage_percent), str(remove_on_damage),
		str(turn_end_hp_change), str(turn_end_damage_element), str(max_stacks), str(stat_modifiers), str(blocks_casting), str(time_modifiers),
		exclusive_group, str(keep_self_application_turn), str(blocks_voluntary_movement), str(blocks_body_control),
	])
	if reaction_kind != Reaction.NONE or blocks_reactions:
		signature += "|reaction:" + str(reaction_definition()) + "|" + str(blocks_reactions)
	if blocks_actions or interrupts_preparation or hard_control or wakes_on_direct_damage or forced_behavior != 0 or physical_outgoing_percent != 100:
		signature += "|control:" + str([blocks_actions, interrupts_preparation, hard_control, wakes_on_direct_damage, forced_behavior, physical_outgoing_percent])
	return signature


func behavior_summary() -> String:
	var counting := "Самоналожение сохраняет полный срок до следующего действия." if keep_self_application_turn else "Самоналожение расходует один ход."
	var lines: Array[String] = ["По умолчанию %d хода бойца. %s" % [default_duration, counting],
		"Повтор: %s%s. Один экземпляр статуса, без отдельных стаков." % [REAPPLY_LABELS[clampi(reapply, 0, REAPPLY_LABELS.size() - 1)], " (предел %d)" % max_duration if reapply == Reapply.EXTEND else ""]]
	if max_stacks > 1:
		lines[1] = "До %d независимых доз; у каждой свой срок. На пределе обновляется ближайшая к истечению доза. Складывается только HP за ход; остальные свойства действуют один раз." % max_stacks
	if power_bonus != 0: lines.append("Сила наносящего урон приёма: %+d." % power_bonus)
	if outgoing_damage_percent != 100: lines.append("Исходящий прямой урон: %d%%." % outgoing_damage_percent)
	if incoming_damage_percent != 100: lines.append("Входящий урон: %d%%." % incoming_damage_percent)
	if remove_on_damage: lines.append("Снимается после получения ненулевого урона.")
	for key in stat_modifiers:
		lines.append("%s: %+d." % [STAT_LABELS.get(key, key), stat_modifiers[key]])
	if blocks_casting: lines.append("Запрещает приёмы с признаком «Требует произнесения».")
	if blocks_reactions: lines.append("Подавляет активные перехваты и ответы.")
	if blocks_actions: lines.append("Боец пропускает своё действие.")
	if interrupts_preparation: lines.append("Срывает уже объявленную подготовку при наложении.")
	if hard_control: lines.append("Повторный жёсткий контроль блокируется до следующего нормального действия.")
	if wakes_on_direct_damage: lines.append("Снимается прямым повреждением HP после поглощения.")
	if forced_behavior != 0: lines.append("Следующее действие выбирает общая тактика контроля.")
	if reaction_kind == Reaction.BARRIER: lines.append("Барьер: %d HP поглощения." % reaction_capacity)
	if reaction_kind in [Reaction.COVER, Reaction.COUNTER]:
		lines.append("Реакция: %d зар., дальность %d, цена %d MP сверх цены ответного приёма." % [reaction_capacity, reaction_range, reaction_mp_cost])
	if turn_end_hp_change != 0:
		lines.append("В конце собственного хода: %+d HP, включая последний ход. Сначала всё лечение (до максимума HP), затем весь периодический урон. Павших не воскрешает; урон может добить и не зависит от защиты/множителей урона." % turn_end_hp_change)
	if turn_end_damage_element > 0 and turn_end_damage_element < TICK_ELEMENT_LABELS.size():
		lines.append("Урон тика: %s. Сопротивление урону применяется один раз." % TICK_ELEMENT_LABELS[turn_end_damage_element])
	if status_id in ["wet", "frozen", "burning", "guard", "overheated"]:
		lines.append("Особая стихийная реакция этого ID сохраняется в боевых правилах. Новый ID использует только явно настроенное поведение.")
	return "\n".join(lines)


func _valid_id(value: String) -> bool:
	var clean := value.strip_edges()
	if clean.is_empty():
		return false
	var expression := RegEx.new()
	return expression.compile("^[a-z0-9][a-z0-9_-]*$") == OK and expression.search(clean) != null
