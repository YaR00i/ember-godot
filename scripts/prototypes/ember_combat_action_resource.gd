@tool
class_name EmberCombatActionResource
extends Resource
## Canonical authored combat command. It describes numbers and selects one of
## the resolver's supported effects; reaction formulas remain in one pure owner.

enum Element { PHYSICAL, WATER, COLD, LIGHTNING, FIRE, AIR, SUPPORT, DUO, EARTH }
enum Target { ENEMY, ALLY, SELF, UNIT, CELL }
enum Effect { DAMAGE, DOUSE, CHILL, SPARK, KINDLE, GUST, GUARD, DEFEND, DUO_PULSE, LIFT_THROW, STEAM_BREACH, EFFECT_CHAIN, FREEZE_SURFACE }
enum Scaling { NONE, STRENGTH, MAGIC }
enum AttackChannel { LEGACY, PHYSICAL, MAGICAL, NO_DIRECT_DAMAGE }
enum DamageKind { UNSPECIFIED, SLASH, PIERCE, BLUNT }
enum MenuGroup { BASIC, SKILL, MAGIC }
enum AreaShape { LEGACY, POINT, LINE, RADIUS }
enum AreaAnchor { AIM, TARGET, ACTOR }
enum AreaWalls { STOP, AROUND, THROUGH, BREAK }
enum AreaTeams { ALL, ENEMIES, ALLIES }
enum Presentation { AUTO, MELEE, SHOT, WATER, FIRE, FROST, LIGHTNING, HEAL, GUARD, UTILITY }
const PRESENTATION_IDS := ["auto", "melee", "shot", "water", "fire", "frost", "lightning", "heal", "guard", "utility"]

const ELEMENT_IDS := ["physical", "water", "cold", "lightning", "fire", "air", "support", "duo", "earth"]
const TARGET_IDS := ["enemy", "ally", "self", "unit", "cell"]
const EFFECT_IDS := ["damage", "douse", "chill", "spark", "kindle", "gust", "guard", "defend", "duo_pulse", "lift_throw", "steam_breach", "effect_chain", "freeze_surface"]
const ELEMENT_LABELS := ["Без стихии", "Вода", "Холод", "Молния", "Огонь", "Воздух", "Поддержка", "Парное", "Земля"]
const TARGET_LABELS := ["Враг", "Союзник", "На себя", "Любой боец", "Клетка"]
const EFFECT_LABELS := ["Урон", "Обливание", "Холод", "Искра", "Уголёк", "Порыв", "Прикрытие", "Защита", "Грозовая связка", "Подъём и бросок", "Паровой пробой", "Цепочка эффектов", "Заморозить поверхность"]
const SCALING_IDS := ["none", "strength", "magic"]
const SCALING_LABELS := ["Без характеристики", "Сила", "Магия"]
const MENU_GROUP_IDS := ["basic", "skill", "magic"]
const MENU_GROUP_LABELS := ["Основное", "Умение", "Магия"]
const Conditions = preload("res://scripts/prototypes/ember_combat_action_conditions.gd")
const EffectRules = preload("res://scripts/prototypes/ember_combat_effect_rules.gd")

@export_group("Действие")
@export var action_id := ""
@export var display_name := "Новое действие"
@export_multiline var hint := ""
@export_multiline var requirements_text := ""
@export_enum("Основное", "Умение", "Магия") var menu_group: int = MenuGroup.BASIC

