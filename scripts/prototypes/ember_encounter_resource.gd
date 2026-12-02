@tool
class_name EmberEncounterResource
extends Resource
## Authored battle entry point. It references the existing Battlefield Resource
## and current prototype roster instead of owning another combat/runtime schema.

const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const UnitCatalog := preload("res://scripts/prototypes/ember_combat_unit_catalog.gd")
const PartyState := preload("res://scripts/ember_party_state.gd")

enum VictoryRule { ALL_ENEMIES_DEFEATED }
enum DefeatRule { ALL_HEROES_DEFEATED }

@export_group("Встреча")
@export var encounter_id := ""
@export var display_name := "Новая встреча"
@export_multiline var description := ""
@export_multiline var intro_text := ""

@export_group("Поле")
@export var battlefield: EmberBattlefieldResource
@export var arena_scene: PackedScene

@export_group("Участники прототипа")
@export var party_unit_ids: PackedStringArray = PackedStringArray(["mira", "orik", "sena", "protagonist"])
@export var enemy_unit_ids: PackedStringArray = PackedStringArray(["wisp", "raider", "warden"])
## Zero-based positions in the enemy list. These members enter with combat only.
@export var field_reinforcement_indices := PackedInt32Array()
@export_group("Объявляемый рывок")
## Enemy template and physical strike used for an announced straight-line charge.
@export var charge_unit_id := ""
@export var charge_action: EmberCombatActionResource

@export_group("Перестройка проходов")
@export var passage_unit_id := ""
@export var passage_open_cell := Vector2i(-1, -1)
@export var passage_closed_cell := Vector2i(-1, -1)
@export var passage_action: EmberCombatActionResource
## Optional candidates for tactical selection; the field supplies their initial state.
@export var passage_candidates: Array[Vector2i] = []

@export_group("После боя")
@export var victory_rule := VictoryRule.ALL_ENEMIES_DEFEATED
@export var defeat_rule := DefeatRule.ALL_HEROES_DEFEATED
@export var victory_flag_id := ""
@export var defeat_flag_id := ""
@export var victory_action_script_id := ""
@export var defeat_action_script_id := ""
@export_range(0, 999999, 1) var victory_xp := 0
@export var repeatable := true


func validation_errors() -> Array[String]:
	var errors: Array[String] = []
	if not _valid_id(encounter_id):
		errors.append("ID встречи: используйте a-z, 0-9, _ или -.")
	if display_name.strip_edges().is_empty():
		errors.append("Укажите понятное название встречи.")
	if battlefield == null:
		errors.append("Выберите Battlefield Resource.")
	else:
		for field_error in battlefield.validation_errors():
			errors.append("Поле: %s" % field_error)
		if party_unit_ids.size() > battlefield.party_deployment_cells.size():
			errors.append("Для героев нужно %d точек расстановки, на поле есть %d." % [
			party_unit_ids.size(), battlefield.party_deployment_cells.size(),
		])
		if enemy_unit_ids.size() > battlefield.enemy_deployment_cells.size():
			errors.append("Для врагов нужно %d точек расстановки, на поле есть %d." % [
			enemy_unit_ids.size(), battlefield.enemy_deployment_cells.size(),
		])
	if arena_scene == null:
		errors.append("Выберите сцену арены для редактирования в 3D.")
	else:
		errors.append_array(arena_validation_errors(arena_scene))
	_validate_roster("Герои", party_unit_ids, "hero", errors)
	_validate_roster("Враги", enemy_unit_ids, "enemy", errors)
	var reinforcements := {}
	for index in field_reinforcement_indices:
		if index < 0 or index >= enemy_unit_ids.size() or reinforcements.has(index):
			errors.append("Подкрепление: укажите разные позиции из состава врагов.")
			break
		reinforcements[index] = true
	if not reinforcements.is_empty() and reinforcements.size() >= enemy_unit_ids.size():
		errors.append("Оставьте хотя бы одного противника на карте до начала боя.")
	if not charge_unit_id.is_empty() or charge_action != null:
		if charge_unit_id.is_empty() or charge_unit_id not in enemy_unit_ids:
			errors.append("Рывок: выберите шаблон врага из состава встречи.")
		if not supports_charge_action(charge_action):
			errors.append("Рывок: нужен физический удар по врагу с дальностью от двух клеток, без стоимости и дополнительных условий. Из эффектов поддерживается толчок.")
	if not passage_unit_id.is_empty() or passage_action != null \
		or passage_open_cell != Vector2i(-1, -1) or passage_closed_cell != Vector2i(-1, -1) or not passage_candidates.is_empty():
		errors.append_array(_passage_errors())
	for unit_id in party_unit_ids:
		if unit_id in enemy_unit_ids:
			errors.append("Боец %s назначен обеим сторонам." % unit_id)
	_validate_action("После победы", victory_action_script_id, errors)
	_validate_action("После поражения", defeat_action_script_id, errors)
	if victory_xp <= 0:
		errors.append("После победы: укажите положительный XP для всей активной партии.")
	if victory_rule != VictoryRule.ALL_ENEMIES_DEFEATED or defeat_rule != DefeatRule.ALL_HEROES_DEFEATED:
		errors.append("Выберите поддерживаемые условия: все враги побеждены / все герои побеждены.")
	return errors


