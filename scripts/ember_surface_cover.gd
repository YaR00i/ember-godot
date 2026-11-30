@tool
extends RefCounted

const Detail := preload("res://scripts/ember_detail_scatter.gd")
const WET := 6
const ICE := 7
const FIRE := 8
const CRYSTAL := 9
const SMOLDER := 10
const SMOLDER_SOIL := 11
const SNOW := 12
const VISUAL_COVERS := {"crystallized": CRYSTAL, "smoldering_ground": SMOLDER, "smoldering_soil": SMOLDER_SOIL, "snow_covered": SNOW}
const FIRE_PATCHES := &"ember_authored_fire_patches"
const ICE_PATCHES := &"ember_authored_ground_ice"
const THAWED_ICE := &"ember_battle_thawed_ice"
const FIRE_BATTLE_AREA := &"ember_fire_battle_area"
const Paving := preload("res://content/terrain_materials/paving.tres")
const Soil := preload("res://content/terrain_materials/soil_grain.tres")
const Snow := preload("res://content/terrain_materials/snow_powder.tres")
const SNOW_GROUP := &"ember_snow_paint"
static var snow_preview := Vector2.ZERO
static var _snow_shader: Shader


static func snow_shader() -> Shader:
	if _snow_shader == null:
		_snow_shader = Shader.new()
		_snow_shader.code = "#define EMBER_SNOW_DEPTH\n" + (load("res://shaders/ember_battle_surface_cover.gdshader") as Shader).code
	return _snow_shader
static var _paving_height: ImageTexture


static func is_elemental(kind: int) -> bool:
	return kind in [WET, ICE, FIRE] or is_visual(kind)


static func is_smolder(kind: int) -> bool:
	return kind in [SMOLDER, SMOLDER_SOIL]


static func is_visual(kind: int) -> bool:
	return kind in [CRYSTAL, SNOW] or is_smolder(kind)


static func bind_snow(material: ShaderMaterial, unit: float) -> void:
	material.set_shader_parameter("snow_color", Snow.base_color)
	material.set_shader_parameter("snow_shadow", Snow.shadow_color)
	material.set_shader_parameter("snow_grain", Snow.albedo_texture)
	material.set_shader_parameter("snow_period", Snow.pattern_size_m)
	material.set_shader_parameter("snow_unit", unit)
	material.set_shader_parameter("snow_depth_m", snow_preview.x if snow_preview.x > 0.0 else Snow.cover_depth_m)
	material.set_shader_parameter("snow_grain_m", snow_preview.y if snow_preview.y > 0.0 else Snow.cover_grain_m)


static func preview_snow(settings: Vector2) -> void:
	snow_preview = settings
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null: tree.call_group(SNOW_GROUP, &"refresh_snow_settings")


static func snow_mass(amount: float) -> float:
	return smoothstep(0.12,0.70,amount)*amount


static func bind_smolder(material: ShaderMaterial, kind: int) -> void:
	if kind == SMOLDER_SOIL:
		material.set_shader_parameter("smolder_soil", true)
		material.set_shader_parameter("soil_albedo", Soil.albedo_texture)
		material.set_shader_parameter("soil_size_m", Soil.pattern_size_m)
		return
	if _paving_height == null:
		var depth := Paving.depth_texture.get_image()
		if depth != null:
			depth.generate_mipmaps()
			_paving_height = ImageTexture.create_from_image(depth)
	material.set_shader_parameter("paving_albedo", Paving.albedo_texture)
	material.set_shader_parameter("paving_depth", (_paving_height as Variant) if _paving_height != null else Paving.depth_texture)
	material.set_shader_parameter("paving_size_m", Paving.pattern_size_m)


static func set_fire_battle_area(map: Node3D, area: Rect2) -> void:
	if not is_instance_valid(map): return
	map.set_meta(FIRE_BATTLE_AREA, area)
	for patch in map.get_tree().get_nodes_in_group(FIRE_PATCHES):
		if map.is_ancestor_of(patch):
			patch.refresh_fire_battle_area()


static func set_thawed_ice(map: Node3D, cells: Dictionary, world_to_grid := Transform3D.IDENTITY) -> void:
	if not is_instance_valid(map) or not map.is_inside_tree():
		return
	var mask := {} if cells.is_empty() else {"cells": cells, "worldToGrid": world_to_grid}
	if map.get_meta(THAWED_ICE, {}) == mask:
		return
	if mask.is_empty():
		map.remove_meta(THAWED_ICE)
	else:
		map.set_meta(THAWED_ICE, mask)
	for patch in map.get_tree().get_nodes_in_group(ICE_PATCHES):
		if map.is_ancestor_of(patch):
			patch.refresh_battle_ice()