@export_group("Правила")
@export_enum("Без стихии", "Вода", "Холод", "Молния", "Огонь", "Воздух", "Поддержка", "Парное", "Земля") var element: int = Element.PHYSICAL
## Impact is independent of the damage element. Empty means no elemental impact.
@export_flags("По базовому действию", "Намокание", "Тушение", "Охлаждение", "Проводимость", "Нагрев", "Воспламенение") var elemental_impacts := 1
@export_enum("Враг", "Союзник", "На себя", "Любой боец", "Клетка") var target: int = Target.ENEMY
@export_enum("Урон", "Обливание", "Холод", "Искра", "Уголёк", "Порыв", "Прикрытие", "Защита", "Грозовая связка", "Подъём и бросок", "Паровой пробой", "Цепочка эффектов", "Заморозить поверхность") var effect: int = Effect.DAMAGE
@export_range(0, 999, 1) var power := 0
@export_range(0, 999, 1) var mp_cost := 0
@export_range(-50, 50, 1) var accuracy_modifier := 0
@export_enum("Без характеристики", "Сила", "Магия") var scaling: int = Scaling.STRENGTH
## Legacy preserves the defense selected by the element in existing cards.
@export_enum("По прежнему правилу", "Физический", "Магический", "Без прямого урона") var attack_channel: int = AttackChannel.LEGACY
@export_enum("Не указан", "Режущий", "Колющий", "Дробящий") var damage_kind: int = DamageKind.UNSPECIFIED
@export var requires_casting := false
@export var requires_body_control := false
@export var berserk_attack := false
@export var confusion_attack := false
@export_range(1, 999, 1) var delay := 100
@export_range(0, 99, 1) var range_cells := 1
@export_range(0, 12, 1) var throw_range_cells := 0
@export_range(0, 3, 1) var max_lift_weight := 0
## Authored deterministic force. A push happens only when this value is greater
## than the target's push resistance.
@export_range(0, 3, 1) var force := 0

@export_group("Боевой показ")
@export_enum("Авто", "Удар", "Выстрел", "Вода", "Огонь", "Холод", "Молния", "Лечение", "Защита", "Предмет или механизм") var presentation: int = Presentation.AUTO

@export_group("Подготовка и зона")
@export_enum("По базовому действию", "Одна клетка", "Линия от исполнителя", "Радиус по клеткам") var area_shape: int = AreaShape.LEGACY
@export_enum("Фиксированная точка", "Следует за бойцом", "Вокруг исполнителя") var area_anchor: int = AreaAnchor.AIM
@export_range(1, 12, 1) var area_size := 3
@export_enum("Стоп у стены", "Обход по клеткам", "Сквозь стену", "Пробой и остановка") var area_walls: int = AreaWalls.STOP
@export var aim_needs_sight := true
@export_enum("Все в зоне", "Только враги", "Только союзники") var area_teams: int = AreaTeams.ALL
@export_range(0, 999, 1) var windup := 0

@export_group("Проверяемые условия")
@export var actor_required_status_ids := PackedStringArray()
@export var actor_forbidden_status_ids := PackedStringArray()
@export var target_required_status_ids := PackedStringArray()
@export var target_forbidden_status_ids := PackedStringArray()
## Owned embedded rows: subject, stat, comparison, unit and integer value.
@export var value_conditions: Array[Dictionary] = []
## Owned equipment rows: subject, slot (empty means any for item), mode, item_id.
@export var equipment_conditions: Array[Dictionary] = []
## Flat groups joined by AND; each group combines existing atomic predicates by all/any.
@export var condition_groups: Array[Dictionary] = []

@export_group("Библиотека эффектов")
## Ordered reusable steps. Existing actions retain their stable resolver preset;
## new authored actions can use EFFECT_CHAIN or append shared steps to a preset.
@export var effect_steps: Array[Resource] = []

@export_group("Парная техника")
## The active unit is the initiator. The authored fixed partner joins
## automatically, pays their own MP and receives their own timeline delay.
@export var partner_unit_id := ""
## Height-aware grid distance from the initiator after their staged movement.
@export_range(0, 12, 1) var partner_range_cells := 0
@export_range(0, 999, 1) var partner_mp_cost := 0
@export_range(0, 999, 1) var partner_delay := 0

@export_group("Вид")
@export var ui_color := Color("d8dee9")
@export var icon: Texture2D


func element_id() -> String:
	return str(ELEMENT_IDS[clampi(element, 0, ELEMENT_IDS.size() - 1)])


func target_id() -> String:
	return str(TARGET_IDS[clampi(target, 0, TARGET_IDS.size() - 1)])


func effect_id() -> String:
	return str(EFFECT_IDS[clampi(effect, 0, EFFECT_IDS.size() - 1)])


