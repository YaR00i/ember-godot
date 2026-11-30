@tool
extends Resource
## Authoring intentions stored in the map's scene metadata. Applied terrain
## remains owned by EmberTerrainPilotResource; gameplay never runs this plan.
const Math = preload("res://scripts/prototypes/ember_terrain_generation_math.gd")
const Influence = preload("res://scripts/prototypes/ember_terrain_plan_math.gd")
const META := &"_ember_terrain_plan"
const LEVEL_META := &"_ember_construction_level"
const LEVEL_PAVING_LIFT := 0.075
const CURB_STYLES := ["limestone", "granite", "none"]
const CURB_DEFAULT := "limestone"
const RING_CURB_MAX_OFFSET := 0.25
const VERSION := 13
const GROVE_MEMBER_META := &"_ember_grove_member"
const GROVE_GROUP_META := &"_ember_grove_group"
const MAX_GROVE_MEMBERS := 256
const MEMBERS_PER_SECTION:=64
const SECTION_M:=int(float(Influence.Sections.CELLS)/16)
const MAX_WORLD_M:=Influence.MAX_WORLD_M

static func region_member_limit(bounds:Rect2i)->int:
	return maxi(1,ceili(float(bounds.size.x*bounds.size.y)/(SECTION_M*SECTION_M)))*MEMBERS_PER_SECTION

func member_limit(extent:=Vector2i.ZERO)->int:
	# With no map attached (read/save), derive the envelope from existing regions.
	if extent==Vector2i.ZERO:
		for region:Dictionary in regions:
			if region.get("bounds") is Rect2i:extent=extent.max(region.bounds.end)
	extent=extent.clamp(Vector2i.ZERO,Vector2i.ONE*MAX_WORLD_M)
	return maxi(MAX_GROVE_MEMBERS,ceili(float(extent.x)/SECTION_M)*ceili(float(extent.y)/SECTION_M)*MEMBERS_PER_SECTION)
const MAX_REGIONS := 256
@export var schema_version := 1 # Older scenes omitted the default v1 value.
@export var regions: Array[Dictionary] = []
@export_storage var patches: Array[Dictionary] = [] # Local editor provenance, stripped at export.
@export_storage var object_layers: Dictionary = {} # IDs/protection only; scene instances own geometry.
@export_storage var paint_locks: Dictionary = {} # Sparse 64x64-cell bitmaps; editor-only manual paint protection.
const PAINT_TILE := 64
const PAINT_BYTES := 512
const MAX_PATCHES := 256
const PATCH_CHANNELS := {"before": TYPE_PACKED_INT32_ARRAY, "after": TYPE_PACKED_INT32_ARRAY,
	"before_caps": TYPE_PACKED_BYTE_ARRAY, "after_caps": TYPE_PACKED_BYTE_ARRAY,
	"tops": TYPE_PACKED_BYTE_ARRAY, "bases": TYPE_PACKED_BYTE_ARRAY,
	"waters": TYPE_PACKED_INT32_ARRAY, "colors": TYPE_PACKED_BYTE_ARRAY,
	"affected": TYPE_PACKED_BYTE_ARRAY, "protected": TYPE_PACKED_BYTE_ARRAY,
	"before_tops": TYPE_PACKED_BYTE_ARRAY, "before_bases": TYPE_PACKED_BYTE_ARRAY,
	"before_waters": TYPE_PACKED_INT32_ARRAY, "before_colors": TYPE_PACKED_BYTE_ARRAY}
const V3_CHANNELS := ["before_tops","before_bases","before_waters","before_colors"]


static func _free_gates_valid(region: Dictionary) -> bool:
	if region.get("kind") != "construction" or not region.get("free_placement", false): return false
	var gates: Variant = region.free_gates
	var outline: Variant = region.get("plot_outline_m", PackedVector2Array())
	if not gates is Array or gates.size() > 12 or not outline is PackedVector2Array: return false
	var edge_count: int = outline.size() if not outline.is_empty() else 4
	for gate: Variant in gates:
		if not gate is Dictionary: return false
		var edge: Variant = gate.get("edge")
		var fraction: Variant = gate.get("fraction")
		if not edge is int or edge < 0 or edge >= edge_count: return false
		if not (fraction is float or fraction is int) or not (fraction > 0.0 and fraction < 1.0): return false
	if not region.get("plot_frame") is Transform2D or not region.get("plot_size_m") is Vector2i:
		return false
	return not Influence.free_fence_layout(region, Influence.STREET_GATE_WIDTH_M * 0.5 + 0.16).has("error")


