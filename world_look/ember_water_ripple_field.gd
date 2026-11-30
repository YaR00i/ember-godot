extends RefCounted
## Local damped wave equation, using the same height/previous-height step as Ember's compact water.

const STEP := 0.25
const SPEED := 2.1
const TICK := 1.0 / 30.0
const MAX_GRID_SIDE := 768

var spacing := STEP
var wave_coefficient := (SPEED * TICK / STEP) ** 2

var bounds: Rect2
var size: Vector2i
var depth_texture: ImageTexture
var wave_texture: ImageTexture
var depth: PackedFloat32Array
var height: PackedFloat32Array
var previous: PackedFloat32Array
var next: PackedFloat32Array
var wet_indices := PackedInt32Array()
var neighbors := PackedInt32Array()
var damping := PackedFloat32Array()
var advection_weights := PackedVector2Array()
var advection_neighbors := PackedInt32Array()
var advected_height := PackedFloat32Array()
var advected_previous := PackedFloat32Array()
var wet_levels: ImageTexture
var floor_texture: ImageTexture
var levels := PackedFloat32Array()
var floors := PackedFloat32Array()

func build(terrain: Terrain3D, area: Rect2, level: float, flow = null) -> void:
	spacing = maxf(STEP, maxf(area.size.x, area.size.y) / (MAX_GRID_SIDE - 1))
	wave_coefficient = (SPEED * TICK / spacing) ** 2
	bounds = Rect2(area.position, (area.size / spacing).ceil() * spacing)
	size = Vector2i((bounds.size / spacing).round()) + Vector2i.ONE
	wet_indices.clear()
	neighbors.clear()
	damping.clear()
	advection_weights.clear()
	advection_neighbors.clear()
	var count := size.x * size.y
	depth.resize(count)
	height.resize(count)
	previous.resize(count)
	next.resize(count)
	clear()
	levels.clear()
	floors.clear()
	if flow != null:
		levels.resize(count)
		floors.resize(count)
	var offsets := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	for z in size.y:
		for x in size.x:
			var world := bounds.position + Vector2(x, z) * spacing
			var position := Vector3(world.x, 0.0, world.y)
			var bed_height: float = terrain.data.get_surface_height(position)
			var surface: float = level if flow == null else flow.surface_at(Vector3(world.x, INF, world.y), bed_height)
			var i := x + z * size.x
			depth[i] = surface - bed_height if is_finite(bed_height) and is_finite(surface) else -1.0
			if flow != null:
				levels[i] = surface if depth[i] > 0.01 else -1000.0
				floors[i] = bed_height if is_finite(bed_height) else 10000.0

	for z in range(1, size.y - 1):
		for x in range(1, size.x - 1):
			var i := x + z * size.x
			if depth[i] <= 0.01: continue
			wet_indices.append(i)
			damping.append(lerpf(0.58, 0.975, smoothstep(0.015, 0.34, depth[i])))
			for delta: Vector2i in offsets:
				var j := i + delta.x + delta.y * size.x
				var connected := depth[j] > 0.01 and (flow == null or absf(levels[j] - levels[i]) < 0.18)
				neighbors.append(j if connected else i)
			if flow != null:
				var world := bounds.position + Vector2(x, z) * spacing
				var motion: Vector2 = flow.velocity_at(world) * TICK / spacing
				var edge := neighbors.size() - 4
				advection_neighbors.append(neighbors[edge + (0 if motion.x >= 0.0 else 1)])
				advection_neighbors.append(neighbors[edge + (2 if motion.y >= 0.0 else 3)])
				advection_weights.append(motion.abs())
	create_textures()

func bake_grid() -> Dictionary:
	return {"spacing": spacing, "bounds": bounds, "size": size, "depth": depth,
		"levels": levels, "floors": floors, "wet_indices": wet_indices, "neighbors": neighbors,
		"damping": damping, "advection_weights": advection_weights,
		"advection_neighbors": advection_neighbors}

func restore_grid(grid: Dictionary) -> void:
	spacing = grid.spacing
	wave_coefficient = (SPEED * TICK / spacing) ** 2
	bounds = grid.bounds
	size = grid.size
	depth = grid.depth
	levels = grid.levels
	floors = grid.floors
	wet_indices = grid.wet_indices
	neighbors = grid.neighbors
	damping = grid.damping
	advection_weights = grid.advection_weights
	advection_neighbors = grid.advection_neighbors
	var count := size.x * size.y
	height.resize(count)
	previous.resize(count)
	next.resize(count)
	clear()
	create_textures()

func create_textures() -> void:
	if not floors.is_empty():
		wet_levels = ImageTexture.create_from_image(_image(levels))
		floor_texture = ImageTexture.create_from_image(_image(floors))
		advected_height.resize(depth.size())
		advected_previous.resize(depth.size())
	depth_texture = ImageTexture.create_from_image(_image(depth))
	wave_texture = ImageTexture.create_from_image(_image(height))

