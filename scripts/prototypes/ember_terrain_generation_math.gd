@tool
extends RefCounted
## Deterministic map-coordinate terrain sampling. No scene, storage or UI access.
## Slope-aware ridges are an approximation inspired by de Carpentier's Swiss
## turbulence, not the proprietary NMS generator or hydraulic erosion.

const PROFILES := ["hills", "ridges", "eroded", "plains"]
const DEFAULTS := {"profile": "hills", "land_shape":"island", "seed": 7, "sea_m": 2.0, "land_m": 2.0,
	"relief_m": 6.0, "feature_m": 18.0, "shore_m": 5.0, "land_fraction": 0.72}
const PLAINS_DEFAULTS := {"flat_fraction": 0.8, "flat_size_m": 16.0,
	"micro_m": 0.0, "flat_transition_m": 2.0}
const SURFACE_DEFAULTS := {"surface_strength":0.0,"surface_scale":1.0,"surface_seed":731}
const SURFACE_MAX_BLOCKS := 32
const OPERATIONS := ["generate","detail","coverage"]
const COVERAGE_DEFAULTS := {"coverage_seed":731,"coverage_scale":1.0,"coverage_sea_m":2.0}
const ZONE_DEFAULTS := {"coverage_profile":"large","coverage_zone_m":12.0,
	"coverage_soil_amount":0.2,"coverage_stone_slope":35.0,"coverage_sand_width_m":1.5}

var parameters: Dictionary
var area_m: Rect2
var _coast: FastNoiseLite
var _terrain: FastNoiseLite
var _detail: FastNoiseLite
var _sites := {} # Derived only for this sampler/job; never part of the map.


static func parameter_error(values: Dictionary) -> String:
	if values.get("land_shape","island") not in ["island","mainland"]:return "Выберите остров или сплошную сушу."
	if values.get("terrain_sampling","legacy8") not in ["legacy8","fine16"]:return "Неизвестная точность рельефа."
	if values.get("coverage_profile","legacy") not in ["legacy","large"]:return "Выберите крупные зоны или прежний рисунок покрытий."
	for spec in [["coverage_zone_m",4.0,48.0],["coverage_soil_amount",0.0,1.0],["coverage_stone_slope",5.0,100.0],["coverage_sand_width_m",0.0,6.0]]:
		var value: Variant=values.get(spec[0],ZONE_DEFAULTS[spec[0]])
		if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(value)) or value<spec[1] or value>spec[2]:return "Параметр крупной зоны вне допустимого диапазона: "+str(spec[0])
	if values.get("terrain_operation","generate") not in OPERATIONS:return "Выберите создание рельефа, фактуру или распределение покрытий."
	var coverage_seed: Variant=values.get("coverage_seed",COVERAGE_DEFAULTS.coverage_seed)
	if typeof(coverage_seed)!=TYPE_INT or coverage_seed<0 or coverage_seed>1000000:return "Рисунок покрытий: целое число от 0 до 1000000."
	for spec in [["coverage_scale",0.5,8.0],["coverage_sea_m",0.0,16.0]]:
		var value: Variant=values.get(spec[0],COVERAGE_DEFAULTS[spec[0]])
		if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(value)) or value<spec[1] or value>spec[2]:return "Масштаб зон: 0,5–8; уровень берега для покрытий: 0–16 м."
	if values.get("profile", "") not in PROFILES: return "Выберите рисунок рельефа."
	if typeof(values.get("seed")) != TYPE_INT: return "Номер рисунка должен быть целым."
	for spec in [["surface_strength",0.0,1.0],["surface_scale",0.5,3.0]]:
		var value: Variant=values.get(spec[0],SURFACE_DEFAULTS[spec[0]])
		if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(value)) or value<spec[1] or value>spec[2]:
			return "Сила фактурности: 0–100%; масштаб деталей: 0,5–3."
	var detail_seed: Variant=values.get("surface_seed",SURFACE_DEFAULTS.surface_seed)
	if typeof(detail_seed)!=TYPE_INT or detail_seed<0 or detail_seed>1000000:return "Номер рисунка деталей: целое число от 0 до 1000000."
	# Arrays retain double precision at UI endpoints such as 0.3 and 0.9.
	var limits := {"sea_m": [0.0 if values.get("land_shape","island")=="mainland" else 0.5,16.0], "land_m": [0.25,8.0],
		"relief_m": [0.0,24.0], "feature_m": [2.0,96.0],
		"shore_m": [0.5,24.0], "land_fraction": [0.3,0.9]}
	for key in limits:
		var value = values.get(key)
		if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(value)):
			return "Параметр %s должен быть конечным числом." % key
		var range_value: Array = limits[key]
		if value < range_value[0]-0.000000001 or value > range_value[1]+0.000000001: return "Параметр %s вне допустимого диапазона." % key
	if values.profile == "plains":
		var plains_limits := {"flat_fraction": Vector2(0,1), "flat_size_m": Vector2(8,48),
			"micro_m": Vector2(0,1), "flat_transition_m": Vector2(0.5,12)}
		for key in plains_limits:
			var value: Variant = values.get(key, PLAINS_DEFAULTS[key])
			if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(value)):
				return "Параметр %s должен быть конечным числом." % key
			var limits_value: Vector2 = plains_limits[key]
			if value < limits_value.x or value > limits_value.y: return "Параметр %s вне допустимого диапазона." % key
		if values.get("flat_transition_m",PLAINS_DEFAULTS.flat_transition_m) > values.get("flat_size_m",PLAINS_DEFAULTS.flat_size_m)*0.25:
			return "Пологий переход должен быть не шире четверти размера ровного участка."
	return ""