static func _river_sections_valid(region: Dictionary) -> bool:
	var water: Variant = region.get("native_water", {})
	var points: Variant = region.get("points_m")
	if not water is Dictionary or not points is PackedVector2Array: return false
	var fit: Variant = water.get("bank_fit", PackedVector2Array())
	if not fit is PackedVector2Array or fit.size() > 200: return false
	var last := Vector2(0.0, INF)
	for knot: Vector2 in fit:
		if not knot.is_finite() or knot.x <= last.x or knot.x >= 1.0 or knot.y > last.y: return false
		last = knot
	for field in ["point_depths", "point_shores"]:
		var values: Variant = water.get(field, {})
		if not values is Dictionary: return false
		var minimum := 0.25 if field == "point_depths" else 0.5
		for index: Variant in values:
			if not index is int or index < 0 or index >= points.size(): return false
			var value: Variant = values[index]
			if not (value is float or value is int) or not (float(value) >= minimum and float(value) <= 8.0):
				return false
	return true


static func read(node: Node) -> Variant:
	return node.get_meta(META) if is_instance_valid(node) and node.has_meta(META) else null

static func storage_path(scene_path:String,map_path:String)->String:
	# One existing Plan Resource per scene/Map. A Save As gets its own file,
	# so editing a temporary map copy cannot overwrite the author's plan.
	return scene_path.get_basename()+"_"+map_path.replace("/","_").validate_filename()+"_plan.res"

func working_copy() -> Resource:
	var result := get_script().new() as Resource
	result.schema_version = schema_version
	result.regions.assign(regions.duplicate(true))
	result.patches.assign(patches.duplicate(true))
	result.object_layers = object_layers.duplicate(true)
	result.paint_locks = paint_locks.duplicate(true)
	return result

func data() -> Dictionary: return {"version": schema_version, "regions": regions.duplicate(true), "patches": patches.duplicate(true), "object_layers":object_layers.duplicate(true),"paint_locks":paint_locks.duplicate(true)}

static func from_data(value: Variant) -> Resource:
	if not value is Dictionary or value.get("version") not in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, VERSION] or not value.get("regions") is Array or not value.get("patches", []) is Array or not value.get("object_layers",{}) is Dictionary or not value.get("paint_locks",{}) is Dictionary: return null
	for region in value.regions:
		if not region is Dictionary: return null
	var result := load("res://scripts/ember_terrain_plan_resource.gd").new() as Resource
	result.schema_version = value.version
	result.regions.assign(value.regions.duplicate(true))
	for patch in value.get("patches", []):
		if not patch is Dictionary: return null
	result.patches.assign(value.get("patches", []).duplicate(true))
	result.object_layers = value.get("object_layers",{}).duplicate(true)
	result.paint_locks = value.get("paint_locks",{}).duplicate(true)
	return result if result.validation_errors().is_empty() else null

static func same(a: Variant, b: Variant) -> bool:
	if a == null or b == null: return a == b
	if a == b: return true
	return a is Resource and b is Resource and a.get_script() == b.get_script() and a.has_method("data") and a.data() == b.data()

