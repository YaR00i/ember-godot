extends RefCounted
## Plan on a one-metre grid. Meshes, collision, entrances and thresholds read these same cells.

const RoomType := preload("res://scenes/ember_dungeon/dungeon_room_type.gd")
const REVISION := 5
const DEFAULT_SPEC := {
	"min_size": Vector2i(10, 8), "max_size": Vector2i(12, 10),
	"shapes": 3, "door_offset": 1, "field_size": Vector2i.ZERO, "pool_size": Vector2i.ZERO,
}
const PASSAGE_WIDTH := 3
const GAP := 10
const FORK_SLOT := 2
const STANDARD_SLOT := 3
const FINAL_SLOT := 4
const EXIT_SLOT := 5
const STORAGE_SLOT := 6
const HARD_SLOT := 7
const BRANCH_SLOTS := [STANDARD_SLOT, HARD_SLOT]
const FIGHT_ROOMS := [1, STANDARD_SLOT, HARD_SLOT, FINAL_SLOT]
const BATTLE_STAGES := [[1], BRANCH_SLOTS, [FINAL_SLOT]]

static func choose_room_types(run_seed: int, tiers: Array[int], side_count: int) -> Dictionary:
	# Keep the draw independent of dimensions and gallery variants.
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ 0x35e1a9b1
	var deck: Array[int] = []
	deck.assign(range(tiers.size()))
	for index in range(deck.size() - 1, 0, -1):
		var chosen := rng.randi_range(0, index)
		var entry := deck[chosen]
		deck[chosen] = deck[index]
		deck[index] = entry
	var standard := -1
	var hard := -1
	for index in deck:
		if standard == -1 and tiers[index] == RoomType.Difficulty.STANDARD:
			standard = index
		if hard == -1 and tiers[index] == RoomType.Difficulty.HARD:
			hard = index
	var order: Array[int] = []
	if deck.size() >= FIGHT_ROOMS.size() and standard >= 0 and hard >= 0:
		deck.erase(standard)
		deck.erase(hard)
		order.assign([deck[0], standard, hard, deck[1]])
	return {"battles": order, "side": rng.randi_range(0, side_count - 1) if side_count > 0 else -1}

static func generate(run_seed: int, specs: Array[Dictionary]) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed
	var rooms: Array[Dictionary] = []
	for spec in specs:
		rooms.append(_room(spec, rng))
	_place(rooms[0], Vector2i.ZERO)
	for slot in range(1, FORK_SLOT + 1):
		_place_east(rooms[slot], rooms[slot - 1].bounds.end.x, rooms[slot - 1].center.y, rng)

	var fork := rooms[FORK_SLOT]
	var standard := rooms[STANDARD_SLOT]
	var hard := rooms[HARD_SLOT]
	var branch_x: int = fork.bounds.end.x + GAP + maxi(standard.size.x, hard.size.x) / 2
	var side := -1 if rng.randi_range(0, 1) == 0 else 1
	var split := Vector2i(fork.bounds.end.x + 3, fork.east.y)
	for slot: int in BRANCH_SLOTS:
		var branch := rooms[slot]
		var offset: int = branch.size.y / 2 + 5
		_place(branch, Vector2i(branch_x, fork.center.y + side * offset))
		branch.approach_gate = Vector2i(branch.bounds.position.x - 2, branch.west.y)
		branch.sign = split + Vector2i(0, side * 2)
		branch.reward = branch.gate + Vector2i(3, 2)
		side = -side

	var final := rooms[FINAL_SLOT]
	_place_east(final, maxi(standard.bounds.end.x, hard.bounds.end.x), fork.center.y, rng)
	_place_east(rooms[EXIT_SLOT], final.bounds.end.x, final.center.y, rng)
	var merge_x: int = final.bounds.position.x - 4

	var storage := rooms[STORAGE_SLOT]
	var storage_side := -1 if rng.randi_range(0, 1) == 0 else 1
	var loop := rng.randi_range(0, 1) == 1
	var edge: int = fork.center.y
	for slot in rooms.size():
		if slot == STORAGE_SLOT:
			continue
		var box: Rect2i = rooms[slot].bounds
		edge = maxi(edge, box.end.y) if storage_side > 0 else mini(edge, box.position.y)
	var storage_y := edge + storage_side * (int(storage.size.y) / 2 + 6)
	_place(storage, Vector2i(fork.center.x, storage_y))
	storage.cache = Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
	storage.cache_facing = -storage_side

	var floor_cells := {}
	for placed in rooms:
		_carve_room(floor_cells, placed)
	for slot in range(FORK_SLOT):
		_join(floor_cells, rooms[slot].east, rooms[slot + 1].west)
	_join(floor_cells, final.east, rooms[EXIT_SLOT].west)
	_passage(floor_cells, fork.east, split)
	_passage(floor_cells, Vector2i(merge_x, final.west.y), final.west)
	for slot: int in BRANCH_SLOTS:
		var branch := rooms[slot]
		var turn := Vector2i(split.x, branch.west.y)
		_passage(floor_cells, split, turn)
		_passage(floor_cells, turn, branch.west)
		var merge := Vector2i(merge_x, branch.east.y)
		_passage(floor_cells, branch.east, merge)
		_passage(floor_cells, merge, Vector2i(merge_x, final.west.y))
		_carve(floor_cells, Rect2i(branch.gate + Vector2i(2, 0), Vector2i(3, 4)))
	_passage(floor_cells, fork.center, storage.center)
	if loop:
		# Both storage approaches return upstream of the two battle entrances.
		var x: int = fork.center.x + 4
		var start := Vector2i(x, storage.center.y)
		var finish := Vector2i(x, fork.center.y)
		_passage(floor_cells, storage.center, start)
		_passage(floor_cells, start, finish)
		_passage(floor_cells, finish, fork.center)
	return {"rooms": rooms, "floor": floor_cells, "loop": loop}