func element_label() -> String:
	return str(ELEMENT_LABELS[clampi(element, 0, ELEMENT_LABELS.size() - 1)])


func target_label() -> String:
	return str(TARGET_LABELS[clampi(target, 0, TARGET_LABELS.size() - 1)])


func effect_label() -> String:
	return str(EFFECT_LABELS[clampi(effect, 0, EFFECT_LABELS.size() - 1)])


func scaling_id() -> String:
	return str(SCALING_IDS[clampi(scaling, 0, SCALING_IDS.size() - 1)])


func scaling_label() -> String:
	return str(SCALING_LABELS[clampi(scaling, 0, SCALING_LABELS.size() - 1)])


func menu_group_id() -> String:
	return str(MENU_GROUP_IDS[clampi(menu_group, 0, MENU_GROUP_IDS.size() - 1)])


func menu_group_label() -> String:
	return str(MENU_GROUP_LABELS[clampi(menu_group, 0, MENU_GROUP_LABELS.size() - 1)])


func to_definition() -> Dictionary:
	var step_definitions: Array[Dictionary] = []
	for step in effect_steps:
		if step != null:
			step_definitions.append(step.call("to_definition") as Dictionary)
	var definition := {
		"id": action_id.strip_edges(),
		"name": display_name.strip_edges(),
		"element": element_id(),
		"elementalImpacts": elemental_impacts,
		"presentation": PRESENTATION_IDS[clampi(presentation, 0, Presentation.UTILITY)],
		"target": target_id(),
		"effect": effect_id(),
		"power": power,
		"mpCost": mp_cost,
		"accuracyModifier": accuracy_modifier,
		"scaling": scaling_id(),
		"attackChannel": ["legacy", "physical", "magical", "none"][clampi(attack_channel, 0, AttackChannel.NO_DIRECT_DAMAGE)],
		"damageKind": ["", "slash", "pierce", "blunt"][clampi(damage_kind, 0, DamageKind.BLUNT)],
		"requiresCasting": requires_casting,
		"requiresBodyControl": requires_body_control,
		"berserkAttack": berserk_attack,
		"confusionAttack": confusion_attack,
		"delay": delay,
		"range": range_cells,
		"throwRange": throw_range_cells,
		"maxLiftWeight": max_lift_weight,
		"hint": hint.strip_edges(),
		"requirements": requirements_text.strip_edges(),
		"applicationConditions": application_conditions(),
		"menuGroup": menu_group_id(),
		"menuGroupLabel": menu_group_label(),
		"force": force,
		"effects": step_definitions,
		"areaShape": ["legacy", "point", "line", "radius"][clampi(area_shape, 0, AreaShape.RADIUS)],
		"areaAnchor": ["aim", "target", "actor"][clampi(area_anchor, 0, AreaAnchor.ACTOR)],
		"areaSize": area_size,
		"areaWalls": ["stop", "around", "through", "break"][clampi(area_walls, 0, AreaWalls.BREAK)],
		"aimNeedsSight": area_shape == AreaShape.LEGACY or aim_needs_sight,
		"areaTeams": ["all", "enemies", "allies"][clampi(area_teams, 0, AreaTeams.ALLIES)],
		"windup": windup,
		"partnerId": partner_unit_id.strip_edges(),
		"partnerRange": partner_range_cells,
		"partnerMpCost": partner_mp_cost,
		"partnerDelay": partner_delay,
		"uiColor": ui_color,
		"icon": icon,
		"iconPath": icon.resource_path if icon != null else "",
	}
	if effect == Effect.FREEZE_SURFACE:
		definition["surfaceTag"] = "wet"
	return definition


func application_conditions() -> Dictionary:
	var result := {}
	for key in Conditions.FIELDS: result[key] = get(key).duplicate() if key in Conditions.STATUS_FIELDS else get(key).duplicate(true)
	return result


