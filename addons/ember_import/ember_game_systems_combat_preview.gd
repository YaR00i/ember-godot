@tool
extends PanelContainer
## A draft-only stage. UI never writes the draft or a combat save.

const Probe := preload("res://addons/ember_import/ember_game_systems_combat_probe.gd")
const Palette := preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")
const Terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")
const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const Damage := preload("res://scripts/prototypes/ember_combat_damage_rules.gd")
const ArenaPreview := preload("res://addons/ember_import/ember_game_systems_combat_3d_preview.gd")

var _session: RefCounted
var _draft: Resource
var _caster: Dictionary
var _targets: Array[Dictionary] = []
var _tiles: Dictionary[Vector2i, Button] = {}
var _board: GridContainer
var _legend: Label
var _arena: ArenaPreview
var _setup := {"aim": Probe.TARGET, "target": Probe.TARGET, "seed": 21,
	"wet": false, "wall": false, "conditions": true, "target_index": 0}
var _move_target: CheckButton
var _prepare_statuses: CheckButton
var _play: Button
var _before: Button
var _next: Button
var _reroll: Button
var _phase: Label
var _stats: Label
var _reason: Label
var _summary: Label
var _trial: Dictionary = {}
var _frame: Dictionary = {}
var _update_queued := false
var _generation := 0
var _uses_cells := false
var _playing := false


