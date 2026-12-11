class_name EmberInventoryUi
extends Control
## Keyboard inventory/equipment overlay. It owns presentation/selection only;
## EmberExploreState owns every item, slot mutation and save.

const MODE_BAG := "bag"
const MODE_EQUIPMENT := "equipment"
const PartyState := preload("res://scripts/ember_party_state.gd")
const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const Storybook := preload("res://scripts/ember_storybook_ui.gd")
const STORY_CATEGORIES := ["Всё", "Оружие", "Броня и обувь", "Аксессуары", "Расходники", "Прочее"]
const SATCHEL_ART := "res://assets/ui/satchel/"
signal script_requested(script_id: String)
signal drop_requested(item_id: String)

var progress_state: EmberExploreState
var _mode := MODE_BAG
var _bag_index := 0
var _slot_index := 0
var _hero_index := 0
var _roster_snapshot: Array[String] = []
var _strategy_index := 0
var _strategy_draft: Array[String] = []
var _strategy_signature := ""
var _feedback := ""
var _view: Dictionary = {}
var _item_definitions: Dictionary = {}
var _accessory_slot := ""
var _accessory_target: OptionButton
var _title: Label
var _stats: Label
var _equipment: Label
var _bag: Label
var _detail: Label
var _help: Label
var _hero_buttons: Array[Button] = []
var _strategy_rows: VBoxContainer
var _strategy_save: Button
var _item_use_button: Button
var _item_drop_button: Button
var _backdrop: ColorRect
var _columns: HBoxContainer
var _hero_row: HBoxContainer
var _legacy_actions: HBoxContainer
var _legacy_column: VBoxContainer
var _inventory_margin: MarginContainer
var _inventory_body: VBoxContainer
var _paper_cover: Panel
var _paper_scrim: ColorRect
var _storybook := false
var _paper: HBoxContainer
var _paper_right: VBoxContainer
var _paper_list: ItemList
var _paper_category: OptionButton
var _paper_sort: OptionButton
var _paper_slots: Array[Button] = []
var _paper_hero_name: Label
var _paper_hero_stats: Label
var _paper_portrait: TextureRect
var _paper_name: Label
var _paper_item_mount: Control
var _paper_icon: TextureRect
var _paper_illustrated_item := ""
var _paper_description: Label
var _paper_comparison_panel: PanelContainer
var _paper_comparison: Label
var _paper_feedback: Label
var _paper_action: Button
var _paper_drop: Button
var _paper_strategy: CheckButton
var _paper_close: Button
var _paper_list_signature: Array = []
var _legacy_hero_style: StyleBox
var _paper_pad_bindings := {}
var _satchel_theme: Theme


func _ready() -> void:
	_item_definitions = EmberInteractionContent.item_definitions()
	if progress_state == null:
		progress_state = get_node_or_null("/root/EmberExploreProgress") as EmberExploreState
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_panel()
	if progress_state and not progress_state.progress_changed.is_connected(_on_progress_changed):
		progress_state.progress_changed.connect(_on_progress_changed)
	visible = false


func _exit_tree() -> void:
	Storybook.release_modal_pad(_paper_pad_bindings)
	if progress_state and progress_state.progress_changed.is_connected(_on_progress_changed):
		progress_state.progress_changed.disconnect(_on_progress_changed)


func open() -> void:
	if progress_state == null:
		return
	var active_index := progress_state.active_hero_ids.find(progress_state.exploration_leader_id)
	_hero_index = active_index if active_index >= 0 else 0
	_mode = MODE_BAG
	_bag_index = 0
	_slot_index = 0
	_strategy_index = 0
	_strategy_draft = PartyState.active_strategy(progress_state.combat_strategy_snapshot(), progress_state.active_hero_ids)
	_feedback = ""
	visible = true
	_refresh()
	if _storybook:
		_paper_pad_bindings = Storybook.bind_modal_pad()
		_paper_list.grab_focus()


func close() -> void:
	Storybook.release_modal_pad(_paper_pad_bindings)
	visible = false
	_feedback = ""


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


func is_open() -> bool:
	return visible


func blocks_movement() -> bool:
	return is_open()


func confirm() -> void:
	if not is_open() or progress_state == null:
		return
	var result: Dictionary
	if _mode == MODE_EQUIPMENT:
		result = progress_state.unequip_slot_for_member(_hero_id(), EmberEquipment.SLOTS[_slot_index])
	else:
		var rows := _bag_rows()
		if rows.is_empty():
			_feedback = "Сумка пуста"
			_refresh()
			return
		var row: Dictionary = rows[_bag_index]
		var definition: Dictionary = _item_definitions.get(str(row.itemId),{})
		if not definition.get("openContents",{}).is_empty():
			var opened := progress_state.open_container(str(row.itemId))
			if opened.ok:
				var received: Array[String] = []
				for id in opened.contents: received.append("%s ×%d" % [str(_item_definitions.get(id,{}).get("nameRu",id)),int(opened.contents[id])])
				_feedback = "Получено: "+", ".join(received)
			else:
				_feedback = "Для содержимого нет места — предмет сохранён." if opened.reason == "stack_full" else "Не удалось открыть. Предмет остался в сумке."
			_refresh()
			return
		if not str(definition.get("useScriptId","")).is_empty():
			script_requested.emit(str(definition.useScriptId))
			return
		if bool(row.get("canUse", false)):
			result = progress_state.use_item_on_member(_hero_id(), str(row.get("itemId", "")))
			if bool(result.get("ok", false)):
				var effects: Array[String] = []
				var gained := int(result.get("gained", 0))
				var gained_mp := int(result.get("gainedMp", 0))
				if gained > 0:
					effects.append("+%d HP" % gained)
				if gained_mp > 0:
					effects.append("+%d MP" % gained_mp)
				_feedback = " · ".join(effects) if not effects.is_empty() else "Нет эффекта"
			else:
				_feedback = EmberEquipment.failure_ru(str(result.get("reason", "")))
			_refresh()
			return
		if not bool(row.get("canEquip", false)):
			_feedback = "У предмета нет действия"
			_refresh()
			return
		var item: Dictionary = _item_definitions.get(str(row.get("itemId", "")), {})
		var target := _accessory_slot if str(item.get("kind", "")) == "accessory" else ""
		result = progress_state.equip_item_for_member(_hero_id(), str(row.get("itemId", "")), target)
	_feedback = "Готово" if bool(result.get("ok", false)) else EmberEquipment.failure_ru(str(result.get("reason", "")))
	_refresh()