func validation_errors(extent := Vector2i.ZERO) -> Array[String]:
	var errors: Array[String] = []
	if schema_version < 1 or schema_version > VERSION: errors.append("Неподдерживаемая версия плана областей.")
	if not paint_locks.is_empty() and schema_version<10:errors.append("Защита ручной покраски требует план версии 10.")
	var paint_axis:=int(float(MAX_WORLD_M*16)/PAINT_TILE)
	if paint_locks.size()>paint_axis*paint_axis:errors.append("Слишком большой слой защиты покраски.")
	for key in paint_locks:
		if not key is Vector2i or key.x<0 or key.y<0 or key.x>=paint_axis or key.y>=paint_axis or not paint_locks[key] is PackedByteArray or paint_locks[key].size()!=PAINT_BYTES:
			errors.append("Некорректная плитка защиты покраски.");continue
		if extent!=Vector2i.ZERO:
			var tile:=Rect2i(key*PAINT_TILE,Vector2i.ONE*PAINT_TILE)
			if not Rect2i(Vector2i.ZERO,extent*16).encloses(tile):
				for bit in PAINT_TILE*PAINT_TILE:
					if paint_locks[key][int(float(bit)/8)]&(1<<(bit%8)) and not Rect2i(Vector2i.ZERO,extent*16).has_point(tile.position+Vector2i(bit%PAINT_TILE,int(float(bit)/PAINT_TILE))):
						errors.append("Защита покраски выходит за границы карты.");break
	if schema_version < 7 and not object_layers.is_empty(): errors.append("Рощи требуют план версии 7.")
	if schema_version == 1 and not patches.is_empty(): errors.append("Локальные слои требуют план версии 2.")
	if regions.size() > MAX_REGIONS: errors.append("Слишком много областей в плане.")
	var ids := {}
	var joined_ends := {}
	var paired_branches := {}
	for region in regions:
		if region.has("closed_loop") and (region.get("kind") != "road" or region.closed_loop != true
				or region.has("corner_radii_m") or region.has("road_join") or region.has("support_placement_id")):
			errors.append("Некорректный профиль кольцевой улицы.")
		if region.has("road_structure"):
			var structure: Variant = region.road_structure
			if region.get("kind") != "road" or not structure is Dictionary \
					or not structure.get("span", false) is bool or not structure.get("auto_arch", true) is bool \
					or not structure.get("arch_count", 1) is int or structure.get("arch_count", 1) not in range(1, 9) \
					or structure.get("finish", 2) not in [1, 2, 5, 6, 11] \
					or not structure.get("openings", []) is Array:
				errors.append("Некорректная опора дороги.")
			else:
				for opening in structure.get("openings", []):
					if not opening is Vector2 or not opening.is_finite() or opening.x <= 0 or opening.x >= 1 or opening.y < 1.5:
						errors.append("Некорректный проём в опоре дороги.")
						break
		if region.has("road_widths_m") and (region.get("kind") != "road" or region.has("wall_join")
				or region.has("support_placement_id") or not Influence.point_widths_valid(
					region.road_widths_m, region.get("points_m"), 1.5, 16.0)):
			errors.append("Некорректная ширина точек дороги.")
		if region.has("road_lift_m"):
			var lifts: Variant = region.road_lift_m
			if region.get("kind") != "road" or not lifts is PackedFloat32Array \
					or not region.get("points_m") is PackedVector2Array or lifts.size() != region.points_m.size() \
					or region.get("closed_loop", false) or region.has("wall_join") or region.has("bank_guide"):
				errors.append("Некорректный профиль высот дороги.")
			else:
				for lift in lifts:
					if not is_finite(lift) or lift < 0.0 or lift > 12.0:
						errors.append("Подъём точки дороги должен быть от 0 до 12 м.")
						break
		if region.has("wall_join"):
			var wall: Variant = region.wall_join
			if (region.get("kind") != "road" or not wall is Dictionary or not wall.get("host") is String
					or wall.host.is_empty() or wall.get("side") not in [-1,1,-1.0,1.0]
					or region.has("road_join") or region.has("road_end_join")):
				errors.append("Некорректная привязка улицы к подпорной стене.")
		if region.has("bank_guide"):
			var bank: Variant = region.bank_guide
			if region.get("kind") != "road" or not bank is Dictionary \
					or Influence.path_error(bank.get("points_m"), extent) != "" \
					or not (bank.get("gap_m") is float or bank.get("gap_m") is int) \
					or not (float(bank.gap_m) >= Influence.MIN_BANK_GAP and float(bank.gap_m) <= Influence.MAX_BANK_GAP) \
					or (bank.has("gap_profile_m") and not Influence.point_widths_valid(bank.gap_profile_m,
						bank.points_m, 5.0, Influence.MAX_BANK_GAP)) \
					or not bank.get("corner_radii_m") is PackedFloat32Array \
					or not Influence.road_corner_error({"points_m": bank.points_m, "corner_radii_m": bank.corner_radii_m,
						"parameters": {"width_m": 1.0}}).is_empty():
				errors.append("Некорректная направляющая береговых улиц.")
		if region.has("road_end_join"):
			var end_join: Variant = region.road_end_join
			if region.get("kind") != "road" or region.has("road_join") or region.has("support_placement_id") \
					or not end_join is Dictionary or not end_join.get("host") is String or not end_join.get("end") is int or end_join.end not in [0, 1]:
				errors.append("Некорректный стык конца улицы.")
			elif not ids.has(end_join.host):
				errors.append("Сначала укажите исходную улицу выше её продолжения.")
			else:
				var host: Dictionary = regions[index_of(end_join.host)]
				var key := [end_join.host, end_join.end]
				if host.get("kind") != "road" or host.has("support_placement_id") or host.get("closed_loop", false) \
						or (region.get("enabled", true) and (not host.get("enabled", true) or joined_ends.has(key))) \
						or (end_join.end == 0 and (host.has("road_join") or host.has("road_end_join"))) \
						or (end_join.end == 1 and host.has("road_finish_join")):
					errors.append("Для продолжения нужен свободный конец включённой улицы.")
				elif Influence.path_error(host.get("points_m")).is_empty() and Influence.path_error(region.get("points_m"), extent, region.get("closed_loop", false) == true).is_empty():
					if not region.points_m[0].is_equal_approx(host.points_m[0 if end_join.end == 0 else -1]):
						errors.append("Продолжение должно начинаться в точке стыка.")
				if region.get("enabled", true): joined_ends[key] = true
		if region.has("road_finish_join"):
			var finish: Variant = region.road_finish_join
			if region.get("kind") != "road" or region.get("closed_loop", false) or region.has("support_placement_id") or not finish is Dictionary \
					or not finish.get("host") is String or not ids.has(finish.host) \
					or not (finish.get("fraction") is float or finish.get("fraction") is int) \
					or not (float(finish.fraction) >= 0.0 and float(finish.fraction) <= 1.0):
				errors.append("Некорректный стык конца ответвления.")
			else:
				var host: Dictionary = regions[index_of(finish.host)]
				var points: Variant = region.get("points_m")
				if finish.fraction in [0.0, 1.0] and region.get("enabled", true):
					var end := int(finish.fraction)
					var key := [finish.host, end]
					if joined_ends.has(key) or (end == 0 and (host.has("road_join") or host.has("road_end_join"))) \
							or (end == 1 and host.has("road_finish_join")):
						errors.append("Конец принимающей улицы уже занят.")
					joined_ends[key] = true
				if host.get("kind") != "road" or host.has("support_placement_id") \
						or (region.get("enabled", true) and not host.get("enabled", true)):
					errors.append("Концу ответвления нужна включённая дорога.")
				elif Influence.path_error(points).is_empty() and Influence.path_error(host.get("points_m"), Vector2i.ZERO, host.get("closed_loop", false)).is_empty():
					if not points[-1].is_equal_approx(Influence.road_branch_frame(host, finish.fraction).origin):
						errors.append("Конец ответвления должен совпадать с точкой стыка.")
		if region.has("ring_curb_offset_m"):
			var offset: Variant = region.ring_curb_offset_m
			if region.get("kind") != "road" or not region.get("closed_loop", false) \
					or not (offset is float or offset is int) or not is_finite(offset) or absf(offset) > RING_CURB_MAX_OFFSET:
				errors.append("Некорректный сдвиг бордюра на въездах в кольцо.")
		if region.has("curb_style") and (region.get("kind") != "road" or region.curb_style not in CURB_STYLES):
			errors.append("Выберите допустимый бордюр для дороги.")
		if region.has("corner_radii_m"):
			if region.get("kind") != "road" or not region.get("parameters") is Dictionary or not region.parameters.has("width_m"):
				errors.append("Радиусы углов относятся к дороге с указанной шириной.")
			else:
				var corner_error := Influence.road_corner_error(region)
				if not corner_error.is_empty(): errors.append(corner_error)
		if region.has("road_join"):
			var join: Variant = region.road_join
			if region.get("kind") != "road" or region.has("support_placement_id") or not join is Dictionary or not join.get("host") is String or not (join.get("fraction") is float or join.get("fraction") is int) or not (float(join.fraction) > 0.0 and float(join.fraction) < 1.0):
				errors.append("Некорректная привязка ответвления.")
			elif not ids.has(join.host):
				errors.append("Сначала укажите главную дорогу выше ответвления в плане.")
			else:
				var host: Dictionary = regions[index_of(join.host)]
				if host.get("kind") != "road" or host.has("support_placement_id") or host.has("road_join") or (region.get("enabled", true) and not host.get("enabled", true)):
					errors.append("Ответвлению нужна включённая главная дорога. Сначала отключите или удалите ответвление.")
				if join.has("opposite"):
					if not join.opposite is String or not ids.has(join.opposite):
						errors.append("Для перекрёстка нужна существующая встречная ветка.")
					else:
						var branch: Dictionary = regions[index_of(join.opposite)]
						var source: Variant = branch.get("road_join", {})
						var points: Variant = region.get("points_m")
						var source_points: Variant = branch.get("points_m")
						if not source is Dictionary or source.get("host") != join.host or source.has("opposite") \
								or source.get("fraction") != join.fraction or not points is PackedVector2Array \
								or not source_points is PackedVector2Array or points.is_empty() or source_points.is_empty() \
								or not points[0].is_equal_approx(source_points[0]) \
								or (region.get("enabled", true) and (not branch.get("enabled", true) or paired_branches.has(join.opposite))):
							errors.append("Ветки перекрёстка должны делить одну точку на главной улице.")
						if region.get("enabled", true): paired_branches[join.opposite] = true
		if region.has("bridge_over_gap") and (not region.has("support_placement_id") or not region.bridge_over_gap is bool):
			errors.append("Мост через разрыв требует дороги с выбранной опорой.")
		if region.has("bridge_rise_m"):
			var rise: Variant = region.bridge_rise_m
			if not region.get("bridge_over_gap", false) or not (rise is float or rise is int) or not is_finite(float(rise)) or float(rise) < 0.0 or float(rise) > 4.0:
				errors.append("Подъём дуги моста должен быть от 0 до 4 м.")
		if region.has("bridge_supports") and (not region.get("bridge_over_gap", false) or region.bridge_supports not in ["none", "wood", "stone", "arch"]):
			errors.append("Выберите известный вид опор моста.")
		if region.has("bridge_plank_roughness"):
			var roughness: Variant = region.bridge_plank_roughness
			if not region.get("bridge_over_gap", false) or not (roughness is float or roughness is int) or not (float(roughness) >= 0.0 and float(roughness) <= 1.0):
				errors.append("Неровность досок моста должна быть от 0 до 100%.")
		if region.has("bridge_railing") and (not region.get("bridge_over_gap", false) or region.bridge_railing not in ["stone", "lattice"]):
			errors.append("Выберите каменные или решётчатые перила моста.")
		if region.has("support_placement_id") and (region.get("kind") != "road" or not region.support_placement_id is String or region.support_placement_id.is_empty()):
			errors.append("Привязка к уступу требует идентификатор опоры дороги.")
		if not region.get("id") is String or region.id.is_empty() or ids.has(region.id):
			errors.append("Идентификатор области отсутствует или повторяется."); continue
		ids[region.id] = true
		if not region.get("name") is String or region.name.strip_edges().is_empty() or region.name.length() > 120:
			errors.append("Назовите область: от 1 до 120 символов.")
		var bounds: Variant = region.get("bounds")
		if not bounds is Rect2i or not bounds.has_area() or bounds.position.x < 0 or bounds.position.y < 0 or bounds.end.x > MAX_WORLD_M or bounds.end.y > MAX_WORLD_M:
			errors.append("Границы области должны находиться в пределах карты.")
		elif extent != Vector2i.ZERO and not Rect2i(Vector2i.ZERO, extent).encloses(bounds): errors.append("Область выходит за границу карты.")
		if region.has("plot_frame") or region.has("plot_size_m"):
			var frame: Variant = region.get("plot_frame")
			var size: Variant = region.get("plot_size_m")
			var outline: Variant = region.get("plot_outline_m", PackedVector2Array())
			if region.get("kind") != "construction" or not frame is Transform2D or not frame.is_finite() \
					or not size is Vector2i or size.x < 1 or size.y < 1 or size.x > MAX_WORLD_M or size.y > MAX_WORLD_M:
				errors.append("У локальной сетки участка должны быть положение и размер в метрах.")
			elif region.has("plot_outline_m") and (not region.get("free_placement", false) or not outline is PackedVector2Array
					or not Influence.plot_outline_error(outline).is_empty()):
				errors.append("Свободный контур участка должен содержать корректные точки локальной сетки.")
			elif not frame.x.is_normalized() or not frame.y.is_equal_approx(frame.x.orthogonal() * -1.0) \
					or bounds != Influence.plot_bounds(frame, size, outline):
				errors.append("Локальная сетка участка должна сохранять метровый шаг и прямой угол.")
		elif region.has("plot_outline_m"):
			errors.append("Свободному контуру нужна локальная сетка участка.")
		if region.has("entrance_edge"):
			var edge: Variant = region.entrance_edge
			var outline: Variant = region.get("plot_outline_m", PackedVector2Array())
			var count: int = outline.size() if outline is PackedVector2Array and not outline.is_empty() else 4
			if region.get("kind") != "construction" or not region.get("free_placement", false) \
					or not edge is int or edge < 0 or edge >= count:
				errors.append("Выберите сторону свободного участка для входа.")
		if region.has("entrance_fraction"):
			var entrance: Variant = region.entrance_fraction
			if region.get("kind") != "construction" or not (entrance is float or entrance is int) \
					or not (float(entrance) > 0.0 and float(entrance) < 1.0):
				errors.append("Вход должен находиться внутри передней границы участка.")
		if region.has("free_gates") and not _free_gates_valid(region):
			errors.append("Для калиток нужны свободный участок и места вдали от углов и соседних калиток.")
		if not region.get("parameters") is Dictionary: errors.append("Нет параметров рельефа области.")
		else:
			var kind: Variant = region.get("kind", "generation")
			if kind not in ["generation", "plateau", "lake", "river", "mountain", "road", "grove", "placement", "coast", "construction"]: errors.append("Неизвестный тип области.")
			if kind == "construction" and (schema_version < 13 or not region.parameters.is_empty()): errors.append("Строительный участок требует план версии 13 без настроек рельефа.")
			if region.get("kind", "generation") == "plateau" and schema_version < 2: errors.append("Плато требует план версии 2.")
			if kind == "coast" and schema_version < 12: errors.append("Область моря требует план версии 12.")
			if kind == "lake" and schema_version < 3: errors.append("Озеро требует план версии 3.")
			if kind == "river" and schema_version < 4: errors.append("Русло требует план версии 4.")
			if kind == "mountain" and schema_version < 5: errors.append("Гора требует план версии 5.")
			if kind == "road" and schema_version < 6: errors.append("Дорога требует план версии 6.")
			if kind == "grove" and schema_version < 7: errors.append("Роща требует план версии 7.")
			if kind == "placement" and schema_version < 8: errors.append("Общая расстановка требует план версии 8.")
			if schema_version<11 and region.get("parameters",{}).get("land_shape","island")=="mainland":errors.append("Сплошная суша требует план версии 11.")
			if schema_version<11:
				for key in ["terrain_sampling","mountain_shape","shape_seed"]:
					if region.get("parameters",{}).has(key):errors.append("Точная форма рельефа требует план версии 11.")
			if kind=="generation" and region.get("parameters",{}).has("terrain_operation") and schema_version<9:errors.append("Раздельные действия рельефа, фактуры и покрытий требуют план версии 9.")
			if kind=="generation" and region.get("parameters",{}).has("coverage_profile") and schema_version<10:errors.append("Крупные зоны покрытий требуют план версии 10.")
			if kind=="generation" and schema_version<10:
				for key in Math.ZONE_DEFAULTS:
					if key!="coverage_profile" and region.parameters.has(key):errors.append("Настройки крупных зон требуют план версии 10.");break
			if typeof(region.get("enabled", true)) != TYPE_BOOL: errors.append("Некорректное включение области.")
			var error := ""
			if kind in ["plateau","lake","river","mountain","road","grove","placement","coast"]:
				error = Influence.parameter_error(region.parameters,kind)
			elif kind == "generation":
				error = Math.parameter_error(region.parameters)
			if not error.is_empty(): errors.append(error)
			elif kind=="generation" and bounds is Rect2i:
				error=Math.surface_bounds_error(bounds,region.parameters)
				if not error.is_empty():errors.append(error)
			elif kind == "lake" and bounds is Rect2i:
				error = Influence.lake_bounds_error(bounds,region.parameters)
				if not error.is_empty(): errors.append(error)
			elif kind == "mountain" and bounds is Rect2i:
				error = Influence.mountain_bounds_error(bounds,region.parameters)
				if not error.is_empty(): errors.append(error)
			if kind in ["river","road","coast"]:
				var loop: bool = kind == "road" and region.get("closed_loop", false) == true
				error = Influence.path_error(region.get("points_m"), extent, loop)
				if loop and error.is_empty() and Influence.parameter_error(region.parameters, kind).is_empty():
					error = Influence.road_ring_error(region, extent)
				if not error.is_empty(): errors.append(error)
				elif bounds is Rect2i:
					for point in region.points_m:
						if not Rect2(bounds).has_point(point): errors.append("Границы не охватывают линию."); break
			if kind == "river" and not _river_sections_valid(region):
				errors.append("Глубина и откос должны быть в допустимых пределах и ссылаться на точки русла.")
	if patches.size() > MAX_PATCHES: errors.append("Слишком большой локальный слой; уменьшите области.")
	var count := 0; var placement_ids := {}
	for region_id in object_layers:
		var members: Variant = object_layers[region_id]
		if not region_id is String or region_id.is_empty() or not members is Array: errors.append("Повреждён список деревьев рощи."); continue
		var slots := {}
		for member in members:
			count += 1
			if not member is Dictionary or not member.get("id") is String or member.id.is_empty() or placement_ids.has(member.id) or not member.get("slot") is String or slots.has(member.slot) or not member.get("expected") is Dictionary or typeof(member.get("protected",false)) != TYPE_BOOL:
				errors.append("Повреждён экземпляр рощи."); continue
			placement_ids[member.id] = true; slots[member.slot] = true
			var expected: Dictionary = member.expected
			if typeof(expected.get("signature_version",1))!=TYPE_INT or expected.get("signature_version",1) not in [1,2]:errors.append("Неизвестная версия исходного следа объекта.")
			if not expected.get("transform") is Transform3D or not expected.transform.is_finite() or not expected.get("signature") is String or not expected.get("parent") is String or not expected.get("name") is String:
				errors.append("Повреждён исходный след дерева.")
	if count > member_limit(extent): errors.append("Превышен бюджет расстановки созданной карты: %d объектов."%member_limit(extent))
	var seen := {}
	for patch in patches:
		var rect: Variant = patch.get("rect")
		if not rect is Rect2i or not rect.has_area() or rect.size.x > 64 or rect.size.y > 64 or rect.position.x < 0 or rect.position.y < 0 or rect.end.x > MAX_WORLD_M*16 or rect.end.y > MAX_WORLD_M*16:
			errors.append("Повреждены границы локального слоя."); continue
		if seen.has(rect.position): errors.append("Локальный слой повторяется.")
		if rect.position.x % 64 != 0 or rect.position.y % 64 != 0: errors.append("Локальный слой не выровнен по сетке.")
		seen[rect.position] = true
		if extent != Vector2i.ZERO and not Rect2i(Vector2i.ZERO, extent * 16).encloses(rect): errors.append("Локальный слой выходит за карту.")
		for channel in PATCH_CHANNELS:
			if schema_version < 3 and channel in V3_CHANNELS: continue
			if typeof(patch.get(channel)) != PATCH_CHANNELS[channel] or patch[channel].size() != rect.size.x * rect.size.y:
				errors.append("Повреждены данные локального слоя."); break
		if not patch.get("sides", {}) is Dictionary: errors.append("Повреждены покрытия локального слоя.")
		for name in ["sides","before_sides"]:
			if not patch.get(name,{}) is Dictionary: continue
			for key in patch.get(name,{}):
				if typeof(key) != TYPE_INT or key < 0 or key >= rect.size.x*rect.size.y or not patch[name][key] is Dictionary:
					errors.append("Повреждены записи покрытия локального слоя."); break
		if schema_version >= 3:
			if not patch.get("before_sides", {}) is Dictionary or not patch.get("flows", {}) is Dictionary or (schema_version >= 4 and not patch.get("before_flows") is Dictionary):
				errors.append("Повреждены исходные покрытия или течение локального слоя.")
			else:
				if schema_version >= 4:
					if patch.before_flows.size() != patch.flows.size(): errors.append("Повреждён исходный след течения.")
					for key in patch.flows:
						if not patch.before_flows.has(key): errors.append("Нет исходного течения блока."); break
				for channel in ["flows","before_flows"]:
					for key in patch.get(channel, {}):
						var flow: Variant = patch[channel][key]
						if not key is Vector2i or not rect.has_point(key*16) or not flow is Vector2 or not is_finite(flow.x) or not is_finite(flow.y) or flow.length_squared() > 1.0001:
							errors.append("Повреждено течение локального слоя."); break
	return errors

