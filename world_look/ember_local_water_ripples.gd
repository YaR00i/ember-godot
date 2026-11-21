extends "res://world_look/ember_water_ripple_field.gd"

const TILE := 16
const PLAYER_RADIUS := 25.0
const INLET_RADIUS := 15.0

var inlet_points := PackedVector2Array()
var _tiles := {}
var _active := {}
var _slots := PackedInt32Array()
var _moving := PackedInt32Array()
var _absorption := PackedFloat32Array()
var _observer_tile := Vector2i(2147483647,2147483647)
var simulated_slot_count: int:
	get: return _slots.size()

func index_tiles() -> void:
	_tiles.clear()
	_active.clear()
	_observer_tile = Vector2i(2147483647,2147483647)
	_absorption.resize(wet_indices.size())
	for slot in wet_indices.size():
		var i := wet_indices[slot]
		@warning_ignore("integer_division")
		var key := Vector2i((i%size.x)/TILE,(i/size.x)/TILE)
		if not _tiles.has(key): _tiles[key] = []
		_tiles[key].append(slot)

func set_simulated_inlets(points: PackedVector2Array) -> void:
	if inlet_points == points: return
	inlet_points = points
	_observer_tile = Vector2i(2147483647,2147483647)

func update_observer(at: Vector2) -> void:
	var tile_world := spacing*TILE
	var key := Vector2i(((at-bounds.position)/tile_world).floor())
	if key==_observer_tile: return
	_observer_tile=key
	var center := bounds.position+(Vector2(key)+Vector2(0.5,0.5))*tile_world
	var next_tiles := {}
	add_tiles(next_tiles,center,PLAYER_RADIUS,tile_world)
	for inlet:Vector2 in inlet_points:
		add_tiles(next_tiles,inlet,INLET_RADIUS,tile_world)
	for old:Vector2i in _active:
		if next_tiles.has(old): continue
		for slot:int in _tiles[old]:
			var i := wet_indices[slot]
			height[i]=0.0
			previous[i]=0.0
			next[i]=0.0
			advected_height[i]=0.0
			advected_previous[i]=0.0
	_active=next_tiles
	_slots.clear()
	_moving.clear()
	for tile:Vector2i in _active:
		var absorption:float = _active[tile]
		for slot:int in _tiles[tile]:
			_slots.append(slot)
			_absorption[slot]=absorption
			if advection_weights[slot]!=Vector2.ZERO:
				_moving.append(slot)

func add_tiles(result:Dictionary, center:Vector2, radius:float, tile_world:float) -> void:
	# The absorbing band lies beyond the visible fade and the observer's tile drift.
	var span := radius+2.9*tile_world
	var start := Vector2i(((center-Vector2.ONE*span-bounds.position)/tile_world).floor())
	var end := Vector2i(((center+Vector2.ONE*span-bounds.position)/tile_world).ceil())
	for z in range(start.y,end.y):
		for x in range(start.x,end.x):
			var tile := Vector2i(x,z)
			if not _tiles.has(tile): continue
			var at := bounds.position+(Vector2(tile)+Vector2(0.5,0.5))*tile_world
			var distance := at.distance_to(center)
			if distance>span: continue
			var factor := lerpf(1.0,0.35,smoothstep(radius+1.45*tile_world,span,distance))
			result[tile]=maxf(result.get(tile,0.0),factor)

func advance() -> void:
	for slot in _slots:
		var i := wet_indices[slot]
		var edge := slot*4
		var current := height[i]
		var laplacian := height[neighbors[edge]]+height[neighbors[edge+1]]+height[neighbors[edge+2]]+height[neighbors[edge+3]]-current*4.0
		next[i]=(current+(current-previous[i])*damping[slot]+wave_coefficient*laplacian)*0.998*_absorption[slot]
		advected_height[i]=next[i]
		advected_previous[i]=current*_absorption[slot]
	for slot in _moving:
		var i := wet_indices[slot]
		var x := advection_neighbors[slot*2]
		var z := advection_neighbors[slot*2+1]
		var weight := advection_weights[slot]
		advected_height[i]=next[i]+(next[x]-next[i])*weight.x+(next[z]-next[i])*weight.y
		advected_previous[i]=(height[i]+(height[x]-height[i])*weight.x+(height[z]-height[i])*weight.y)*_absorption[slot]
	var old_height := height
	var old_previous := previous
	height=advected_height
	previous=advected_previous
	advected_height=old_height
	advected_previous=old_previous