func select_item(item_id: String) -> bool:
	var rows := _bag_rows()
	if _storybook and not rows.any(func(row: Dictionary) -> bool: return row.itemId == item_id):
		_paper_category.select(0)
		rows = _bag_rows()
	for index in range(rows.size()):
		if str(rows[index].get("itemId", "")) == item_id:
			_mode = MODE_BAG
			_bag_index = index
			_refresh()
			return true
	return false


func drop_selected_item() -> void:
	var rows := _bag_rows()
	if not is_open() or _mode != MODE_BAG or rows.is_empty(): return
	var id := str(rows[_bag_index].itemId)
	if str(_item_definitions.get(id,{}).get("worldScene","")).is_empty(): return
	drop_requested.emit(id)


func show_item_feedback(text: String) -> void:
	_feedback = text
	_refresh()


func view_state() -> Dictionary:
	return {
		"open": is_open(),
		"mode": _mode,
		"bagIndex": _bag_index,
		"slotIndex": _slot_index,
		"heroId": _hero_id(),
		"equipment": _equipment.text if _equipment else "",
		"bag": _bag.text if _bag else "",
		"detail": _detail.text if _detail else "",
		"feedback": _feedback,
		"strategyDraft": _strategy_draft.duplicate(),
		"strategyIndex": _strategy_index,
		"savedStrategy": progress_state.combat_strategy_snapshot() if progress_state else [],
	}


func _on_progress_changed() -> void:
	if is_open():
		var item_id := ""
		if _storybook and _mode == MODE_BAG and _bag_index < _paper_list.item_count and _paper_list.is_selected(_bag_index):
			item_id = str(_paper_list.get_item_metadata(_bag_index))
		_refresh(item_id)


func _refresh(keep_item := "") -> void:
	if progress_state == null:
		return
	if _roster_snapshot != progress_state.active_hero_ids:
		_roster_snapshot = progress_state.active_hero_ids.duplicate()
		_hero_index = maxi(0, _roster_snapshot.find(progress_state.exploration_leader_id))
	_hero_index = clampi(_hero_index, 0, progress_state.active_hero_ids.size() - 1)
	if _strategy_draft.size() != progress_state.active_hero_ids.size() or not _strategy_draft.all(func(id): return id in progress_state.active_hero_ids):
		_strategy_draft = PartyState.active_strategy(progress_state.combat_strategy_snapshot(), progress_state.active_hero_ids)
	_view = progress_state.inventory_view_for_member(_hero_id())
	var rows := _bag_rows()
	if not keep_item.is_empty():
		var current := rows.find_custom(func(row: Dictionary) -> bool: return row.itemId == keep_item)
		if current >= 0:
			_bag_index = current
	_bag_index = clampi(_bag_index, 0, maxi(0, rows.size() - 1))
	_slot_index = clampi(_slot_index, 0, EmberEquipment.SLOTS.size() - 1)
	_title.text = "Дорожная сумка" if _storybook else "ИНВЕНТАРЬ · %s" % str(_view.get("nameRu", _hero_id()))
	_stats.text = "Ур. %d · XP %d  ·  HP %d/%d  ·  MP %d/%d  ·  atk %d  ·  def %d" % [
		int(_view.get("level", 1)),
		int(_view.get("xp", 0)),
		roundi(float(_view.get("hp", 0.0))),
		roundi(float(_view.get("maxHp", 0.0))),
		roundi(float(_view.get("mp", 0.0))),
		roundi(float(_view.get("maxMp", 0.0))),
		int(_view.get("atk", 4)),
		int(_view.get("def", 0)),
	]
	var party_views := progress_state.party_view()
	for index in _hero_buttons.size():
		var button := _hero_buttons[index]
		button.visible = index < progress_state.active_hero_ids.size()
		if not button.visible:
			continue
		var hero_id := progress_state.active_hero_ids[index]
		var member: Dictionary = party_views[index] if index < party_views.size() else {}
		var selected := index == _hero_index
		button.text = "%s%s" % ["▶ " if selected else "", str(member.get("nameRu", hero_id))]
		button.button_pressed = selected
		if _storybook:
			button.remove_theme_color_override("font_color")
			button.text = str(member.get("nameRu", hero_id))
			button.icon = Storybook.portrait(hero_id)
		else:
			button.icon = null
			button.add_theme_color_override("font_color", Color("182234") if selected else Color("e9eef8"))
	_refresh_equipment()
	_refresh_bag(rows)
	_refresh_strategy(party_views)
	_refresh_detail(rows)
	if _storybook:
		_refresh_storybook(rows)


func _refresh_strategy(party_views: Array[Dictionary]) -> void:
	if _strategy_rows == null:
		return
	var party_names := {}
	for member in party_views:
		party_names[str(member.get("heroId", ""))] = str(member.get("nameRu", ""))
	_strategy_index = clampi(_strategy_index, 0, maxi(0, _strategy_draft.size() - 1))
	var signature := "%s|%d|%s" % [_strategy_draft, _strategy_index, party_names]
	_strategy_save.disabled = _strategy_draft == PartyState.active_strategy(progress_state.combat_strategy_snapshot(), progress_state.active_hero_ids)
	if signature == _strategy_signature:
		return
	_strategy_signature = signature
	for child in _strategy_rows.get_children():
		child.queue_free()
	for index in _strategy_draft.size():
		var hero_id := _strategy_draft[index]
		var row := Button.new()
		row.name = "InventoryStrategyHero_%s" % hero_id
		row.text = "%s%d. %s" % ["▶ " if index == _strategy_index else "", index + 1, party_names.get(hero_id, hero_id)]
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.pressed.connect(_select_strategy_row.bind(index))
		_strategy_rows.add_child(row)


func _select_strategy_row(index: int) -> void:
	_strategy_index = clampi(index, 0, maxi(0, _strategy_draft.size() - 1))
	_refresh()


