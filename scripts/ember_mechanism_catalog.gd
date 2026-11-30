extends RefCounted
## Shared vocabulary for object bindings, graph ports and the 3D link tool.

const TRAY := preload("res://scripts/ember_elemental_tray.gd")
const PARAMETERS := preload("res://scripts/ember_item_parameters.gd")
const PROPERTY_KINDS := ["property_charger", "property_socket"]
const QUEST_KINDS := ["quest_stage", "quest_goal"]
const SOURCE_KINDS := ["lever", "plate", "presence", "shot_target", "socket", "impact", "stop", "destroyed", "property_socket", "quest_stage"]
const ACTIONS := {
	"door": ["Открыть"], "lamp": ["Зажечь"], "light_receiver": ["Включить", "Прожектор"],
	"elemental_tray": ["Подать воду", "Охладить"], "drive": ["Запустить"],
	"release_rope": ["Освободить верёвку"], "attract": ["Притянуть"], "camera": ["Включить камеру"],
	"property_charger": ["Включить зарядник"], "quest_goal": ["Засчитать цель"],
}
const EVENTS := {
	"plate": "Нажата", "lever": "Включён", "presence": "Кто-то в зоне",
	"shot_target": "Поражена", "socket": "Ключ вставлен", "impact": "Произошёл контакт",
	"stop": "Достигнут упор", "destroyed": "Разрушен", "door": "Открылась",
	"drive": "Доехал", "lamp": "Горит", "light_receiver": "Принял свет", "elemental_tray": "Замёрз",
	"property_socket": "Подходящий предмет установлен", "quest_stage": "Цель активна",
}


static func actions(kind: String) -> Array:
	return ACTIONS.get(kind, [])


static func event_caption(kind: String) -> String:
	return EVENTS.get(kind, "")


static func input_error(source_kind: String, target_kind: String, port: int) -> String:
	if target_kind == "light_receiver" and port == 1 and source_kind != "lamp":
		return "К входу «Прожектор» подключи выход лампы «Горит»."
	return ""


static func bound_input_error(target_kind: String, port: int, source: Node) -> String:
	if target_kind == "light_receiver" and port == 1 and not source is SpotLight3D:
		return "Привяжи лампу, подающую свет приёмнику, к SpotLight3D."
	return ""


static func special_binding_error(kind: String, target: Node) -> String:
	if kind == "light_receiver" and (not target is MeshInstance3D or target.mesh == null):
		return "Для приёмника света выбери MeshInstance3D с моделью."
	if kind == "elemental_tray" and not is_tray(target):
		return "Выбери лоток из «Механизмы → Разместить»."
	if kind in PROPERTY_KINDS and not target is Marker3D:
		return "Выбери Marker3D, задающий точку станции."
	return ""


static func is_tray(node: Node) -> bool:
	return is_instance_valid(node) and node.get_script() == TRAY
