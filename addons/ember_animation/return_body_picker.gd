@tool
extends ConfirmationDialog

signal decision(apply: bool)
var frame_source: Callable

signal preview_changed(before: bool)
signal view_input(event: InputEvent)
signal seek_requested(seconds: float)
signal play_requested()
const Select = preload("res://addons/animation_workshop/return_selection.gd")
const NAMES := {"head":"Голова и шея","torso":"Корпус","pelvis":"Таз","r_arm":"Правая рука","l_arm":"Левая рука","r_leg":"Правая нога","l_leg":"Левая нога","other":"Другие кости","item":"Предмет","timing":"Длительность и метки"}
const PROPERTIES := {"rotation":"Поворот","position":"Положение","scale":"Масштаб"}
var selection := {}
var regions := {}
var leaves := {}
var board: BodyMap
var tree := Tree.new()
var before := CheckButton.new()
var slider := HSlider.new()
var updating := false

class BodyMap extends Control:
	signal part_pressed(part: String)
	var states := {}
	# Front view. Right and left refer to the character.
	const SEGMENTS := [
		["head",Vector2(80,23),Vector2(80,31),14.0],["torso",Vector2(80,55),Vector2(80,95),19.0],
		["pelvis",Vector2(68,115),Vector2(92,115),10.0],
		["r_upper",Vector2(58,53),Vector2(42,80),7.5],["l_upper",Vector2(102,53),Vector2(118,80),7.5],
		["r_lower",Vector2(40,86),Vector2(26,111),6.0],["l_lower",Vector2(120,86),Vector2(134,111),6.0],
		["r_hand",Vector2(23,119),Vector2(19,125),6.0],["l_hand",Vector2(137,119),Vector2(141,125),6.0],
		["r_leg",Vector2(69,135),Vector2(64,208),8.0],["l_leg",Vector2(91,135),Vector2(96,208),8.0],
	]
	func factor() -> float: return minf(size.x/160.0,size.y/228.0)
	func origin() -> Vector2: return (size-Vector2(160,228)*factor())*.5
	func _draw() -> void:
		draw_set_transform(origin(),0,Vector2.ONE*factor())
		for s in SEGMENTS:
			var state: int = states.get(s[0],0)
			var color: Color = [Color("#565c68"),Color("#d39759"),Color("#65c8ad"),Color("#89adbd")][state]
			draw_line(s[1],s[2],color,s[3]*2,true)
			draw_circle(s[1],s[3],color,true,-1,true)
			draw_circle(s[2],s[3],color,true,-1,true)
			if state == 2 or state == 3:
				var p: Vector2 = (s[1]+s[2])*.5
				var mark := Color("#1a3031")
				if state == 2:
					draw_polyline(PackedVector2Array([p+Vector2(-4,0),p+Vector2(-1,3),p+Vector2(4,-3)]),mark,2,true)
				else: draw_line(p+Vector2(-4,0),p+Vector2(4,0),mark,2,true)
	func hit(at: Vector2) -> String:
		var point := (at-origin())/factor()
		for s in SEGMENTS:
			if point.distance_to(Geometry2D.get_closest_point_to_segment(point,s[1],s[2])) <= s[3]+2: return s[0]
		return ""
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
			var part := hit(event.position)
			if not part.is_empty(): part_pressed.emit(part)

static func region(bone: String, rig: Skeleton3D) -> String:
	var index := rig.find_bone(bone)
	while index >= 0:
		var name := String(rig.get_bone_name(index))
		for side in ["R","L"]:
			var prefix := "J_Bip_"+str(side)+"_"
			var key := str(side).to_lower()+"_"
			if name == prefix+"Hand": return key+"hand"
			if name == prefix+"LowerArm": return key+"lower"
			if name in [prefix+"Shoulder",prefix+"UpperArm"]: return key+"upper"
			if name == prefix+"UpperLeg": return key+"leg"
		if name in ["J_Bip_C_Head","J_Bip_C_Neck"]: return "head"
		if name in ["J_Bip_C_Chest","J_Bip_C_UpperChest","J_Bip_C_Spine"]: return "torso"
		if name == "J_Bip_C_Hips": return "pelvis" if bone == name else "other"
		index = rig.get_bone_parent(index)
	return "other"