func setup(session: RefCounted) -> void:
	_session = session
	_draft = _session.get("draft")
	name = "DraftCombatPreview"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override("panel", Palette._box(Palette.SURFACE_LOW, Palette.BORDER, 8))
	_caster = EmberCombatUnitCatalog.definition("mira")
	for id in ["lake_forest_fox", "lake_armored_beetle"]:
		var entry := EmberCombatUnitCatalog.definition(id)
		if not entry.is_empty(): _targets.append(entry)
	var inset := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, 12)
	add_child(inset)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	inset.add_child(body)
	var heading := HBoxContainer.new()
	body.add_child(heading)
	var title := _label(heading, "Проба в бою", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var view := CheckButton.new()
	view.name = "CombatDraftToggle3D"
	view.text = "3D"
	view.tooltip_text = "Показать то же поле в 3D"
	view.toggled.connect(_show_3d)
	heading.add_child(view)
	_phase = _label(body, "", 15)
	_phase.name = "CombatDraftPhase"
	var board := GridContainer.new()
	_board = board
	board.columns = Probe.SIZE.x
	board.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(board)
	for y in Probe.SIZE.y:
		for x in Probe.SIZE.x:
			var cell := Vector2i(x, y)
			var tile := Button.new()
			tile.custom_minimum_size = Vector2(25, 30)
			tile.pressed.connect(_choose_cell.bind(cell))
			board.add_child(tile)
			_tiles[cell] = tile
	_legend = _label(body, "И — исполнитель · Ц — цель · + — прицел · ■ — стена", 13)
	_legend.modulate = Palette.MUTED
	var actions := HFlowContainer.new()
	body.add_child(actions)
	_before = _button(actions, "До", "CombatDraftBefore", _show_before)
	_play = _button(actions, "Проиграть", "CombatDraftPlay", _play_trial)
	_next = _button(actions, "Ход цели", "CombatDraftTargetTurn", _next_turn)
	_reroll = _button(actions, "Другой бросок", "CombatDraftNextRoll", func():
		_setup.seed += 1
		_refresh())
	_stats = _label(body, "", 15)
	_stats.name = "CombatDraftStats"
	_reason = _label(body, "", 14)
	_reason.modulate = Palette.AMBER
	_summary = _label(body, "", 13)
	_summary.modulate = Palette.MUTED
	var chooser := OptionButton.new()
	chooser.name = "CombatDraftTargetProfile"
	chooser.fit_to_longest_item = false
	chooser.tooltip_text = "Боец, чьи здоровье, защита и сопротивления используются в пробе"
	for entry in _targets: chooser.add_item(str(entry.name))
	chooser.item_selected.connect(func(index: int):
		_setup.target_index = index
		_refresh())
	body.add_child(chooser)
	var controls := HFlowContainer.new()
	body.add_child(controls)
	_toggle(controls, "Укрытие", "wall", "Разрушаемая преграда на клетке между бойцами")
	_toggle(controls, "Мокрая цель", "wet")
	_prepare_statuses = _toggle(controls, "Подготовить условия", "conditions", "Задаёт исходные статусы или состояние клетки для пробы")
	_move_target = CheckButton.new()
	_move_target.name = "CombatDraftMoveTarget"
	_move_target.text = "Переставить цель"
	_move_target.tooltip_text = "Следующий щелчок по полю переставит цель"
	controls.add_child(_move_target)
	_session.changed.connect(_queue_refresh)
	_refresh()


func _queue_refresh() -> void:
	if _update_queued: return
	_update_queued = true
	_refresh.call_deferred()


func _refresh() -> void:
	_update_queued = false
	_generation += 1
	_playing = false
	if not is_inside_tree() or _draft != _session.get("draft") or _caster.is_empty() or _targets.is_empty():
		return
	if _draft is EmberCombatEffectResource:
		var cells: bool = _draft.operation_id() in ["cell_patch", "move_actor", "activate_focus"]
		if cells and not _uses_cells: _setup.aim = Probe.EMPTY
		_uses_cells = cells
	_trial = Probe.run(_draft, _caster, _targets[int(_setup.target_index)], _setup)
	_prepare_statuses.visible = bool(_trial.has_setup)
	_reroll.visible = _draft is EmberCombatActionResource and _trial.frames.front().state.units.target.team == "enemy"
	_reason.text = str(_trial.reason)
	_reason.visible = not _reason.text.is_empty()
	_show_frame(_trial.frames.back())
	_before.disabled = _trial.frames.size() < 2
	_play.disabled = _before.disabled


func _choose_cell(cell: Vector2i) -> void:
	if _move_target.button_pressed or _trial.get("definition", {}).get("target") != "cell":
		if cell == Probe.CASTER or (_setup.wall and cell == Probe.WALL): return
		_setup.target = cell
		_move_target.button_pressed = false
	else:
		_setup.aim = cell
	_refresh()


func _show_3d(enabled: bool) -> void:
	if enabled and _arena == null:
		_arena = ArenaPreview.new()
		var body := _board.get_parent()
		body.add_child(_arena)
		body.move_child(_arena, _board.get_index())
		_arena.cell_chosen.connect(_choose_cell)
	_board.visible = not enabled
	_legend.text = "ПКМ — камера · колесо — масштаб" if enabled else "И — исполнитель · Ц — цель · + — прицел · ■ — стена"
	if _arena != null:
		_arena.visible = enabled
		if enabled: _arena.show_frame(_frame, false)


func _play_trial() -> void:
	_generation += 1
	var generation := _generation
	_playing = true
	for frame: Dictionary in _trial.frames:
		_show_frame(frame, frame != _trial.frames.front())
		if frame == _trial.frames.back(): break
		await get_tree().create_timer(0.45).timeout
		if not is_inside_tree() or generation != _generation: return
	_playing = false
	_update_turn_button()


func _show_before() -> void:
	_generation += 1
	_playing = false
	_show_frame(_trial.frames.front())


func _next_turn() -> void:
	_generation += 1
	var next := Probe.target_turn(_frame.state)
	if not next.is_empty(): _show_frame(next)


func _show_frame(frame: Dictionary, animate := false) -> void:
	_frame = frame
	if _arena != null and _arena.visible:
		_arena.show_frame(frame, animate)
	var state: Dictionary = frame.state
	var before: Dictionary = _trial.frames.front().state
	var result: Dictionary = frame.result
	var target: Dictionary = state.units.target
	var actor: Dictionary = state.units.caster
	_phase.text = str(frame.label)
	_phase.modulate = Palette.AMBER if frame.label == "Подготовка" else Color.WHITE
	for cell in _tiles:
		var tile := _tiles[cell]
		var ground := Terrain.cell_definition(state, cell)
		var initial := Terrain.cell_definition(before, cell)
		var fill := Palette.SURFACE
		if ground.blocked: fill = Color("514953")
		elif "wet" in ground.tags: fill = Color("315563")
		if cell in frame.zone: fill = Color("356f73")
		if ground != initial: fill = fill.lerp(Color("966432"), 0.55)
		var mark := "■" if ground.blocked else "·"
		var border := Palette.BORDER
		if cell == _setup.aim and _trial.definition.target == "cell":
			mark = "■" if ground.blocked else "+"
			border = Palette.AMBER
		if cell == actor.get("cell"): mark = "И"
		if cell == target.get("cell"):
			mark = "Ц" if int(target.hp) > 0 else "×"
			border = Color("df977d")
			if int(result.get("damage", {}).get("target", 0)) > 0:
				fill = fill.lerp(Color("ae593a"), 0.48)
			for id in ["frozen", "burning", "wet"]:
				if Status.has(target, id):
					border = Status.definition(id).color
					break
		tile.text = mark
		tile.tooltip_text = "Высота %d%s" % [ground.elevation, " · " + ", ".join(ground.tags) if not ground.tags.is_empty() else ""]
		for theme_state in ["normal", "hover", "pressed"]:
			tile.add_theme_stylebox_override(theme_state,
				Palette._box(fill if theme_state == "normal" else fill.lightened(0.18), border, 4))
	var before_target: Dictionary = before.units.target
	_stats.text = "%s · HP %d → %d / %d" % [target.name, before_target.hp, target.hp, target.maxHp]
	if before.units.caster.hp != actor.hp or _trial.definition.target == "self":
		_stats.text += "\nИсполнитель · HP %d → %d / %d" % [before.units.caster.hp, actor.hp, actor.maxHp]
	if int(_trial.definition.get("mpCost", 0)) > 0 or before.units.caster.mp != actor.mp:
		_stats.text += "\nИсполнитель · MP %d → %d" % [before.units.caster.mp, actor.mp]
	var target_status := _status_text(target)
	if not target_status.is_empty(): _stats.text += "\n" + target_status
	var actor_status := _status_text(actor)
	if not actor_status.is_empty(): _stats.text += "\nИсполнитель · " + actor_status
	_summary.text = _comparison(_trial.definition, before_target, result)
	_update_turn_button()


func _update_turn_button() -> void:
	var target: Dictionary = _frame.state.units.target
	_next.disabled = _playing or _frame.label in ["До применения", "Подготовка"] or int(target.hp) <= 0 or not target.has("cell")


func _comparison(action: Dictionary, target: Dictionary, result: Dictionary) -> String:
	var lines := PackedStringArray()
	if _draft is EmberCombatActionResource and int(action.get("power", 0)) > 0:
		var current_resist := "%s · сопротивление цели %d%%" % [
			_draft.element_label(), int(target.resistances.get(action.element, 0))]
		if target.team != "hero":
			current_resist += " · попадание %d%%" % Damage.hit_chance(_caster, target, action)
		lines.append(current_resist)
	if result.get("hostile", false) and not result.get("hit", true):
		lines.append("Промах в этом броске")
	var damage := int(result.get("damage", {}).get("target", 0))
	if damage > 0:
		lines.append("Урон цели · %d HP" % damage)
	var reaction := str(result.get("reaction", ""))
	if not reaction.is_empty(): lines.append(reaction)
	for note in result.get("notes", []):
		if lines.size() >= 5: break
		if str(note) not in lines: lines.append(str(note))
	return "\n".join(lines)


func _status_text(unit: Dictionary) -> String:
	var lines := PackedStringArray()
	for id in unit.statuses:
		lines.append("%s · %s" % [Status.display_name(id), Status.timer_text(unit.statuses[id])])
	return "  •  ".join(lines)


func _toggle(parent: Control, caption: String, key: String, tip := "") -> CheckButton:
	var toggle := CheckButton.new()
	toggle.name = "CombatDraft_" + key
	toggle.text = caption
	toggle.tooltip_text = tip
	toggle.button_pressed = bool(_setup[key])
	toggle.toggled.connect(func(value: bool):
		_setup[key] = value
		_refresh())
	parent.add_child(toggle)
	return toggle


func _button(parent: Control, caption: String, node_name: String, callback: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = caption
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _label(parent: Control, caption: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label