static func mask_ice_decal(source: Texture2D, decal: Decal, mask: Dictionary) -> Texture2D:
	if mask.is_empty():
		return source
	var to_grid: Transform3D = mask.worldToGrid * decal.global_transform
	var cells: Dictionary = mask.cells
	var origin := to_grid * Vector3(-decal.size.x * 0.5, 0.0, -decal.size.z * 0.5)
	var across := to_grid.basis.x * decal.size.x
	var down := to_grid.basis.z * decal.size.z
	var bounds := Rect2(Vector2(origin.x, origin.z), Vector2.ZERO)
	for corner in [origin + across, origin + down, origin + across + down]:
		bounds = bounds.expand(Vector2(corner.x, corner.z))
	var overlaps := false
	for cell: Vector2i in cells:
		if bounds.grow(0.5).has_point(Vector2(cell)):
			overlaps = true
			break
	if not overlaps:
		return source
	var image := source.get_image()
	var size := image.get_size()
	var step_x := across / float(size.x)
	var step_y := down / float(size.y)
	for y in size.y:
		var sample := origin + step_y * (y + 0.5) + step_x * 0.5
		for x in size.x:
			if cells.has(Vector2i(Vector2(sample.x, sample.z).round())):
				image.set_pixel(x, y, Color.TRANSPARENT)
			sample += step_x
	if image.has_mipmaps():
		image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func painted_at(map: Node3D, unit: float, point: Vector3, kind: int) -> bool:
	var local := map.to_local(point) / unit
	return _density_cell(map, Detail.cell_address(Vector2(local.x, local.z)), kind) >= 0.25


static func painted_density_at(map: Node3D, point: Vector3, kind: int) -> float:
	var local: Vector3 = map.to_local(point) / float(map.imported_tile_size)
	var coordinates := Vector2(local.x, local.z) / Detail.CELL_M - Vector2.ONE * 0.5
	var cell := Vector2i(coordinates.floor())
	var blend := coordinates - Vector2(cell)
	return lerpf(
		lerpf(_density_cell(map, cell, kind), _density_cell(map, cell + Vector2i.RIGHT, kind), blend.x),
		lerpf(_density_cell(map, cell + Vector2i.DOWN, kind), _density_cell(map, cell + Vector2i.ONE, kind), blend.x),
		blend.y)


static func _density_cell(map: Node3D, cell: Vector2i, kind: int) -> float:
	var address := Vector2i((Vector2(cell) / Detail.CELLS).floor())
	var patch := map.get_tree().get_first_node_in_group(Detail.ground_cover_group(map.get_instance_id(), kind, address))
	if patch == null:
		return 0.0
	return float(patch.density_cells.get(cell - address * Detail.CELLS, 0)) / Detail.MAX_DENSITY


static func finish(pixel: Vector2, mask: float, kind: int, noise: FastNoiseLite) -> Color:
	if kind == SNOW:
		var edge := noise.get_noise_2dv(pixel * 0.7) * 0.085 * sin(mask * PI)
		return Color(mask, 1, 1, smoothstep(0.015, 0.075, mask + edge))
	if is_visual(kind):
		return Color(1.0, 1.0, 1.0, smoothstep(0.15, 0.65, mask))
	if kind == FIRE:
		var noise_streak := noise.get_noise_2dv(pixel.rotated(0.58) * Vector2(0.44, 1.8)) * 0.5 + 0.5
		var curl := noise.get_noise_2dv(pixel.rotated(-0.71) * Vector2(0.7, 1.5)) * 0.5 + 0.5
		var tongue := pow(smoothstep(0.35, 0.80, maxf(noise_streak, curl)), 1.65)
		var contour := mask + tongue * 0.37 * smoothstep(0.0, 0.14, mask)
		var ember := smoothstep(0.37, 0.77, noise.get_noise_2dv(pixel * 1.8) * 0.5 + 0.5)
		var edge_rim := (1.0 - smoothstep(0.43, 0.72, contour)) * (0.34 + tongue * 0.66)
		var glow := Color("351415").lerp(Color("f75c20"), maxf(ember * 0.77, edge_rim))
		glow = glow.lerp(Color("ffc66f"), pow(edge_rim, 2.0))
		glow.a = smoothstep(0.33, 0.40, contour)
		return glow
	if kind == WET:
		var pockets := smoothstep(0.42, 0.69, noise.get_noise_2dv(pixel * 0.42) * 0.5 + 0.5)
		var pooled := pockets * smoothstep(0.38, 0.9, mask)
		return Color(0.18 + pooled * 0.15, 0.23 + pooled * 0.19, 0.25 + pooled * 0.24, mask)
	var fine := noise.get_noise_2dv(pixel * 3.0) * 0.5 + 0.5
	var streak := noise.get_noise_2dv(pixel.rotated(0.63) * Vector2(0.27, 1.45)) * 0.5 + 0.5
	var field := mask + ((streak - 0.5) * 0.42 + (fine - 0.5) * 0.17) * sin(mask * PI)
	var coverage := smoothstep(0.30, 0.40, field)
	var rim := 1.0 - smoothstep(0.44, 0.64, field)
	var frost := rim * lerpf(0.47, 0.94, smoothstep(0.36, 0.69, streak))
	var color := Color("c2d2d7").lerp(Color("f0f7f8"), frost)
	color.a = coverage * lerpf(0.29, 0.68, frost)
	return color