static func arena_validation_errors(scene: PackedScene) -> Array[String]:
	# Read saved structure without running author scripts in the editor/checker.
	var errors: Array[String] = []
	if scene == null or not scene.can_instantiate():
		errors.append("Арена: выберите сохранённую сцену общего боевого поля.")
		return errors
	var structure := _arena_structure(scene.get_state())
	var script := structure.get("script") as Script
	var compatible := false
	while script != null:
		if script.resource_path == "res://scripts/prototypes/ember_combat_grid_3d_world.gd":
			compatible = true
			break
		script = script.get_base_script()
	if not compatible:
		errors.append("Арена: корень сцены должен использовать EmberCombatGrid3DWorld. Создайте наследованную сцену общего боевого поля.")
		return errors
	var required := {"CombatGridMap": "GridMap", "CombatActors3D": "Node3D", "CombatOverlays3D": "Node3D", "CombatPairContext3D": "Node3D", "CameraRig": "Node3D", "CameraRig/CombatCamera3D": "Camera3D"}
	for path in required:
		var type := str(structure.nodes.get(path, ""))
		if type.is_empty() or not ClassDB.is_parent_class(type, required[path]):
			errors.append("Арена: нужен узел %s типа %s." % [path, required[path]])
	return errors


static func _arena_structure(state: SceneState) -> Dictionary:
	if state == null or state.get_node_count() == 0: return {"nodes": {}}
	var base := state.get_base_scene_state()
	var result := _arena_structure(base)
	var root_instance := state.get_node_instance(0)
	if root_instance != null:
		var inherited := _arena_structure(root_instance.get_state())
		result.nodes.merge(inherited.nodes, true)
		if inherited.has("script"): result["script"] = inherited.script
	for index in state.get_node_count():
		var path := str(state.get_node_path(index)).trim_prefix("./")
		var type := str(state.get_node_type(index))
		if not type.is_empty(): result.nodes[path] = type
		if index == 0:
			for property in state.get_node_property_count(index):
				if state.get_node_property_name(index, property) == &"script":
					result["script"] = state.get_node_property_value(index, property)
	return result


func active_party_errors(active_ids: Array[String]) -> Array[String]:
	var errors: Array[String] = []
	if not PartyState.valid_active_hero_ids(active_ids):
		errors.append("Активная группа должна содержать от 1 до 4 разных героев каталога.")
		return errors
	for hero_id in active_ids:
		if hero_id not in party_unit_ids:
			errors.append("Встреча не поддерживает активного героя: %s." % hero_id)
	if battlefield == null or active_ids.size() > battlefield.party_deployment_cells.size():
		errors.append("На поле недостаточно клеток для активной группы (%d)." % active_ids.size())
	return errors