func move_strategy_hero(delta: int) -> bool:
	if _strategy_draft.is_empty() or delta == 0:
		return false
	var target := clampi(_strategy_index + delta, 0, _strategy_draft.size() - 1)
	if target == _strategy_index:
		return false
	var hero_id := _strategy_draft[_strategy_index]
	_strategy_draft.remove_at(_strategy_index)
	_strategy_draft.insert(target, hero_id)
	_strategy_index = target
	_feedback = "Порядок изменён — подтвердите сохранение."
	_refresh()
	return true


func save_strategy() -> bool:
	if progress_state == null:
		return false
	var previous := progress_state.combat_strategy_snapshot()
	progress_state.set_battle_strategy(PartyState.merge_active_strategy(previous, _strategy_draft))
	if not progress_state.save_slot(progress_state.active_slot):
		progress_state.set_battle_strategy(previous)
		_feedback = "Не удалось сохранить стратегию."
		_refresh()
		return false
	_strategy_draft = PartyState.active_strategy(progress_state.combat_strategy_snapshot(), progress_state.active_hero_ids)
	_feedback = "Стратегия сохранена."
	_refresh()
	return true


func _refresh_equipment() -> void:
	var eq: Dictionary = _view.get("equipment", {})
	var items := _item_definitions
	var lines: Array[String] = []
	for index in range(EmberEquipment.SLOTS.size()):
		var slot := EmberEquipment.SLOTS[index]
		var marker := "▶" if _mode == MODE_EQUIPMENT and index == _slot_index else " "
		var raw_id: Variant = eq.get(slot, null)
		var item_id := str(raw_id) if raw_id != null else ""
		var item: Dictionary = items.get(item_id, {})
		var local_name := str(item.get("nameRu", item_id)) if not item_id.is_empty() else "—"
		lines.append("%s %-10s  %s" % [marker, EmberEquipment.SLOT_LABELS[slot], local_name])
	_equipment.text = "ЭКИПИРОВКА%s\n\n%s" % [
		"  [выбрано]" if _mode == MODE_EQUIPMENT else "",
		"\n".join(lines),
	]
	var wet_resistance := int(_view.get("statusResistances", {}).get("wet", 0))
	var wet_copy := "иммунитет" if wet_resistance == -1 else "−%d хода" % wet_resistance
	_equipment.text += "\n\nВ бою: MOVE %d · JUMP %d\nСтойкость к толчку %d · Мокрый: %s" % [Status.movement_points(int(_view.get("moveRange", 0))), int(_view.get("jumpHeight", 0)), int(_view.get("pushResistance", 0)), wet_copy]


func _refresh_bag(rows: Array) -> void:
	var lines: Array[String] = []
	for index in range(rows.size()):
		var row: Dictionary = rows[index]
		var marker := "▶" if _mode == MODE_BAG and index == _bag_index else " "
		var tag := ""
		if bool(row.get("canEquip", false)):
			tag = " · надеть"
		elif int(row.get("hpRestore", 0)) > 0:
			tag = " · HP +%d" % int(row.get("hpRestore", 0))
		elif int(row.get("mpRestore", 0)) > 0:
			tag = " · MP +%d" % int(row.get("mpRestore", 0))
		elif int(row.get("reviveHp", 0)) > 0:
			tag = " · воскрешение"
		lines.append("%s %s ×%d%s" % [
			marker,
			str(row.get("nameRu", row.get("itemId", "?"))),
			int(row.get("count", 0)),
			tag,
		])
	if lines.is_empty():
		lines.append("Сумка пуста")
	_bag.text = "СУМКА%s\n\n%s" % [
		"  [выбрано]" if _mode == MODE_BAG else "",
		"\n".join(lines),
	]


func _refresh_detail(rows: Array) -> void:
	var selected: Dictionary = _item_definitions.get(str(rows[_bag_index].itemId),{}) if _mode == MODE_BAG and not rows.is_empty() else {}
	_item_use_button.visible = not selected.is_empty()
	_item_use_button.text = str(selected.get("useLabelRu","Использовать / надеть"))
	_item_use_button.disabled = selected.get("openContents",{}).is_empty() and str(selected.get("useScriptId","")).is_empty() and not bool(rows[_bag_index].get("canUse",false)) and not bool(rows[_bag_index].get("canEquip",false)) if not selected.is_empty() else true
	_item_use_button.visible = not _item_use_button.disabled
	_item_drop_button.visible = not str(selected.get("worldScene","")).is_empty()
	var text := _feedback
	_accessory_target.visible = false
	if _mode == MODE_EQUIPMENT:
		text = "F — снять предмет из выбранного слота" if text.is_empty() else text
	elif not rows.is_empty():
		var row: Dictionary = rows[_bag_index]
		_accessory_target.visible = str(row.get("kind", "")) == "accessory"
		var stats: Array[String] = []
		if row.get("kind", "") == "shoes":
			var shoe: Dictionary = _item_definitions.get(str(row.get("itemId", "")), {})
			for spec in [["moveBonus", "MOVE"], ["jumpBonus", "JUMP"], ["pushResistanceBonus", "Стойкость к толчку"], ["wetResistanceBonus", "Защита от Мокрого (ходы)"]]:
				var value := int(shoe.get(spec[0], 0))
				if spec[0] == "moveBonus": value = Status.movement_points(value)
				if value != 0: stats.append("%s %+d" % [spec[1], value])
		if int(row.get("atk", 0)) != 0:
			stats.append("atk %d" % int(row.get("atk", 0)))
		if int(row.get("def", 0)) != 0:
			stats.append("def %d" % int(row.get("def", 0)))
		if int(row.get("hpRestore", 0)) > 0:
			stats.append("HP +%d" % int(row.get("hpRestore", 0)))
		if int(row.get("mpRestore", 0)) > 0:
			stats.append("MP +%d" % int(row.get("mpRestore", 0)))
		if int(row.get("reviveHp", 0)) > 0:
			stats.append("воскрешение: %d HP" % int(row.get("reviveHp", 0)))
		text = str(row.get("nameRu", ""))
		var notes := str(selected.get("notesRu",""))
		if not notes.is_empty(): text += "\n"+notes
		if not stats.is_empty():
			text += "  ·  %s" % "  ·  ".join(stats)
		if not _feedback.is_empty():
			text += "\n%s" % _feedback
	_detail.text = text
	_help.text = "Q/E — герой · A/D — экипировка/сумка · W/S — выбор · F — использовать/надеть/снять · Стратегия: строка, ↑/↓, Сохранить · I или Esc — закрыть"