static func ground_roughness(albedo: Texture2D, kind: int) -> ImageTexture:
	var image := albedo.get_image()
	var orm := Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGB8)
	for y in image.get_height():
		for x in image.get_width():
			var color := image.get_pixel(x, y)
			var roughness := lerpf(0.31, 0.045, smoothstep(0.27, 0.42, color.b))
			if kind == ICE:
				roughness = lerpf(0.13, 0.65, smoothstep(0.78, 0.98, color.b))
			orm.set_pixel(x, y, Color(1.0, roughness, 0.0))
	orm.generate_mipmaps()
	return ImageTexture.create_from_image(orm)


static func battle_texture(cells: Dictionary, area: Rect2, frame: Transform3D, anchor: Vector3,
		cell_size: float, painted: Callable, kind := WET, water := Callable()) -> ImageTexture:
	const PIXELS_PER_CELL := 20
	var size := Vector2i((area.size * PIXELS_PER_CELL).ceil())
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.16
	var fire := kind == FIRE
	var visual_cover := is_visual(kind)
	for y in size.y:
		for x in size.x:
			var point := area.position + (Vector2(x, y) + Vector2.ONE * 0.5) / Vector2(size) * area.size
			var nearest := Vector2i(point.round())
			var world := frame * (anchor + Vector3(point.x, 0.0, point.y) * cell_size)
			var grain := Vector2(world.x, world.z)
			var wobble := noise.get_noise_2dv(point * 14.0) * 0.16
			var generated := 0.0
			var authored_wet := 0.0
			var authored_fire := 0.0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var cell := nearest + Vector2i(dx, dy)
					if not cells.has(cell): continue
					var offset := point - Vector2(cell)
					var delta := offset.abs()
					if cells[cell] and painted.is_valid():
						if int(cells[cell]) == FIRE:
							var reach := 1.0 - smoothstep(0.55, 0.92 + wobble * 0.35, maxf(delta.x, delta.y))
							authored_fire = 1.0 - (1.0 - authored_fire) * (1.0 - reach)
						else:
							var reach := 1.0 - smoothstep(0.48, 0.78 + wobble * 0.35, maxf(delta.x, delta.y))
							authored_wet = 1.0 - (1.0 - authored_wet) * (1.0 - reach)
					else:
						var phase := noise.get_noise_2dv(Vector2(cell) * 39.0) * TAU
						var radius := (0.76 if visual_cover else 0.73 if fire else 0.65)
						radius += wobble + 0.075 * sin(offset.angle() * 3.0 + phase)
						var reach := 1.0 - smoothstep(radius - (0.09 if fire else 0.17), radius + 0.05, delta.length())
						generated = 1.0 - (1.0 - generated) * (1.0 - reach)
			if authored_wet > 0.0: authored_wet *= clampf(painted.call(world, WET), 0.0, 1.0)
			if authored_fire > 0.0:
				var density: float = painted.call(world, FIRE)
				if density < 0.73:
					var border_step := cell_size * 0.085
					for offset: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
						density = maxf(density, float(painted.call(world + frame.basis * (offset * border_step), FIRE)) * 0.83)
				authored_fire *= clampf(density, 0.0, 1.0)
			var mask := maxf(maxf(authored_wet, authored_fire), generated)
			if mask > 0.0:
				if water.is_valid() and not is_finite(float(water.call(world))): continue
				var color := finish(grain, mask, kind, noise)
				if visual_cover and painted.is_valid():
					# Ground paint is already visible. Add the combat silhouette around it.
					var base := smoothstep(0.15, 0.65, float(painted.call(world, kind)))
					color.a = maxf(color.a - base, 0.0) / (1.0 - base * 0.79)
				image.set_pixel(x, y, color)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func projected_film(projection: Node3D, frame: Transform3D, width: float, map_texture: Texture2D,
		apron: float, pad_edges := false, samples := 32) -> ArrayMesh:
	var job:=ProjectedFilm.new(frame,width,map_texture,apron,pad_edges,samples)
	for y in samples:job.append_row(y,projection)
	return job.finish()