func initial_state(party_snapshot: Dictionary = {}, rng_seed: int = 0, active_ids: Array[String] = []) -> Dictionary:
	if battlefield == null:
		return {}
	if not active_ids.is_empty() and not active_party_errors(active_ids).is_empty():
		return {}
	var roster := PackedStringArray()
	for hero_id in party_unit_ids:
		if active_ids.is_empty() or hero_id in active_ids:
			roster.append(hero_id)
	var active_seed := rng_seed
	if active_seed == 0:
		active_seed = int(Time.get_ticks_usec()) ^ encounter_id.hash()
	var state := Combat.initial_state(active_seed, party_unit_ids + enemy_unit_ids)
	var source_units: Dictionary = state.get("units", {})
	var units := {}
	for index in roster.size():
		var unit_id := str(roster[index])
		if not source_units.has(unit_id) or index >= battlefield.party_deployment_cells.size():
			continue
		var unit: Dictionary = (source_units[unit_id] as Dictionary).duplicate(true)
		unit["cell"] = battlefield.party_deployment_cells[index]
		units[unit_id] = unit
	var enemies := enemy_instances()
	for index in enemies.size():
		var entry: Dictionary = enemies[index]
		var template_id: String = entry.templateId
		if not source_units.has(template_id) or index >= battlefield.enemy_deployment_cells.size(): continue
		var unit: Dictionary = source_units[template_id].duplicate(true)
		unit["id"] = entry.id
		if entry.id != template_id: unit["templateId"] = template_id
		if enemy_unit_ids.count(template_id) > 1: unit["name"] = "№%d · %s" % [entry.ordinal, str(unit.get("name", template_id))]
		unit["cell"] = battlefield.enemy_deployment_cells[index]
		units[entry.id] = unit
	if charge_action != null and charge_unit_id in enemy_unit_ids:
		state["chargeRule"] = {"templateId": charge_unit_id, "action": charge_action.to_definition()}
	if passage_action != null and passage_unit_id in enemy_unit_ids:
		var passage := passage_action.to_definition()
		var effects := {}
		for step: Dictionary in passage.effects:
			effects[step.blockMode] = step
		state["passageRule"] = {
			"templateId": passage_unit_id, "closeCell": passage_open_cell, "openCell": passage_closed_cell,
			"candidates": passage_candidates.duplicate(),
			"name": passage.name, "delay": passage.delay, "range": passage.range,
			"closeEffect": effects.get("block", {}), "openEffect": effects.get("open", {}),
		}
	state["encounterId"] = encounter_id
	state["encounterName"] = display_name
	state["units"] = units
	state["grid"] = battlefield.to_grid_dictionary()
	state["log"] = [intro_text if not intro_text.strip_edges().is_empty() else display_name]
	if not party_snapshot.is_empty():
		state = PartyState.apply_to_combat_state(
			state,
			party_snapshot,
			EmberInteractionContent.item_definitions(),
		)
	return state


func enemy_instances() -> Array[Dictionary]:
	# The saved ordered template list remains the only authoring owner. Runtime IDs
	# are local to this encounter and reserve every authored participant ID, so an
	# actual template named like a generated instance can never be overwritten.
	var reserved := {}
	for id in party_unit_ids + enemy_unit_ids: reserved[str(id)] = true
	var counts := {}
	var result: Array[Dictionary] = []
	for raw_id in enemy_unit_ids:
		var template_id := str(raw_id)
		var ordinal := int(counts.get(template_id, 0)) + 1
		counts[template_id] = ordinal
		var id := template_id
		if ordinal > 1:
			var suffix := ordinal
			id = "%s__instance_%d" % [template_id, suffix]
			while reserved.has(id):
				suffix += 1
				id = "%s__instance_%d" % [template_id, suffix]
		reserved[id] = true
		result.append({"id": id, "templateId": template_id, "ordinal": ordinal})
	return result


