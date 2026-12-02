extends Resource
## Authorable constraints. Encounters and item IDs still resolve through Ember's existing owners.

enum Difficulty { STANDARD, HARD }

@export var title := ""
@export var min_size := Vector2i(10, 8)
@export var max_size := Vector2i(14, 12)
@export_flags("Прямоугольник", "Срезанные углы", "Боковые ниши") var shapes := 1
@export_range(0, 5, 1) var door_offset := 1
@export var accent := Color("#3b8d8e")

@export_group("Бой")
@export var difficulty: Difficulty = Difficulty.STANDARD
## Состав и правила боя. Если список пуст, берётся встреча из сцены поля.
@export var encounters: Array[EmberEncounterResource] = []
## Необязательные шаблоны поля с укрытиями. Сцена с тем же ID встречи
## имеет приоритет. Для новой карточки без совпадения сцена выбирается по сиду.
@export var encounter_scenes: Array[PackedScene] = []
## Maximum pool span in battle cells. Zero leaves authored terrain unchanged.
@export var pool_size := Vector2i.ZERO

@export_group("Награда")
@export var pressure_cache := false
@export var reward_items: Array[String] = []
@export var alternate_reward_items: Array[String] = []

func reward_for_seed(run_seed: int, slot: int) -> Array[String]:
	# Loot draws do not advance the geometry or battle RNG.
	if not alternate_reward_items.is_empty() and (("%d/%d/reward" % [run_seed, slot]).hash() & 1) == 1:
		return alternate_reward_items
	return reward_items

func constraints(field_size := Vector2i.ZERO, field_span := Vector2i.ZERO) -> Dictionary:
	var required := Vector2i(8, 8)
	if field_span != Vector2i.ZERO:
		# Keep every legal deployment cell away from generated cuts and walls.
		required = required.max(field_span + Vector2i(6, 6))
	if pressure_cache:
		required = required.max(Vector2i(12, 12))
	var low := _even_size(min_size.clamp(Vector2i(8, 8), Vector2i(40, 40)).max(required))
	var high := _even_size(max_size.clamp(Vector2i(8, 8), Vector2i(40, 40)).max(low))
	return {
		"min_size": low, "max_size": high, "shapes": shapes & 7,
		"door_offset": clampi(door_offset, 0, 5),
		"field_size": field_size, "pool_size": pool_size.max(Vector2i.ZERO),
	}

func _even_size(size: Vector2i) -> Vector2i:
	return size + Vector2i(size.x % 2, size.y % 2)