static func projected_film_budgeted(host: Node, projection: Node3D, frame: Transform3D,
		width: float, map_texture: Texture2D, apron: float, samples: int,
		preparation: RefCounted, wait: Callable, current: Callable) -> ArrayMesh:
	var started:=Time.get_ticks_usec()
	var job:=ProjectedFilm.new(frame,width,map_texture,apron,true,samples)
	preparation.finish_detail(started)
	for y in samples:
		if not await wait.call():return null
		started=Time.get_ticks_usec()
		job.append_row(y,projection)
		preparation.finish_detail(started)
	if not is_instance_valid(host) or not current.call():return null
	if not await wait.call():return null
	started=Time.get_ticks_usec()
	var result:=job.finish()
	preparation.finish_detail(started)
	return result


class ProjectedFilm extends RefCounted:
	var samples: int
	var span: float
	var width: float
	var apron: float
	var frame: Transform3D
	var inverse: Transform3D
	var image: Image
	var builder:=SurfaceTool.new()
	var has_faces:=false
	var coverage:=PackedByteArray()
	var floors: Dictionary={}

	func _init(transform:Transform3D,extent:float,texture:Texture2D,margin:float,pad:bool,resolution:int)->void:
		frame=transform;inverse=frame.affine_inverse();width=extent;apron=margin
		samples=resolution;span=width*(1.0+2.0*apron);image=texture.get_image()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		if not pad:return
		# Keep a full strip of geometry around the visible edge so a small tongue
		# or shard crossing a triangle cannot be clipped by the mesh sampler.
		coverage.resize(samples * samples)
		for py in image.get_height():
			for px in image.get_width():
				if image.get_pixel(px, py).a < 0.012: continue
				var bin_x := floori((float(px) + 0.5) * samples / image.get_width())
				var bin_y := floori((float(py) + 0.5) * samples / image.get_height())
				coverage[bin_x + bin_y * samples] = 1
		var interior := coverage.duplicate()
		for bin_y in samples:
			for bin_x in samples:
				if interior[bin_x + bin_y * samples] == 0: continue
				for y in range(maxi(0, bin_y - 1), mini(samples, bin_y + 2)):
					for x in range(maxi(0, bin_x - 1), mini(samples, bin_x + 2)):
						coverage[x + y * samples] = 1

	func append_row(y:int,projection:Node3D)->void:
		for x in samples:
			if not coverage.is_empty():
				if coverage[x + y * samples] == 0: continue
			else:
				var image_point := Vector2i((Vector2(x, y) + Vector2.ONE * 0.5) * Vector2(image.get_size()) / samples)
				if image.get_pixelv(image_point).a < 0.2: continue
			var points: PackedVector3Array = []
			var uvs: PackedVector2Array = []
			for corner: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]:
				var address:=Vector2i(x,y)+corner
				var uv := Vector2(address) / samples
				if not floors.has(address):
					var local := uv * span - Vector2.ONE * width * apron
					var hit: Dictionary = projection.floor_surface_sample(frame * Vector3(local.x, 0.0, local.y))
					floors[address]=inverse*Vector3(hit.position)+Vector3.UP*0.035 if hit.get("solid",false) else Vector3.INF
				var point:Vector3=floors[address]
				if not point.is_finite():break
				points.append(point)
				uvs.append(uv)
			if points.size() != 4: continue
			has_faces = true
			for index: int in [0, 1, 2, 0, 2, 3]:
				builder.set_uv(uvs[index])
				builder.set_normal(Vector3.UP)
				builder.add_vertex(points[index])
	func finish()->ArrayMesh:
		return builder.commit() if has_faces else null