static func _place_east(room: Dictionary, left_edge: int, row: int, rng: RandomNumberGenerator) -> void:
	var x := left_edge + GAP + int(room.size.x) / 2
	_place(room, Vector2i(x, row + rng.randi_range(-1, 1) * 4))

static func _room(spec: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var low: Vector2i = spec.min_size / 2
	var high: Vector2i = spec.max_size / 2
	var size := Vector2i(rng.randi_range(low.x, high.x), rng.randi_range(low.y, high.y)) * 2
	var forms: Array[int] = []
	for shape in range(3):
		if int(spec.shapes) & (1 << shape):
			forms.append(shape)
	var form := 0 if forms.is_empty() else forms[rng.randi_range(0, forms.size() - 1)]
	var offset := mini(int(spec.door_offset), size.y / 2 - 3)
	var field: Vector2i = spec.field_size
	var pool: Vector2i = spec.pool_size
	var pool_bounds := Rect2i()
	if field.x >= 4 and field.y >= 4 and pool.x > 0 and pool.y > 0:
		var width := rng.randi_range(maxi(1, mini(pool.x - 1, field.x - 2)), mini(pool.x, field.x - 2))
		var depth := rng.randi_range(maxi(1, mini(pool.y - 1, field.y - 2)), mini(pool.y, field.y - 2))
		pool_bounds = Rect2i(rng.randi_range(1, field.x - width - 1),
			rng.randi_range(1, field.y - depth - 1), width, depth)
	return {
		"type": spec.get("type", ""), "size": size, "shape": form, "wing": rng.randi_range(-1, 1),
		"west_offset": rng.randi_range(-offset, offset),
		"east_offset": rng.randi_range(-offset, offset),
		"pool": pool_bounds, "wet": pool_bounds.has_area() and rng.randi_range(0, 1) == 1,
	}

static func _place(room: Dictionary, center: Vector2i) -> void:
	var bounds := Rect2i(center - room.size / 2, room.size)
	room.center = center
	room.bounds = bounds
	room.west = Vector2i(bounds.position.x + 1, center.y + room.west_offset)
	room.east = Vector2i(bounds.end.x - 2, center.y + room.east_offset)
	room.gate = Vector2i(bounds.end.x, room.east.y)

static func _carve_room(cells: Dictionary, room: Dictionary) -> void:
	var bounds: Rect2i = room.bounds
	if room.shape == 0:
		_carve(cells, bounds)
		return
	_carve(cells, Rect2i(bounds.position + Vector2i(0, 2), bounds.size - Vector2i(0, 4)))
	if room.shape == 1:
		_carve(cells, Rect2i(bounds.position + Vector2i(2, 0), bounds.size - Vector2i(4, 0)))
		_carve(cells, Rect2i(bounds.position + Vector2i(1, 1), bounds.size - Vector2i(2, 2)))
	else:
		var width: int = bounds.size.x - 4
		_carve(cells, Rect2i(bounds.position.x + 2 + room.wing, bounds.position.y, width, 3))
		_carve(cells, Rect2i(bounds.position.x + 2 - room.wing, bounds.end.y - 3, width, 3))

static func _join(cells: Dictionary, start: Vector2i, finish: Vector2i) -> void:
	var x := (start.x + finish.x) / 2
	var near := Vector2i(x, start.y)
	var far := Vector2i(x, finish.y)
	_passage(cells, start, near)
	_passage(cells, near, far)
	_passage(cells, far, finish)

static func _passage(cells: Dictionary, start: Vector2i, finish: Vector2i) -> void:
	_carve(cells, Rect2i(start.min(finish) - Vector2i.ONE,
		(finish - start).abs() + Vector2i.ONE * PASSAGE_WIDTH))

static func _carve(cells: Dictionary, area: Rect2i) -> void:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			cells[Vector2i(x, y)] = true