func _bag_rows() -> Array:
	var raw: Variant = _view.get("items", [])
	if not raw is Array:
		return []
	if not _storybook:
		return raw
	var rows: Array = raw.filter(func(row: Dictionary) -> bool:
		return _paper_category.selected == 0 or _item_category(row) == _paper_category.selected)
	match _paper_sort.selected:
		1:
			rows.reverse()
		2:
			rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return a.count > b.count if a.count != b.count else a.nameRu.naturalnocasecmp_to(b.nameRu) < 0)
	return rows


func _item_category(row: Dictionary) -> int:
	match row.kind:
		"weapon_jrpg", "weapon_arena": return 1
		"armor", "shoes": return 2
		"accessory": return 3
		"consumable": return 4
	return 5


func _move_selection(delta: int) -> void:
	_feedback = ""
	if _mode == MODE_EQUIPMENT:
		_slot_index = posmod(_slot_index + delta, EmberEquipment.SLOTS.size())
	else:
		var rows := _bag_rows()
		if rows.is_empty():
			return
		_bag_index = posmod(_bag_index + delta, rows.size())
	_refresh()


func _set_mode(mode: String) -> void:
	if mode != MODE_BAG and mode != MODE_EQUIPMENT:
		return
	_mode = mode
	_feedback = ""
	_refresh()


func _hero_id() -> String:
	var ids := progress_state.active_hero_ids if progress_state != null else PartyState.HERO_IDS
	return ids[clampi(_hero_index, 0, ids.size() - 1)]


func _select_hero(index: int) -> void:
	_hero_index = posmod(index, progress_state.active_hero_ids.size() if progress_state != null else PartyState.HERO_IDS.size())
	if progress_state != null and not _storybook:
		progress_state.set_exploration_leader(_hero_id())
	_feedback = ""
	_refresh()


func select_next_hero() -> String:
	if not is_open():
		return _hero_id()
	_select_hero(_hero_index + 1)
	return _hero_id()


func _input(event: InputEvent) -> void:
	# Q/E must work even while a hero Button owns GUI focus. `_unhandled_input`
	# runs too late for that case. In the world Q still belongs to the journal.
	if not is_open():
		return
	if _storybook and event.is_action_pressed(&"ui_cancel") and not event.is_echo():
		if [_paper_category, _paper_sort, _accessory_target].any(func(option: OptionButton) -> bool: return option.get_popup().visible):
			return
		close()
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey:
		return
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.physical_keycode in [KEY_Q, KEY_E]:
		_select_hero(_hero_index + (1 if key.physical_keycode == KEY_E else -1))
		get_viewport().set_input_as_handled()


func _build_panel() -> void:
	var backdrop := ColorRect.new()
	_backdrop = backdrop
	backdrop.name = "Backdrop"
	backdrop.color = Color(0.025, 0.016, 0.045, 0.96)
	backdrop.anchor_left = 0.12
	backdrop.anchor_top = 0.12
	backdrop.anchor_right = 0.88
	backdrop.anchor_bottom = 0.88
	add_child(backdrop)
	var margin := MarginContainer.new()
	_inventory_margin = margin
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_%s" % side, 26)
	backdrop.add_child(margin)
	var column := VBoxContainer.new()
	_legacy_column = column
	column.add_theme_constant_override("separation", 12)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.name = "InventoryContentScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inventory_body = VBoxContainer.new()
	margin.add_child(_inventory_body)
	_inventory_body.add_child(scroll)
	scroll.add_child(column)
	_title = Label.new()
	_title.text = "ИНВЕНТАРЬ"
	_title.add_theme_font_size_override("font_size", 30)
	_title.add_theme_color_override("font_color", Color(1.0, 0.78, 0.34))
	column.add_child(_title)
	var hero_row := HBoxContainer.new()
	_hero_row = hero_row
	hero_row.add_theme_constant_override("separation", 8)
	column.add_child(hero_row)
	var party_views := progress_state.party_view() if progress_state != null else []
	for index in PartyState.HERO_IDS.size():
		var hero_id := PartyState.HERO_IDS[index]
		var member: Dictionary = party_views[index] if index < party_views.size() else {}
		var hero_button := Button.new()
		hero_button.name = "InventoryHero_%s" % hero_id
		hero_button.text = str(member.get("nameRu", hero_id))
		hero_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hero_button.toggle_mode = true
		hero_button.tooltip_text = "Выбрать героя; Q/E переключают назад/вперёд"
		var selected_style := StyleBoxFlat.new()
		selected_style.bg_color = Color("ffc85a")
		selected_style.border_color = Color("fff0b0")
		selected_style.set_border_width_all(2)
		selected_style.set_corner_radius_all(7)
		_legacy_hero_style = selected_style
		hero_button.add_theme_stylebox_override("pressed", selected_style)
		hero_button.add_theme_stylebox_override("hover_pressed", selected_style)
		hero_button.pressed.connect(_select_hero.bind(index))
		hero_row.add_child(hero_button)
		_hero_buttons.append(hero_button)
	_stats = Label.new()
	_stats.add_theme_font_size_override("font_size", 18)
	_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_stats)
	var columns := HBoxContainer.new()
	_columns = columns
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 30)
	column.add_child(columns)
	_equipment = Label.new()
	_equipment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equipment.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_equipment.add_theme_font_size_override("font_size", 18)
	columns.add_child(_equipment)
	_bag = Label.new()
	_bag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bag.add_theme_font_size_override("font_size", 18)
	columns.add_child(_bag)
	var strategy_panel := VBoxContainer.new()
	strategy_panel.name = "InventoryStrategySection"
	strategy_panel.custom_minimum_size = Vector2(250, 0)
	strategy_panel.add_theme_constant_override("separation", 6)
	columns.add_child(strategy_panel)
	var strategy_title := Label.new()
	strategy_title.text = "СТРАТЕГИЯ"
	strategy_title.add_theme_font_size_override("font_size", 18)
	strategy_panel.add_child(strategy_title)
	_strategy_rows = VBoxContainer.new()
	_strategy_rows.add_theme_constant_override("separation", 3)
	strategy_panel.add_child(_strategy_rows)
	var strategy_controls := HBoxContainer.new()
	strategy_controls.add_theme_constant_override("separation", 5)
	strategy_panel.add_child(strategy_controls)
	var strategy_up := Button.new()
	strategy_up.name = "InventoryStrategyUp"
	strategy_up.text = "↑"
	strategy_up.tooltip_text = "Поднять выбранного героя"
	strategy_up.pressed.connect(move_strategy_hero.bind(-1))
	strategy_controls.add_child(strategy_up)
	var strategy_down := Button.new()
	strategy_down.name = "InventoryStrategyDown"
	strategy_down.text = "↓"
	strategy_down.tooltip_text = "Опустить выбранного героя"
	strategy_down.pressed.connect(move_strategy_hero.bind(1))
	strategy_controls.add_child(strategy_down)
	_strategy_save = Button.new()
	_strategy_save.name = "InventoryStrategySave"
	_strategy_save.text = "Сохранить"
	_strategy_save.tooltip_text = "Сохранить порядок в текущий слот"
	_strategy_save.pressed.connect(save_strategy)
	_strategy_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strategy_controls.add_child(_strategy_save)
	_detail = Label.new()
	_detail.add_theme_font_size_override("font_size", 17)
	_detail.add_theme_color_override("font_color", Color(0.88, 0.91, 1.0))
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_detail)
	var item_actions := HBoxContainer.new()
	_legacy_actions = item_actions
	column.add_child(item_actions)
	_item_use_button = Button.new()
	_item_use_button.name = "InventoryUseItem"
	_item_use_button.pressed.connect(confirm)
	item_actions.add_child(_item_use_button)
	_item_drop_button = Button.new()
	_item_drop_button.name = "InventoryDropItem"
	_item_drop_button.text = "Выбросить одну вещь"
	_item_drop_button.pressed.connect(drop_selected_item)
	item_actions.add_child(_item_drop_button)
	_accessory_target = OptionButton.new()
	_accessory_target.name = "InventoryAccessoryTarget"
	_accessory_target.tooltip_text = "Автоматически: первый свободный слот, а если оба заняты — замена аксессуара 1. Можно явно выбрать замену первого или второго."
	for entry in [["", "Аксессуар: первый свободный слот"], ["accessory1", "Заменить аксессуар 1"], ["accessory2", "Заменить аксессуар 2"]]:
		_accessory_target.add_item(entry[1])
		_accessory_target.set_item_metadata(_accessory_target.item_count - 1, entry[0])
	_accessory_target.item_selected.connect(func(index: int) -> void:
		_accessory_slot = str(_accessory_target.get_item_metadata(index))
		if _storybook:
			_refresh())
	column.add_child(_accessory_target)
	_help = Label.new()
	_help.add_theme_font_size_override("font_size", 15)
	_help.add_theme_color_override("font_color", Color(0.68, 0.66, 0.72))
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_help)