func setup(destination: String, ids: Dictionary, rig: Skeleton3D, texture: Texture2D, duration: float, at: float, excluded: Array, scale_factor: float) -> void:
	confirmed.connect(func():decision.emit(true))
	canceled.connect(func():decision.emit(false))
	title = "Что перенести из Blender?"
	ok_button_text = "Применить"
	cancel_button_text = "Отмена"
	var column := VBoxContainer.new()
	add_child(column)
	var caption := Label.new()
	caption.text = "Клип назначения · "+destination
	column.add_child(caption)
	var legend := Label.new()
	legend.text = "Галочка — перенести    ·    Цвет без галочки — пропустить    ·    Серое — без правок"
	legend.add_theme_font_size_override("font_size",maxi(11,roundi(13*scale_factor)))
	column.add_child(legend)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",roundi(12*scale_factor))
	column.add_child(row)
	board = BodyMap.new()
	board.custom_minimum_size = Vector2(116,202)*scale_factor
	board.tooltip_text = "Выбери часть тела. Галочка означает перенос, черта — частичный выбор."
	row.add_child(board)
	board.part_pressed.connect(_toggle_region)
	tree.custom_minimum_size = Vector2(208,225)*scale_factor
	tree.hide_root = true
	row.add_child(tree)
	var root := tree.create_item()
	var groups := {}
	var bones := {}
	for id: String in ids:
		var bone := id.get_slice("/",0)
		var part := region(bone,rig)
		if id == Select.ITEM: part = "item"
		if id == Select.TIMING: part = "timing"
		regions[id] = part
		selection[id] = id not in excluded
		var group := part
		if part.ends_with("_hand") or part.ends_with("_lower") or part.ends_with("_upper"): group = part.left(2)+"arm"
		if not groups.has(group):
			groups[group] = _check(root,NAMES[group])
			groups[group].collapsed = true
		var leaf: TreeItem = groups[group]
		if not id.begins_with("@"):
			if not bones.has(bone):
				bones[bone] = _check(leaf,bone_label(bone))
				bones[bone].collapsed = true
			leaf = _check(bones[bone],PROPERTIES[id.get_slice("/",1)])
		leaves[id] = leaf
	tree.item_edited.connect(_edited)
	var view := TextureRect.new()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.texture = texture
	view.custom_minimum_size = Vector2(250,225)*scale_factor
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(view)
	view.gui_input.connect(func(event):view_input.emit(event))
	view.tooltip_text = "Повернуть — ЛКМ, приблизить — колесо"
	var bar := HBoxContainer.new()
	column.add_child(bar)
	before.text = "До переноса"
	bar.add_child(before)
	before.toggled.connect(func(enabled): preview_changed.emit(enabled))
	var play := Button.new()
	play.text = "▶ / Ⅱ"
	play.tooltip_text = "Воспроизвести или приостановить клип"
	bar.add_child(play)
	play.pressed.connect(func():play_requested.emit())
	slider.max_value = duration
	slider.step = 1.0/60
	slider.value = at
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(slider)
	slider.value_changed.connect(func(seconds):seek_requested.emit(seconds))
	_refresh()

static func bone_label(bone: String) -> String:
	var name := bone.trim_prefix("J_Bip_").trim_prefix("L_").trim_prefix("R_").trim_prefix("C_")
	var titles := {"Hips":"Таз","Spine":"Позвоночник","Chest":"Грудь","UpperChest":"Верх груди","Head":"Голова","Neck":"Шея","Shoulder":"Ключица","UpperArm":"Плечо","LowerArm":"Локоть","Hand":"Кисть","UpperLeg":"Бедро","LowerLeg":"Колено","Foot":"Стопа","ToeBase":"Носок"}
	if titles.has(name): return titles[name]
	var fingers := {"Thumb":"Большой","Index":"Указательный","Middle":"Средний","Ring":"Безымянный","Little":"Мизинец"}
	for prefix: String in fingers:
		if name.begins_with(prefix): return "%s · %s" % [fingers[prefix],name.trim_prefix(prefix)]
	return bone

func _check(parent: TreeItem, title_text: String) -> TreeItem:
	var item := tree.create_item(parent)
	item.set_cell_mode(0,TreeItem.CELL_MODE_CHECK)
	item.set_text(0,title_text)
	item.set_editable(0,true)
	return item

func _edited() -> void:
	if updating: return
	var item := tree.get_edited()
	var value := item.is_checked(0)
	for id in leaves:
		var cursor: TreeItem = leaves[id]
		while cursor != null and cursor != item: cursor = cursor.get_parent()
		if cursor == item: selection[id] = value
	_refresh()
	preview_changed.emit(before.button_pressed)

func _toggle_region(part: String) -> void:
	var value: bool = board.states.get(part,0) != 2
	for id in regions:
		if regions[id] == part: selection[id] = value
	_refresh()
	preview_changed.emit(before.button_pressed)

func _refresh() -> void:
	updating = true
	var counts := {}
	var parts := {}
	for id in leaves:
		var cursor: TreeItem = leaves[id]
		while cursor != null:
			counts[cursor] = counts.get(cursor,Vector2i.ZERO)+Vector2i(int(selection[id]),1)
			cursor = cursor.get_parent()
		var part: String = regions[id]
		parts[part] = parts.get(part,Vector2i.ZERO)+Vector2i(int(selection[id]),1)
	for item: TreeItem in counts:
		var count: Vector2i = counts[item]
		item.set_checked(0,count.x == count.y)
		item.set_indeterminate(0,count.x > 0 and count.x < count.y)
	board.states.clear()
	for part in parts:
		var count: Vector2i = parts[part]
		board.states[part] = 1 if count.x == 0 else (2 if count.x == count.y else 3)
	board.queue_redraw()
	get_ok_button().disabled = not selection.values().has(true)
	updating = false

func _process(_dt: float) -> void:
	if visible and frame_source.is_valid() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		slider.set_value_no_signal(frame_source.call())

func show_issue(message: String) -> void:
	var hint := Label.new()
	hint.text = message
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tree.get_parent().get_parent().add_child(hint)