func index_of(id: String) -> int:
	for i in regions.size():
		if regions[i].get("id") == id: return i
	return -1

func overlaps(id: String) -> PackedStringArray:
	var result := PackedStringArray()
	var index := index_of(id)
	if index < 0: return result
	for region in regions:
		if region.id != id and regions[index].bounds.intersects(region.bounds): result.append(region.name)
	return result

func translated(offset_m: Vector2i) -> Resource:
	var result := working_copy()
	result.paint_locks={}
	var shifted_locks: Dictionary={}
	for key: Vector2i in paint_locks:
		var mask: PackedByteArray=paint_locks[key]
		for bit in PAINT_TILE*PAINT_TILE:
			if mask[int(float(bit)/8)]&(1<<(bit%8)):_write_paint_lock(shifted_locks,key*PAINT_TILE+Vector2i(bit%PAINT_TILE,int(float(bit)/PAINT_TILE))+offset_m*16,true)
	result.paint_locks=shifted_locks
	for region: Dictionary in result.regions:
		if region.has("plot_frame"):
			var frame: Transform2D = region.plot_frame
			frame.origin += Vector2(offset_m)
			region.plot_frame = frame
			region.bounds = Influence.plot_bounds(frame, region.plot_size_m, region.get("plot_outline_m", PackedVector2Array()))
		else:
			region.bounds = Rect2i(region.bounds.position + offset_m, region.bounds.size)
		if Influence.plan_is_path(region):
			var shifted_points := PackedVector2Array()
			for point in region.points_m: shifted_points.append(point+Vector2(offset_m))
			region.points_m = shifted_points
	for patch: Dictionary in result.patches:
		patch.rect = Rect2i(patch.rect.position + offset_m * 16, patch.rect.size)
		for channel in ["flows","before_flows"]:
			var shifted := {}
			for key in patch.get(channel,{}): shifted[key+offset_m] = patch[channel][key]
			if patch.has(channel): patch[channel] = shifted
	for members in result.object_layers.values():
		for member: Dictionary in members:
			var transform: Transform3D = member.expected.transform
			transform.origin += Vector3(offset_m.x*16,0,offset_m.y*16)
			member.expected.transform = transform
	return result