func set_storybook(enabled: bool) -> void:
	if _storybook == enabled:
		return
	if enabled and _paper == null:
		_build_storybook()
	_storybook = enabled
	theme = _satchel_theme if enabled else null
	_backdrop.color = Color.TRANSPARENT if enabled else Color(0.025, 0.016, 0.045, 0.96)
	_backdrop.anchor_left = 0.022 if enabled else 0.12
	_backdrop.anchor_right = 1.0 - _backdrop.anchor_left
	_backdrop.anchor_top = 0.016 if enabled else 0.12
	_backdrop.anchor_bottom = 1.0 - _backdrop.anchor_top
	_legacy_column.add_theme_constant_override("separation", 7 if enabled else 12)
	_update_satchel_insets()
	_paper.visible = enabled
	_paper_cover.visible = enabled
	_paper_scrim.visible = enabled
	_hero_row.add_theme_constant_override("separation", 10 if enabled else 8)
	_paper_strategy.visible = enabled
	_paper_close.visible = enabled
	_columns.visible = not enabled or _paper_strategy.button_pressed
	for control in [_stats, _equipment, _bag, _detail, _legacy_actions, _help]:
		control.visible = not enabled
	_title.add_theme_color_override("font_color", Storybook.INK if enabled else Color(1.0, 0.78, 0.34))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if enabled else HORIZONTAL_ALIGNMENT_LEFT
	if enabled:
		Storybook.heading(_title, 23)
		_accessory_target.reparent(_paper_right)
		_paper_right.move_child(_accessory_target, _paper_comparison_panel.get_index() + 1)
	else:
		_title.remove_theme_font_override("font")
		_title.add_theme_font_size_override("font_size", 30)
		_accessory_target.reparent(_legacy_column)
		_legacy_column.move_child(_accessory_target, _help.get_index())
	for button in _hero_buttons:
		button.custom_minimum_size.y = 39 if enabled else 0
		button.expand_icon = enabled
		button.add_theme_constant_override("icon_max_width", 32 if enabled else 48)
		button.theme_type_variation = &"SatchelTab" if enabled else &""
		for style in [&"pressed", &"hover_pressed"]:
			if enabled:
				button.remove_theme_stylebox_override(style)
			else:
				button.add_theme_stylebox_override(style, _legacy_hero_style)
	if is_open():
		_refresh()


func _update_satchel_insets() -> void:
	var size_of_bag := _backdrop.size
	var sides := [roundi(size_of_bag.x * 0.077), roundi(size_of_bag.y * 0.176),
		roundi(size_of_bag.x * 0.077), roundi(size_of_bag.y * 0.118)] if _storybook else [26, 26, 26, 26]
	for index in sides.size():
		_inventory_margin.add_theme_constant_override("margin_" + ["left", "top", "right", "bottom"][index], sides[index])