func impulse(point: Vector2, amplitude: float, surface_level := INF) -> void:
	var at := (point - bounds.position) / spacing
	var cell := Vector2i(at.round())
	for z in range(maxi(1, cell.y - 4), mini(size.y - 1, cell.y + 5)):
		for x in range(maxi(1, cell.x - 4), mini(size.x - 1, cell.x + 5)):
			var i := x + z * size.x
			if depth[i] <= 0.01 or (is_finite(surface_level) and absf(levels[i] - surface_level) >= 0.18): continue
			var radius := Vector2(x, z).distance_to(at) * spacing
			var pulse := exp(-radius * radius * 9.0) - 0.25 * exp(-radius * radius * 2.25)
			height[i] += amplitude * pulse
			previous[i] += amplitude * pulse * 0.80

func push_along(from: Vector2, to: Vector2, immersion: float, delta: float) -> void:
	var travel := to - from
	var distance := travel.length()
	if distance < 0.002 or distance > 0.4: return
	var heading := travel / distance
	var speed := minf(distance / delta, 5.0)
	push_at((from + to) * 0.5, heading, immersion, speed * delta * 0.054)


func push_at(center: Vector2, heading: Vector2, immersion: float, impulse_strength: float, surface_level := INF) -> void:
	var at := (center - bounds.position) / spacing
	var cell := Vector2i(at.round())
	var strength := smoothstep(0.025, 0.28, immersion) * impulse_strength
	for z in range(maxi(1, cell.y - 5), mini(size.y - 1, cell.y + 6)):
		for x in range(maxi(1, cell.x - 5), mini(size.x - 1, cell.x + 6)):
			var i := x + z * size.x
			if depth[i] <= 0.01 or (is_finite(surface_level) and absf(levels[i] - surface_level) >= 0.18): continue
			var offset := (Vector2(x, z) - at) * spacing
			var front := offset - heading * 0.31
			var back := offset + heading * 0.31
			var push := exp(-front.length_squared() * 7.0) - exp(-back.length_squared() * 7.0)
			# A moving body raises the water in front and draws it down behind.
			# Updating the previous height injects velocity into the same field.
			previous[i] -= strength * push


func emit_downstream(center: Vector2, heading: Vector2, width: float, amplitude: float, level: float) -> void:
	var at := (center - bounds.position) / spacing
	var cell := Vector2i(at.round())
	var side := heading.orthogonal()
	var radius := ceili(maxf(1.5, width * 1.6) / spacing)
	var spread := maxf(width * 0.48, 0.45)
	for z in range(maxi(1, cell.y - radius), mini(size.y - 1, cell.y + radius + 1)):
		for x in range(maxi(1, cell.x - radius), mini(size.x - 1, cell.x + radius + 1)):
			var i := x + z * size.x
			if depth[i] <= 0.01 or absf(levels[i] - level) >= 0.18: continue
			var offset := (Vector2(x, z) - at) * spacing
			var lateral := offset.dot(side) / spread
			var along := offset.dot(heading) * 2.7
			var weight := amplitude * exp(-lateral * lateral) * smoothstep(0.02, 0.16, depth[i])
			# Pair height with the previous position of the same downstream-moving front.
			var prior := along + SPEED * TICK * 2.7
			height[i] += weight * along * exp(-along * along)
			previous[i] += weight * prior * exp(-prior * prior)


func advance() -> void:
	for slot in wet_indices.size():
		var i := wet_indices[slot]
		var edge := slot * 4
		var laplacian := height[neighbors[edge]] + height[neighbors[edge + 1]] + height[neighbors[edge + 2]] + height[neighbors[edge + 3]] - height[i] * 4.0
		next[i] = (height[i] + (height[i] - previous[i]) * damping[slot] + wave_coefficient * laplacian) * 0.998
	if advection_weights.is_empty():
		var scratch := previous
		previous = height
		height = next
		next = scratch
		return
	# Advect both time levels so that the wave equation sees the same moving water.
	for slot in wet_indices.size():
		var i := wet_indices[slot]
		var x := advection_neighbors[slot * 2]
		var z := advection_neighbors[slot * 2 + 1]
		var weight := advection_weights[slot]
		advected_height[i] = next[i] + (next[x] - next[i]) * weight.x + (next[z] - next[i]) * weight.y
		advected_previous[i] = height[i] + (height[x] - height[i]) * weight.x + (height[z] - height[i]) * weight.y
	var old_height := height
	var old_previous := previous
	height = advected_height
	previous = advected_previous
	advected_height = old_height
	advected_previous = old_previous

func clear() -> void:
	height.fill(0.0)
	previous.fill(0.0)
	next.fill(0.0)
	advected_height.fill(0.0)
	advected_previous.fill(0.0)


func publish() -> void:
	wave_texture.update(_image(height))

func _image(grid: PackedFloat32Array) -> Image:
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RF, grid.to_byte_array())