static func paint_locked(locks: Dictionary,cell: Vector2i) -> bool:
	var key:=Vector2i(int(float(cell.x)/PAINT_TILE),int(float(cell.y)/PAINT_TILE))
	if not locks.has(key):return false
	var bit:=posmod(cell.x,PAINT_TILE)+posmod(cell.y,PAINT_TILE)*PAINT_TILE
	return bool(locks[key][int(float(bit)/8)]&(1<<(bit%8)))

static func _write_paint_lock(cache: Dictionary,cell: Vector2i,locked: bool) -> void:
	var key:=Vector2i(int(float(cell.x)/PAINT_TILE),int(float(cell.y)/PAINT_TILE))
	var mask: PackedByteArray=cache.get(key,PackedByteArray())
	if mask.is_empty():mask.resize(PAINT_BYTES)
	var bit:=posmod(cell.x,PAINT_TILE)+posmod(cell.y,PAINT_TILE)*PAINT_TILE
	mask[int(float(bit)/8)]=(mask[int(float(bit)/8)]|(1<<(bit%8))) if locked else (mask[int(float(bit)/8)]&~(1<<(bit%8)))
	cache[key]=mask

func protect_paint_columns(indices: PackedInt32Array,width: int) -> void:
	upgrade_local_layers()
	var cache:=paint_locks.duplicate(true)
	for index in indices:_write_paint_lock(cache,Vector2i(index%width,int(float(index)/width)),true)
	paint_locks=cache

func protect_paint_area(bounds: Rect2i,locked: bool) -> void:
	upgrade_local_layers()
	var cache:=paint_locks.duplicate(true)
	for z in range(bounds.position.y,bounds.end.y):
		for x in range(bounds.position.x,bounds.end.x):_write_paint_lock(cache,Vector2i(x,z),locked)
	for key in cache.keys():
		var empty:=true
		for value in cache[key]:
			if value!=0:empty=false;break
		if empty:cache.erase(key)
	paint_locks=cache

func upgrade_local_layers() -> void:
	# Called on a private authoring copy for an explicit edit, never on open.
	if schema_version >= VERSION: return
	for patch: Dictionary in patches:
		if schema_version < 3:
			for pair in [["before_tops","tops"],["before_bases","bases"],["before_waters","waters"],["before_colors","colors"]]:
				patch[pair[0]] = patch[pair[1]].duplicate()
			patch.before_sides = patch.get("sides",{}).duplicate(true)
			patch.flows = {}
		if schema_version < 4: patch.before_flows = patch.get("flows",{}).duplicate(true)
	schema_version = VERSION