func _build_storybook() -> void:
	_satchel_theme = _build_satchel_theme()
	_paper_scrim = ColorRect.new()
	_paper_scrim.color = Color("261c38ad")
	add_child(_paper_scrim)
	move_child(_paper_scrim, 0)
	_paper_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_paper_cover = Panel.new()
	_paper_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lining := _satchel_texture(SATCHEL_ART + "satchel-lining.png")
	_paper_cover.add_theme_stylebox_override("panel", StyleBoxEmpty.new() if lining != null else
		Storybook.surface(Storybook.PAPER, Storybook.GOLD, 28, 0, 3))
	_backdrop.add_child(_paper_cover)
	_backdrop.move_child(_paper_cover, 0)
	_paper_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if lining != null:
		var art := TextureRect.new()
		art.name = "SatchelLining"
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.texture = lining
		_paper_cover.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.resized.connect(_update_satchel_insets)
	_paper = HBoxContainer.new()
	_paper.name = "StorybookInventory"
	_paper.add_theme_constant_override("separation", 14)
	_legacy_column.add_child(_paper)
	_legacy_column.move_child(_paper, _columns.get_index())
	var pocket := Storybook.surface(Color("fff3dc57"), Color("aa7e534f"), 12, 12)
	pocket.border_width_top = 2
	var left := _paper_section(260, 0.86, pocket)
	var pocket_title := _paper_label(left, "")
	pocket_title.text = "Предметы"
	Storybook.heading(pocket_title, 23)
	var filters := HBoxContainer.new()
	left.add_child(filters)
	_paper_category = _paper_picker(filters, "StorybookCategory", STORY_CATEGORIES)
	_paper_category.tooltip_text = "Категория предметов"
	_paper_sort = _paper_picker(filters, "StorybookSort", ["По имени: А → Я", "По имени: Я → А", "По количеству"])
	_paper_sort.tooltip_text = "Сортировка"
	_paper_list = ItemList.new()
	_paper_list.name = "StorybookItems"
	_paper_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_paper_list.custom_minimum_size.y = 196
	_paper_list.fixed_icon_size = Vector2i(26, 26)
	_paper_list.item_selected.connect(func(index: int) -> void:
		_mode = MODE_BAG
		_bag_index = index
		_feedback = ""
		_refresh())
	left.add_child(_paper_list)
	_paper.add_child(VSeparator.new())
	_build_satchel_hero()
	_paper.add_child(VSeparator.new())
	_paper_right = _paper_section(255, 0.94, StyleBoxEmpty.new())
	_paper_item_mount = Control.new()
	_paper_item_mount.custom_minimum_size.y = 124
	_paper_item_mount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_right.add_child(_paper_item_mount)
	var sprig := Storybook.texture_layer(_paper_item_mount, "gold-leaf-sprig", Control.PRESET_BOTTOM_LEFT, Vector2(9, -80), Vector2(113, -4))
	sprig.modulate = Color("8762684d")
	_paper_icon = TextureRect.new()
	_paper_icon.name = "SatchelItemIllustration"
	_paper_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_paper_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_paper_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_item_mount.add_child(_paper_icon)
	_paper_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_paper_name = _paper_label(_paper_right, "StorybookItemTitle")
	Storybook.heading(_paper_name, 24)
	_paper_description = _paper_label(_paper_right, "StorybookDescription")
	_paper_comparison_panel = PanelContainer.new()
	var comparison_paper := Storybook.surface(Color("fffbec7a"), Color("956f4e62"), 8, 8)
	comparison_paper.border_width_left = 3
	_paper_comparison_panel.add_theme_stylebox_override("panel", comparison_paper)
	_paper_right.add_child(_paper_comparison_panel)
	_paper_comparison = _paper_label(_paper_comparison_panel, "StorybookComparison")
	_paper_comparison.add_theme_color_override("font_color", Storybook.BLUE)
	_paper_action = Button.new()
	_paper_action.name = "StorybookItemAction"
	_paper_action.theme_type_variation = &"SatchelPrimary"
	_paper_action.custom_minimum_size.y = 36
	_paper_action.pressed.connect(func() -> void:
		confirm()
		if is_open() and (not _paper_action.visible or _paper_action.disabled):
			var fallback: Control = _paper_list if _mode == MODE_BAG else _paper_slots[_slot_index]
			fallback.grab_focus())
	_paper_right.add_child(_paper_action)
	_paper_drop = Button.new()
	_paper_drop.name = "StorybookItemDrop"
	_paper_drop.text = "Выбросить одну вещь"
	_paper_drop.pressed.connect(drop_selected_item)
	_paper_right.add_child(_paper_drop)
	_paper_feedback = _paper_label(_paper_right, "StorybookInventoryFeedback")
	var footer := HBoxContainer.new()
	_inventory_body.add_child(footer)
	_paper_strategy = CheckButton.new()
	_paper_strategy.text = "Стратегия отряда"
	_paper_strategy.toggled.connect(func(enabled: bool) -> void: _columns.visible = enabled)
	footer.add_child(_paper_strategy)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(spacer)
	_paper_close = Button.new()
	_paper_close.name = "StorybookInventoryClose"
	_paper_close.text = "Закрыть · Esc"
	_paper_close.pressed.connect(close)
	footer.add_child(_paper_close)


func _build_satchel_hero() -> void:
	var center := _paper_section(330, 1.5, StyleBoxEmpty.new())
	_paper_hero_name = _paper_label(center, "SatchelHeroName")
	_paper_hero_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Storybook.heading(_paper_hero_name, 29)
	_paper_hero_stats = _paper_label(center, "SatchelHeroStats")
	_paper_hero_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_paper_hero_stats.add_theme_font_size_override("font_size", 14)
	var outfitting := HBoxContainer.new()
	outfitting.add_theme_constant_override("separation", 8)
	center.add_child(outfitting)
	_paper_portrait = TextureRect.new()
	_paper_portrait.name = "SatchelHeroPortrait"
	_paper_portrait.custom_minimum_size = Vector2(175, 208)
	_paper_portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_paper_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_paper_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_paper_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outfitting.add_child(_paper_portrait)
	var slots := VBoxContainer.new()
	slots.alignment = BoxContainer.ALIGNMENT_CENTER
	slots.add_theme_constant_override("separation", 3)
	slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots.custom_minimum_size.x = 159
	outfitting.add_child(slots)
	var heading := _paper_label(slots, "")
	heading.text = "Экипировка"
	Storybook.heading(heading, 17)
	for slot in EmberEquipment.SLOTS:
		var button := Button.new()
		button.name = "StorybookSlot_" + slot
		button.theme_type_variation = &"SatchelSlot"
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.expand_icon = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.add_theme_constant_override("icon_max_width", 23)
		button.add_theme_font_size_override("font_size", 14)
		button.custom_minimum_size.y = 36
		button.pressed.connect(_paper_select_slot.bind(_paper_slots.size()))
		slots.add_child(button)
		_paper_slots.append(button)