func validation_errors() -> Array[String]:
	var errors: Array[String] = []
	if berserk_attack and (target != Target.ENEMY or power <= 0 or windup > 0 or not partner_unit_id.is_empty()):
		errors.append("Берсерк выбирает только самостоятельные атакующие действия без подготовки.")
	if confusion_attack and (not berserk_attack or menu_group != MenuGroup.BASIC or mp_cost != 0 or area_shape != AreaShape.LEGACY):
		errors.append("Замешательство использует только одиночную бесплатную базовую атаку.")
	errors.append_array(Conditions.validation_errors(application_conditions(), target_id()))
	if not _valid_id(action_id):
		errors.append("ID действия: используйте a-z, 0-9, _ или -.")
	if display_name.strip_edges().is_empty():
		errors.append("Укажите понятное название действия.")
	if hint.strip_edges().is_empty():
		errors.append("Добавьте короткое описание для боевого интерфейса.")
	if requirements_text.strip_edges().is_empty():
		errors.append("Опишите условия применения для боевого интерфейса.")
	if delay <= 0:
		errors.append("Задержка должна быть больше нуля.")
	if mp_cost < 0:
		errors.append("Стоимость MP не может быть отрицательной.")
	if attack_channel < AttackChannel.LEGACY or attack_channel > AttackChannel.NO_DIRECT_DAMAGE:
		errors.append("Выберите поддерживаемый характер атаки.")
	if power > 0 and attack_channel == AttackChannel.NO_DIRECT_DAMAGE:
		errors.append("Приём с прямым уроном требует физического или магического характера атаки.")
	if damage_kind < DamageKind.UNSPECIFIED or damage_kind > DamageKind.BLUNT:
		errors.append("Выберите поддерживаемый вид удара.")
	if power > 0 and scaling == Scaling.NONE:
		errors.append("Действию с уроном нужна характеристика Сила или Магия.")
	if power == 0 and scaling != Scaling.NONE:
		errors.append("Действию без урона не нужна атакующая характеристика.")
	if target == Target.SELF and range_cells != 0:
		errors.append("Для действия на себя дальность должна быть 0.")
	var expected_element: int = int({
		Effect.DOUSE: Element.WATER,
		Effect.CHILL: Element.COLD,
		Effect.FREEZE_SURFACE: Element.COLD,
		Effect.SPARK: Element.LIGHTNING,
		Effect.KINDLE: Element.FIRE,
		Effect.GUST: Element.AIR,
		Effect.GUARD: Element.SUPPORT,
		Effect.DEFEND: Element.SUPPORT,
	}.get(effect, -1))
	if expected_element >= 0 and element != expected_element:
		errors.append("Стихия не соответствует выбранному эффекту.")
	if effect == Effect.DUO_PULSE and element not in [Element.DUO, Element.LIGHTNING]:
		errors.append("Грозовая связка наносит урон молнией.")
	if effect == Effect.STEAM_BREACH and element not in [Element.DUO, Element.PHYSICAL]:
		errors.append("Паровой пробой наносит урон ударом без стихии.")
	var preset := EffectRules.Impact.PRESET
	if elemental_impacts < 0 or elemental_impacts > EffectRules.ALL_IMPACTS or ((elemental_impacts & preset) != 0 and elemental_impacts != preset):
		errors.append("Выбери свойства воздействия вручную или оставь базовый вариант.")
	var impacts := EffectRules.impacts({"elementalImpacts": elemental_impacts, "effect": effect_id()})
	if (impacts & EffectRules.Impact.CONDUCT) and power == 0:
		errors.append("Для проводимости нужна сила прямого урона.")
	var custom_area := area_shape != AreaShape.LEGACY
	if area_shape < 0 or area_shape > AreaShape.RADIUS or area_anchor < 0 or area_anchor > AreaAnchor.ACTOR \
		or area_walls < 0 or area_walls > AreaWalls.BREAK or area_teams < 0 or area_teams > AreaTeams.ALLIES:
		errors.append("Выберите допустимые форму, привязку, правило стен и стороны зоны.")
	var ground_spark := (impacts & EffectRules.Impact.CONDUCT) != 0 and target == Target.CELL and not custom_area
	var expected_target: int = int({
		Effect.GUARD: Target.ALLY,
		Effect.DEFEND: Target.SELF,
		Effect.LIFT_THROW: Target.UNIT,
		Effect.FREEZE_SURFACE: Target.CELL,
	}.get(effect, -1 if ground_spark or effect == Effect.EFFECT_CHAIN or (effect == Effect.DAMAGE and (custom_area or impacts != 0)) else Target.ENEMY))
	if expected_target >= 0 and target != expected_target:
		errors.append("Тип цели не соответствует выбранному эффекту.")
	if effect == Effect.LIFT_THROW:
		if throw_range_cells <= 0:
			errors.append("Для броска задайте дальность больше нуля.")
		if max_lift_weight <= 0:
			errors.append("Для броска задайте допустимый вес цели.")
	elif throw_range_cells != 0 or max_lift_weight != 0:
		errors.append("Дальность броска и вес используются только эффектом Подъём и бросок.")
	if effect not in [Effect.GUST, Effect.KINDLE, Effect.STEAM_BREACH] and force != 0:
		errors.append("Сила отбрасывания используется только Порывом, Угольком и Паровым пробоем.")
	if effect == Effect.EFFECT_CHAIN and effect_steps.is_empty() and impacts == 0:
		errors.append("Для цепочки добавьте хотя бы один эффект из библиотеки.")
	if windup < 0 or windup > 999:
		errors.append("Подготовка должна быть от 0 до 999.")
	if custom_area:
		if not effect in [Effect.DAMAGE, Effect.EFFECT_CHAIN]:
			errors.append("Настраиваемая зона работает с прямым уроном и цепочкой эффектов.")
		if area_size < 1 or area_size > 12:
			errors.append("Размер зоны должен быть от 1 до 12 клеток.")
		if area_anchor == AreaAnchor.TARGET and target in [Target.CELL, Target.SELF]:
			errors.append("Следящему приёму нужна цель-боец. Для клетки выберите точку прицеливания, для себя — исполнителя.")
		if area_shape == AreaShape.LINE and (target == Target.SELF or area_anchor == AreaAnchor.ACTOR):
			errors.append("Линия начинается у исполнителя. Выберите клетку или бойца, чтобы задать направление.")
		if area_anchor == AreaAnchor.ACTOR and target != Target.SELF:
			errors.append("Для зоны вокруг исполнителя выберите тип цели «На себя».")
	var seen_steps := {}
	for step in effect_steps:
		if step == null:
			errors.append("В цепочке есть пустая ссылка на эффект.")
			continue
		for step_error in step.call("validation_errors"):
			errors.append("Эффект %s: %s" % [str(step.get("display_name")), step_error])
		var step_id := str(step.get("effect_id"))
		if custom_area and not step.call("operation_id") in ["apply_status", "remove_status", "restore_hp", "push", "cell_patch"]:
			errors.append("Эффект %s требует собственной цели и не применяется по настраиваемой зоне." % str(step.get("display_name")))
		if seen_steps.has(step_id):
			errors.append("Эффект %s добавлен в действие дважды." % step_id)
		seen_steps[step_id] = true
	if effect == Effect.FREEZE_SURFACE and power != 0:
		errors.append("Заморозка поверхности не наносит прямой урон.")
	if target == Target.CELL and not ground_spark and effect != Effect.FREEZE_SURFACE:
		if effect_steps.is_empty() and not custom_area and impacts == 0:
			errors.append("Действию по клетке нужен эффект из библиотеки.")
		if power != 0 and not custom_area:
			errors.append("Прямой урон по клетке пока не поддерживается; используйте шаг эффекта.")
	if custom_area and power == 0 and effect_steps.is_empty() and area_walls != AreaWalls.BREAK and impacts == 0:
		errors.append("У зоны должно быть действие: урон, шаг из библиотеки или пробой стены.")
	var is_duo := effect in [Effect.DUO_PULSE, Effect.STEAM_BREACH]
	if is_duo:
		if not _valid_id(partner_unit_id):
			errors.append("Для парной техники укажите стабильный ID другого героя.")
		if partner_range_cells <= 0:
			errors.append("Для парной техники задайте радиус партнёра больше нуля.")
		if partner_mp_cost <= 0:
			errors.append("Парная техника должна расходовать MP партнёра.")
		if partner_delay <= 0:
			errors.append("Парная техника должна задерживать партнёра в очереди.")
	elif (
		not partner_unit_id.is_empty()
		or partner_range_cells != 0
		or partner_mp_cost != 0
		or partner_delay != 0
	):
		errors.append("Партнёр, радиус и его стоимость используются только парной техникой.")
	return errors


