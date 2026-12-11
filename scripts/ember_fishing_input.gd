extends RefCounted

const START := &"fishing_start"
const CAST := &"fishing_cast"
const LEFT := &"fishing_left"
const RIGHT := &"fishing_right"
const DEFAULTS := {START: KEY_B, CAST: KEY_F, LEFT: KEY_A, RIGHT: KEY_D}
const LABELS := {START: "Взять / убрать удочку", CAST: "Заброс / подсечка", LEFT: "Усилие влево", RIGHT: "Усилие вправо"}
const PATH := "user://ember_fishing_controls.cfg"
static var _installed := false
static var _keys := {}


static func install() -> void:
	if _installed: return
	_installed = true
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	for action: StringName in DEFAULTS:
		var key := int(cfg.get_value("fishing", str(action), DEFAULTS[action])) as Key
		_bind(action, key if key != KEY_NONE else DEFAULTS[action])


static func set_key(action: StringName, key: Key) -> String:
	install()
	if key in [KEY_ESCAPE, KEY_TAB, KEY_NONE] or key in _keys.values() and key != _keys[action]:
		return "Эта клавиша уже занята"
	if key in [KEY_U, KEY_Q, KEY_I, KEY_F8, KEY_F9, KEY_F11, KEY_F12]:
		return "Эта клавиша открывает меню или инструмент"
	if (key == KEY_LEFT and action != LEFT) or (key == KEY_RIGHT and action != RIGHT):
		return "Стрелка уже назначена на усилие"
	if action == START:
		var probe := _event(key)
		var logical := InputEventKey.new()
		logical.keycode = key
		for other: StringName in InputMap.get_actions():
			if other != action and (InputMap.action_has_event(other, probe) or InputMap.action_has_event(other, logical)):
				return "Эта клавиша уже занята"
	_bind(action, key)
	var cfg := ConfigFile.new()
	for id: StringName in DEFAULTS:
		cfg.set_value("fishing", str(id), _keys[id])
	return "" if cfg.save(PATH) == OK else "Настройка действует до выхода из игры"


static func key_name(action: StringName) -> String:
	install()
	return OS.get_keycode_string(_keys[action])


static func _event(key: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = key
	return event


static func _bind(action: StringName, key: Key) -> void:
	if not InputMap.has_action(action): InputMap.add_action(action, 0.19)
	InputMap.action_erase_events(action)
	_keys[action] = key
	InputMap.action_add_event(action, _event(key))
	if action in [LEFT, RIGHT]:
		var arrow := KEY_LEFT if action == LEFT else KEY_RIGHT
		if key != arrow: InputMap.action_add_event(action, _event(arrow))
		var axis := InputEventJoypadMotion.new()
		axis.device = -1
		axis.axis = JOY_AXIS_LEFT_X
		axis.axis_value = -1.0 if action == LEFT else 1.0
		InputMap.action_add_event(action, axis)
	else:
		var button := InputEventJoypadButton.new()
		button.device = -1
		button.button_index = JOY_BUTTON_A if action == CAST else JOY_BUTTON_DPAD_UP
		InputMap.action_add_event(action, button)