func _paper_section(width: float, ratio: float, surface: StyleBox) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = ratio
	panel.add_theme_stylebox_override("panel", surface)
	_paper.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	panel.add_child(body)
	return body


func _build_satchel_theme() -> Theme:
	var cloth := Storybook.theme_resource().duplicate() as Theme
	var blank := Storybook.surface(Color.TRANSPARENT, Color.TRANSPARENT, 7, 5, 0)
	var strap := Storybook.surface(Color("f7e2bb8c"), Color("966f4d99"), 7, 6)
	var hover := Storybook.surface(Color("fff3dcac"), Storybook.GOLD, 7, 6)
	var selected := Storybook.surface(Color("d4e4df"), Storybook.BLUE, 7, 6)
	var focus := Storybook.surface(Color.TRANSPARENT, Color("2f627b"), 7, 6, 2)
	focus.draw_center = false
	for type in [&"OptionButton", &"CheckButton"]:
		cloth.set_stylebox(&"normal", type, strap)
		cloth.set_stylebox(&"hover", type, hover)
		cloth.set_stylebox(&"focus", type, focus)
	cloth.set_stylebox(&"panel", &"ItemList", blank)
	cloth.set_stylebox(&"focus", &"ItemList", focus)
	cloth.set_constant(&"v_separation", &"ItemList", 8)
	var seam := StyleBoxLine.new()
	seam.color = Color("98705266")
	seam.vertical = true
	seam.thickness = 1
	cloth.set_stylebox(&"separator", &"VSeparator", seam)
	for type in [&"SatchelTab", &"SatchelSlot", &"SatchelPrimary"]:
		cloth.set_type_variation(type, &"Button")
		cloth.set_stylebox(&"hover", type, hover)
		cloth.set_stylebox(&"pressed", type, selected)
		cloth.set_stylebox(&"hover_pressed", type, selected)
		cloth.set_stylebox(&"focus", type, focus)
		cloth.set_color(&"font_hover_pressed_color", type, Storybook.INK)
	cloth.set_stylebox(&"normal", &"SatchelTab", strap)
	var slot := Storybook.surface(Color("fff1d339"), Color("9470567c"), 6, 3, 0)
	slot.border_width_bottom = 1
	cloth.set_stylebox(&"normal", &"SatchelSlot", slot)
	var primary := Storybook.surface(Color("365c65"), Color("a98458"), 11, 6, 2)
	var primary_hover := Storybook.surface(Color("426e79"), Color("bb9358"), 11, 6, 2)
	cloth.set_stylebox(&"normal", &"SatchelPrimary", primary)
	cloth.set_stylebox(&"hover", &"SatchelPrimary", primary_hover)
	cloth.set_stylebox(&"pressed", &"SatchelPrimary", primary_hover)
	cloth.set_stylebox(&"hover_pressed", &"SatchelPrimary", primary_hover)
	var primary_focus := Storybook.surface(Color.TRANSPARENT, Color("fff1c8"), 11, 6, 2)
	primary_focus.draw_center = false
	cloth.set_stylebox(&"focus", &"SatchelPrimary", primary_focus)
	for state in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		cloth.set_color(state, &"SatchelPrimary", Color("fff1d5"))
	return cloth


func _satchel_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	if FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image != null and not image.is_empty():
			return ImageTexture.create_from_image(image)
	return null


func _paper_picker(parent: Control, id: String, options: Array) -> OptionButton:
	var picker := OptionButton.new()
	picker.name = id
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for option: String in options:
		picker.add_item(option)
	picker.item_selected.connect(func(_index: int) -> void:
		_bag_index = 0
		_mode = MODE_BAG
		_feedback = ""
		_refresh())
	parent.add_child(picker)
	return picker


func _paper_label(parent: Control, id: String) -> Label:
	var label := Label.new()
	if not id.is_empty():
		label.name = id
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _paper_select_slot(index: int) -> void:
	_slot_index = index
	_set_mode(MODE_EQUIPMENT)