static func surface_bounds_error(bounds: Rect2i,values: Dictionary) -> String:
	if values.get("terrain_operation","generate")!="generate" and (bounds.size.x>SURFACE_MAX_BLOCKS or bounds.size.y>SURFACE_MAX_BLOCKS):return "Для фактуры или распределения покрытий выберите область до 32×32 м."
	if (values.get("terrain_operation","generate")!="generate" or float(values.get("surface_strength",0.0))>0.0) and (bounds.size.x>SURFACE_MAX_BLOCKS or bounds.size.y>SURFACE_MAX_BLOCKS):
		return "Для фактурности выберите область до 32×32 м. При силе 0 доступен прежний размер."
	return ""


func configure(bounds_m: Rect2, values: Dictionary) -> void:
	area_m = bounds_m
	parameters = values.duplicate(true)
	_sites.clear()
	if values.profile == "plains":
		for key in PLAINS_DEFAULTS: parameters[key] = values.get(key, PLAINS_DEFAULTS[key])
	_coast = _noise(int(values.seed) + 101, 2)
	_terrain = _noise(int(values.seed) + 1009, 3 if values.profile in ["hills","plains"] else 1)
	_detail = _noise(int(values.seed) + 2003, 2)


func _noise(seed_value: int, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM if octaves > 1 else FastNoiseLite.FRACTAL_NONE
	noise.fractal_octaves = octaves
	return noise


func configure_legacy_coast(depth_cells: int, land_height: int, water_height: int, relief_cells: int, seed_value: int) -> void:
	# Compatibility recipe for the existing +Map coast preset. Keep its field,
	# rounding and initial materials intact while sharing the sampling owner.
	parameters = {"depth": depth_cells, "land": land_height, "water": water_height,
		"relief": relief_cells, "coast_range": minf(160.0, float(depth_cells) * 0.12)}
	_coast = _noise(seed_value, 2)
	_coast.frequency = 1.0 / 360.0
	_terrain = _noise(seed_value + 1009, 2)
	_terrain.frequency = 1.0 / 192.0


func legacy_coast_height(point_cells: Vector2, height_limit: int) -> int:
	var shoreline := float(parameters.depth) * 0.42 + _coast.get_noise_2d(point_cells.x, 0.0) * float(parameters.coast_range)
	var blend := clampf((point_cells.y - shoreline + 64.0) / 128.0, 0.0, 1.0)
	blend = blend * blend * (3.0 - 2.0 * blend)
	var rolling := _terrain.get_noise_2dv(point_cells) * float(parameters.relief) * blend
	var raw := lerpf(float(parameters.water - 8), float(parameters.land), blend) + rolling
	return clampi(roundi(raw / 4.0) * 4, 4, height_limit)


func height_m(point_m: Vector2) -> float:
	if parameters.get("land_shape","island")=="mainland":
		var local_form: float = _plains_height(point_m) if parameters.profile=="plains" else float(parameters.relief_m)*_landform(point_m/float(parameters.feature_m))
		return float(parameters.sea_m)+float(parameters.land_m)+local_form
	var feature := float(parameters.feature_m)
	var radius := area_m.size * (0.5 * float(parameters.land_fraction))
	var relative := (point_m - area_m.get_center()) / radius
	var coast_variation := _coast.get_noise_2dv(point_m / (feature * 1.8)) * 0.12
	var coast_distance := (1.0 - relative.length() - coast_variation) * minf(radius.x, radius.y)
	var shore := float(parameters.shore_m)
	var land_weight := smoothstep(0.0, shore, coast_distance)
	var bottom_weight := smoothstep(-shore, 0.0, coast_distance)
	var bottom_m := minf(2.0, float(parameters.sea_m) - 0.25)
	if parameters.profile == "plains":
		return float(parameters.sea_m) - bottom_m * (1.0 - bottom_weight) + land_weight * (
			float(parameters.land_m) + _plains_height(point_m))
	var form := _landform(point_m / feature)
	return float(parameters.sea_m) - bottom_m * (1.0 - bottom_weight) + land_weight * (
		float(parameters.land_m) + float(parameters.relief_m) * form)


func _site(key: Vector2i) -> Dictionary:
	if _sites.has(key): return _sites[key]
	# Stable integer-coordinate seeds, not a global RNG or a square height texture.
	var seed_value := int(parameters.seed)
	var jitter := Vector2(_site_random(key,seed_value+3011),_site_random(key,seed_value+4001))-Vector2.ONE*0.5
	var point := (Vector2(key)+Vector2.ONE*0.5+jitter*0.5)*float(parameters.flat_size_m)
	var height := clampf(0.5+0.5*_terrain.get_noise_2dv(point/float(parameters.feature_m)),0,1)*float(parameters.relief_m)
	var value := {"key":key,"point":point,"height":height,"flat":_site_random(key,seed_value+5003) < float(parameters.flat_fraction)}
	_sites[key] = value
	return value


static func _site_random(key: Vector2i, seed_value: int) -> float:
	return float(hash(Vector3i(key.x,key.y,seed_value)) & 0x7fffffff)/2147483648.0


func _plains_height(point: Vector2) -> float:
	var smooth_height := clampf(0.5+0.5*_terrain.get_noise_2dv(point/float(parameters.feature_m)),0,1)*float(parameters.relief_m)
	var height := smooth_height
	if float(parameters.flat_fraction) > 0:
		var at := Vector2i((point/float(parameters.flat_size_m)).floor())
		var nearest := {}; var closest := INF
		for z in range(-1,2):
			for x in range(-1,2):
				var site := _site(at+Vector2i(x,z))
				var distance := point.distance_squared_to(site.point)
				if distance < closest:
					nearest = site; closest = distance
		if nearest.flat:
			# The closest cell edge can belong to a site other than the second
			# nearest. Taking the minimum of the neighbouring bisectors avoids
			# jumps when those competitors swap order inside the same cell.
			var edge := INF
			var nearest_key: Vector2i = nearest.key
			for z in range(-2,3):
				for x in range(-2,3):
					if x == 0 and z == 0: continue
					var other := _site(nearest_key+Vector2i(x,z))
					var spacing: float = nearest.point.distance_to(other.point)
					var distance := (point.distance_squared_to(other.point)-closest)/(2.0*spacing)
					edge = minf(edge,distance)
			# The influence vanishes at cell boundaries from either side.
			var weight := smoothstep(0.0,float(parameters.flat_transition_m),edge)
			height = lerpf(smooth_height,float(nearest.height),weight)
	return height+_detail.get_noise_2dv(point/1.5)*float(parameters.micro_m)


func _landform(point: Vector2) -> float:
	if parameters.profile == "hills":
		return clampf(0.5 + 0.5 * _terrain.get_noise_2dv(point), 0.0, 1.0)
	var sum := 0.0
	var amplitude := 1.0
	var frequency := 1.0
	var normalizer := 0.0
	var warp := Vector2.ZERO
	for octave in 3:
		var at := (point + warp * 0.18) * frequency + Vector2.ONE * float(octave * 17)
		var value := _terrain.get_noise_2dv(at)
		var ridge := 1.0 - absf(value)
		sum += amplitude * ridge * ridge
		normalizer += amplitude
		if parameters.profile == "eroded":
			# Finite differences in noise coordinates keep the sampler independent
			# of terrain resolution and section boundaries.
			var h := 0.15
			var gradient := Vector2(
				_terrain.get_noise_2dv(at + Vector2(h, 0)) - _terrain.get_noise_2dv(at - Vector2(h, 0)),
				_terrain.get_noise_2dv(at + Vector2(0, h)) - _terrain.get_noise_2dv(at - Vector2(0, h))) / (2.0 * h)
			warp += amplitude * gradient * -value
			amplitude *= 0.5 * clampf(sum, 0.15, 1.0)
		else:
			amplitude *= 0.5
		frequency *= 1.92
	var detail := _detail.get_noise_2dv(point * 3.0) * 0.04
	return clampf(sum / normalizer + detail, 0.0, 1.0)