func field_member_indices() -> Array[int]:
	var result: Array[int] = []
	for index in enemy_unit_ids.size():
		if index not in field_reinforcement_indices:
			result.append(index)
	return result


func action_for_outcome(outcome: String) -> String:
	return victory_action_script_id if outcome == "victory" else defeat_action_script_id


func flag_for_outcome(outcome: String) -> String:
	return victory_flag_id if outcome == "victory" else defeat_flag_id


func can_start(progress: EmberExploreState) -> bool:
	return (
		repeatable
		or progress == null
		or victory_flag_id.strip_edges().is_empty()
		or not bool(progress.flags.get(victory_flag_id, false))
	)


static func supports_charge_action(action: EmberCombatActionResource) -> bool:
	if (
		action == null or action.range_cells < 2 or action.power <= 0
		or action.element != EmberCombatActionResource.Element.PHYSICAL
		or action.effect != EmberCombatActionResource.Effect.DAMAGE
		or action.target != EmberCombatActionResource.Target.ENEMY or action.mp_cost != 0
		or preload("res://scripts/prototypes/ember_combat_action_conditions.gd").has_conditions(action.application_conditions())
	):
		return false
	for step: Resource in action.effect_steps:
		if not step is EmberCombatEffectResource or step.operation != EmberCombatEffectResource.Operation.PUSH:
			return false
	return action.validation_errors().is_empty()


static func supports_passage_action(action: EmberCombatActionResource) -> bool:
	if (
		action == null or action.target != EmberCombatActionResource.Target.CELL
		or action.effect != EmberCombatActionResource.Effect.EFFECT_CHAIN or action.mp_cost != 0
		or action.range_cells < 1 or not action.validation_errors().is_empty()
		or preload("res://scripts/prototypes/ember_combat_action_conditions.gd").has_conditions(action.application_conditions())
	):
		return false
	var modes: Array[int] = []
	for step: Resource in action.effect_steps:
		if step is EmberCombatEffectResource and step.operation == EmberCombatEffectResource.Operation.CELL_PATCH \
			and step.target_required_status_ids.is_empty() and step.target_forbidden_status_ids.is_empty() \
			and step.elevation_delta == 0:
			modes.append(step.block_mode)
	return action.effect_steps.size() == 2 and (
		EmberCombatEffectResource.BlockMode.OPEN in modes and EmberCombatEffectResource.BlockMode.BLOCK in modes
	)


func supports_passage_cell(cell: Vector2i, initially_closed: bool) -> bool:
	if battlefield == null or not battlefield.contains(cell):
		return false
	if initially_closed:
		return battlefield.cell_definition(cell).get("blocked", false) and (battlefield.focus_id.is_empty() or cell != battlefield.focus_cell)
	return (
		not battlefield.cell_definition(cell).get("blocked", true)
		and cell not in battlefield.party_deployment_cells and cell not in battlefield.enemy_deployment_cells
		and (battlefield.focus_id.is_empty() or cell != battlefield.focus_cell)
	)


func _passage_errors() -> Array[String]:
	var errors: Array[String] = []
	if passage_unit_id.is_empty() or passage_unit_id not in enemy_unit_ids or passage_unit_id == charge_unit_id:
		errors.append("Перестройка: выберите врага из состава встречи без назначенного рывка.")
	if battlefield != null:
		if passage_candidates.is_empty():
			if not supports_passage_cell(passage_open_cell, false) or not supports_passage_cell(passage_closed_cell, true):
				errors.append("Перестройка: задайте две разные клетки, открытую без бойца и уже закрытую.")
		else:
			var open_count := 0
			var closed_count := 0
			var seen := {}
			for cell: Vector2i in passage_candidates:
				if seen.has(cell):
					errors.append("Перестройка: клетка %s указана дважды." % EmberBattlefieldResource.cell_label(cell))
					continue
				seen[cell] = true
				if supports_passage_cell(cell, false):
					open_count += 1
				elif supports_passage_cell(cell, true):
					closed_count += 1
				else:
					errors.append("Перестройка: клетка %s недоступна для выбора." % EmberBattlefieldResource.cell_label(cell))
			if open_count == 0 or closed_count == 0:
				errors.append("Перестройка: отметьте хотя бы один открытый и один закрытый проход.")
	if not supports_passage_action(passage_action):
		errors.append("Перестройка: нужен приём по клеткам без стоимости и условий с двумя эффектами, закрыть и открыть.")
	return errors