func content_signature() -> String:
	var step_signatures := PackedStringArray()
	for step in effect_steps:
		step_signatures.append(str(step.call("content_signature")) if step != null else "null")
	var signature := "|".join([
		action_id, display_name, hint, requirements_text, menu_group_id(),
		element_id(), target_id(), effect_id(), str(elemental_impacts), str(presentation),
		str(power), str(mp_cost), str(accuracy_modifier), scaling_id(),
		str(attack_channel), str(damage_kind), str(requires_casting),
		str(delay), str(range_cells), str(throw_range_cells),
		str(max_lift_weight), str(force), partner_unit_id, str(partner_range_cells),
		str(partner_mp_cost), str(partner_delay), ui_color.to_html(true),
		icon.resource_path if icon != null else "", "||".join(step_signatures),
		str(application_conditions()),
		str([area_shape, area_anchor, area_size, area_walls, aim_needs_sight, area_teams, windup]),
	])
	if requires_body_control: signature += "|body_control"
	if berserk_attack or confusion_attack: signature += "|forced:" + str([berserk_attack, confusion_attack])
	return signature


func behavior_summary() -> String:
	var lines: Array[String] = ["%s · %s · %s. Стоимость %d MP, задержка %d, дальность %d." % [menu_group_label(), element_label(), target_label(), mp_cost, delay, range_cells],
		"Базовое действие: %s." % effect_label()]
	var impacts := PackedStringArray()
	var labels := ["По базовому действию", "Намокание", "Тушение", "Охлаждение", "Проводимость", "Нагрев", "Воспламенение"]
	for index in labels.size():
		if elemental_impacts & (1 << index):
			impacts.append(labels[index])
	lines.append("Стихийное воздействие: %s." % (", ".join(impacts) if not impacts.is_empty() else "нет"))
	if power > 0:
		var defense_labels := ["по стихии (прежнее правило)", "физическая", "магическая", "не применяется"]
		lines.append("Сила %d. Характеристика: %s. Защита цели: %s." % [power, scaling_label(), defense_labels[clampi(attack_channel, 0, AttackChannel.NO_DIRECT_DAMAGE)]])
	if requires_casting:
		lines.append("Требует произнесения. Некоторые состояния запрещают этот приём.")
	if requires_body_control:
		lines.append("Требует контроля тела.")
	if windup > 0:
		lines.append("Время подготовки %d · восстановление %d." % [windup, delay])
	if area_shape != AreaShape.LEGACY:
		lines.append("Форма и преграды определяют клетки, куда дойдёт эффект.")
	if effect == Effect.LIFT_THROW: lines.append("Бросок: дальность %d, допустимый вес %d." % [throw_range_cells, max_lift_weight])
	if effect in [Effect.DUO_PULSE, Effect.STEAM_BREACH]: lines.append("Партнёр %s: радиус %d, %d MP, задержка %d." % [partner_unit_id, partner_range_cells, partner_mp_cost, partner_delay])
	lines.append("Общих шагов: %d. Выполняются по порядку после базового действия; настройки шагов принадлежат библиотеке эффектов." % effect_steps.size())
	lines.append("Текст условий — подсказка игроку. Доступность проверяют цель, дальность, MP и правила выбранного действия.")
	var conditions_text := Conditions.summary(application_conditions())
	lines.append("Проверяемые условия: обязательные правила и все группы.\n" + conditions_text if not conditions_text.is_empty() else "Дополнительных условий применения нет.")
	return "\n".join(lines)


func _valid_id(value: String) -> bool:
	var clean := value.strip_edges()
	if clean.is_empty():
		return false
	var expression := RegEx.new()
	return expression.compile("^[a-z0-9][a-z0-9_-]*$") == OK and expression.search(clean) != null