func _refresh_storybook(rows: Array) -> void:
	var equipment: Dictionary = _view.get("equipment", {})
	var hero_id := _hero_id()
	var portrait_id := "kai" if hero_id == PartyState.LEADER_ID else hero_id
	_paper_portrait.texture = _satchel_texture(SATCHEL_ART + portrait_id + "-portrait.tres")
	_paper_portrait.visible = _paper_portrait.texture != null
	_paper_hero_name.text = str(_view.get("nameRu", hero_id))
	_paper_hero_stats.text = "Ур. %d  ·  HP %d/%d  ·  MP %d/%d\nОпыт %d  ·  Атака %d  ·  Защита %d" % [
		_view.get("level", 1), _view.get("hp", 0), _view.get("maxHp", 0), _view.get("mp", 0), _view.get("maxMp", 0),
		_view.get("xp", 0), _view.get("atk", 0), _view.get("def", 0),
	]
	for index in _paper_slots.size():
		var slot := EmberEquipment.SLOTS[index]
		var worn := str(equipment[slot]) if equipment.get(slot) != null else ""
		var button := _paper_slots[index]
		button.text = "%s\n%s" % [EmberEquipment.SLOT_LABELS[slot], _paper_item_name(worn)]
		button.tooltip_text = button.text
		button.icon = EmberItemVisuals.item_texture(worn, 30) if not worn.is_empty() else null
		button.button_pressed = _mode == MODE_EQUIPMENT and index == _slot_index
	if rows != _paper_list_signature or _paper_list.item_count == 0:
		_paper_list_signature = rows
		_paper_list.clear()
		for row: Dictionary in rows:
			_paper_list.add_item("%s   ×%d" % [row.nameRu, row.count], EmberItemVisuals.item_texture(row.itemId, 26))
			_paper_list.set_item_metadata(_paper_list.item_count - 1, row.itemId)
		if rows.is_empty():
			_paper_list.add_item("Нет предметов в этой категории", null, false)
	if _mode == MODE_BAG and not rows.is_empty():
		_paper_list.select(_bag_index)
		_paper_list.ensure_current_is_visible()
	else:
		_paper_list.deselect_all()
	var item_id := ""
	if _mode == MODE_EQUIPMENT:
		var worn: Variant = equipment.get(EmberEquipment.SLOTS[_slot_index])
		item_id = str(worn) if worn != null else ""
	elif not rows.is_empty():
		item_id = str(rows[_bag_index].itemId)
	var item: Dictionary = _item_definitions.get(item_id, {})
	_paper_name.text = _paper_item_name(item_id) if not item_id.is_empty() else (
		"Свободный слот" if _mode == MODE_EQUIPMENT else "Выбери предмет")
	if _paper_illustrated_item != item_id:
		_paper_illustrated_item = item_id
		_paper_icon.texture = null
		if not item_id.is_empty():
			_paper_icon.texture = _satchel_texture(SATCHEL_ART + item_id + ".png")
			if _paper_icon.texture == null:
				_paper_icon.texture = EmberItemVisuals.item_texture(item_id, 94)
	_paper_item_mount.visible = _paper_icon.texture != null
	_paper_description.text = str(item.get("notesRu", ""))
	if _mode == MODE_BAG and not item_id.is_empty() and not rows[_bag_index].canEquip:
		var consumable: Dictionary = rows[_bag_index]
		if consumable.canUse:
			_paper_description.text += "\n" + _paper_consumable_summary(consumable)
	_paper_description.visible = not _paper_description.text.is_empty()
	_paper_feedback.text = _feedback
	_paper_feedback.visible = not _feedback.is_empty()
	_paper_comparison.text = ""
	_paper_drop.visible = _mode == MODE_BAG and _item_drop_button.visible
	_paper_action.disabled = false
	_paper_action.visible = not item_id.is_empty()
	_paper_action.text = "Снять" if _mode == MODE_EQUIPMENT else _item_use_button.text
	if _mode == MODE_BAG and not item_id.is_empty():
		var row: Dictionary = rows[_bag_index]
		if row.canEquip:
			_compare_storybook_item(row, equipment, item)
		else:
			_paper_action.visible = _item_use_button.visible
			if row.canUse:
				_paper_action.text = "Применить · %s" % _view.get("nameRu", "")
	_paper_comparison_panel.visible = not _paper_comparison.text.is_empty()


func _paper_consumable_summary(item: Dictionary) -> String:
	var effects: Array[String] = []
	for spec in [["hpRestore", "+%d HP"], ["mpRestore", "+%d MP"], ["reviveHp", "Воскрешение · %d HP"]]:
		var amount := int(item.get(spec[0], 0))
		if amount > 0:
			effects.append(spec[1] % amount)
	return " · ".join(effects)


func _paper_item_name(item_id: String) -> String:
	var item: Dictionary = _item_definitions.get(item_id, {})
	return "Пусто" if item_id.is_empty() else str(item.get("nameRu", item_id))


func _compare_storybook_item(row: Dictionary, equipment: Dictionary, item: Dictionary) -> void:
	if not PartyState.equipment_allowed(item, _hero_id()):
		_paper_action.text = "Надеть"
		_paper_action.disabled = true
		_paper_comparison.text = "Этот предмет не подходит герою."
		return
	var target := _accessory_slot if row.kind == "accessory" else ""
	# Run the same pure equip projection as the transaction, on a one-item bag.
	var proposal := EmberEquipment.equip({row.itemId: 1}, equipment, row.itemId, _item_definitions, target)
	if not proposal.ok:
		_paper_comparison.text = EmberEquipment.failure_ru(proposal.reason)
		_paper_action.disabled = true
		return
	var result: Dictionary = proposal.equipment
	var slot := EmberEquipment.slot_for_item(item)
	for candidate in EmberEquipment.slots_for_item(item):
		if result.get(candidate) != equipment.get(candidate):
			slot = candidate
			break
	# When equipping another copy of the same item, infer the attempted slot.
	if not target.is_empty():
		slot = target
	var previous: Variant = equipment.get(slot)
	_paper_action.text = "Надеть" if previous == null else "Заменить"
	var after := PartyState.derived_stats(_hero_id(), {"level": _view.level, "equipment": result}, _item_definitions)
	var deltas: Array[String] = []
	for spec in [["str", "Сила"], ["mag", "Магия"], ["def", "Защита"], ["res", "Сопротивление"], ["maxHp", "Макс. HP"], ["maxMp", "Макс. MP"], ["speed", "Скорость"], ["acc", "Точность"], ["luck", "Удача"], ["eva", "Уклонение"], ["crit", "Крит"], ["moveRange", "MOVE"], ["jumpHeight", "JUMP"], ["pushResistance", "Стойкость к толчку"]]:
		var delta := int(after.get(spec[0], 0)) - int(_view.get(spec[0], 0))
		if spec[0] == "moveRange": delta = Status.movement_points(delta)
		if delta != 0:
			deltas.append("%s %+d" % [spec[1], delta])
	var wet_delta := int(after.statusResistances.get("wet", 0)) - int(_view.statusResistances.get("wet", 0))
	if wet_delta != 0:
		deltas.append("Защита от Мокрого %+d" % wet_delta)
	_paper_comparison.text = "%s · сейчас: %s\n%s" % [
		EmberEquipment.SLOT_LABELS[slot],
		_paper_item_name(str(previous)) if previous != null else "пусто",
		"Характеристики без изменений" if deltas.is_empty() else " · ".join(deltas),
	]


func _unhandled_input(event: InputEvent) -> void:
	if not is_open() or not event is InputEventKey:
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if _storybook and key.physical_keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		return
	match key.physical_keycode:
		KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
		KEY_A, KEY_LEFT:
			_set_mode(MODE_EQUIPMENT)
			get_viewport().set_input_as_handled()
		KEY_D, KEY_RIGHT:
			_set_mode(MODE_BAG)
			get_viewport().set_input_as_handled()
		KEY_W, KEY_UP:
			_move_selection(-1)
			get_viewport().set_input_as_handled()
		KEY_S, KEY_DOWN:
			_move_selection(1)
			get_viewport().set_input_as_handled()