func content_signature() -> String:
	return "|".join([
		encounter_id, display_name,
		battlefield.content_signature() if battlefield != null else "missing_field",
		",".join(party_unit_ids), ",".join(enemy_unit_ids), str(field_reinforcement_indices),
		_roster_signature(), charge_unit_id, charge_action.content_signature() if charge_action != null else "",
		passage_unit_id, str(passage_open_cell), str(passage_closed_cell), str(passage_candidates),
		passage_action.content_signature() if passage_action != null else "",
		victory_flag_id, defeat_flag_id,
		victory_action_script_id, defeat_action_script_id,
		str(victory_xp),
		str(victory_rule), str(defeat_rule), str(repeatable),
	])


func _validate_roster(
	title: String,
	ids: PackedStringArray,
	expected_team: String,
	errors: Array[String],
) -> void:
	if ids.is_empty():
		errors.append("%s: добавьте хотя бы одного участника." % title)
		return
	var seen := {}
	for raw_id in ids:
		var unit_id := str(raw_id).strip_edges()
		if seen.has(unit_id):
			if expected_team == "hero": errors.append("%s: %s указан дважды." % [title, unit_id])
			continue
		seen[unit_id] = true
		var unit := UnitCatalog.resource(unit_id)
		if unit == null:
			errors.append("%s: боец %s отсутствует в каталоге Resources." % [title, unit_id])
		elif unit.team_id() != expected_team:
			errors.append("%s: боец %s относится к другой стороне." % [title, unit_id])
		else:
			for unit_error in unit.validation_errors(Combat.action_ids()):
				errors.append("%s · %s: %s" % [title, unit_id, unit_error])


func behavior_summary() -> String:
	return "Героев: %d, врагов: %d. Поле: %s.\nПорядок участников задаёт порядок точек расстановки. Каждый повтор врага — отдельный участник с общим шаблоном. В игре участвует текущая активная группа из разрешённых героев.\nПобеда — все враги побеждены; поражение — все герои. XP: %d каждому активному герою при победе. Предметы идут из лута врагов и цепочки после боя.\n%s Поле владеет клетками/высотами, сцена арены — оформлением." % [party_unit_ids.size(), enemy_unit_ids.size(), battlefield.display_name if battlefield != null else "не выбрано", victory_xp, "Можно повторять." if repeatable else "Повтор блокируется установленным флагом победы; без указанного флага блокировки нет."]


func _validate_action(title: String, action_id: String, errors: Array[String]) -> void:
	var clean := action_id.strip_edges()
	if not clean.is_empty() and clean not in EmberInteractionContent.action_script_ids():
		errors.append("%s: цепочка %s не найдена." % [title, clean])


func _roster_signature() -> String:
	var signatures := PackedStringArray()
	for raw_id in party_unit_ids + enemy_unit_ids:
		var unit := UnitCatalog.resource(str(raw_id))
		signatures.append(unit.content_signature() if unit != null else "missing:%s" % raw_id)
	return "||".join(signatures)


func _valid_id(value: String) -> bool:
	var clean := value.strip_edges()
	if clean.is_empty():
		return false
	var expression := RegEx.new()
	return expression.compile("^[a-z0-9][a-z0-9_-]*$") == OK and expression.search(clean) != null
