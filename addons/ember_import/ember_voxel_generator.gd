@tool
extends RefCounted

## Creation UI descriptors share the provider's normalized parameters. Adding an
## object provider does not require another panel, preset format or batch owner.
static func creation_fields(generator_id: String,recipe: Resource=null) -> Array[Dictionary]:
	if generator_id == CLIFF: return CliffProvider.fields()
	if generator_id == BUILDING: return BuildingProvider.fields()
	if generator_id==LARGE_TREE and recipe!=null and bool(recipe.parameters.get("painted_tree",false)):
		var result: Array[Dictionary]=[{"key":"tree_type","title":"Порода дерева","options":["Саванна","Дуб","Берёза","Клён","Ель"],"identity":true}]
		for descriptor: Dictionary in editing_fields(recipe):
			if descriptor.get("type") == "tree_branch_edits":
				continue
			var field:=descriptor.duplicate(true);field["title"]=field.label;field["section"]=field.get("group","Форма")
			result.append(field)
		return result
	if generator_id == BUSH:
		if recipe != null and int(recipe.parameters.get("generation_version", 1)) == BushProvider.FOLIAGE_VOLUME_VERSION:
			return BushProvider.foliage_volume_fields()
		if recipe != null and int(recipe.parameters.get("generation_version", 1)) == BushProvider.LEAFY_VERSION:
			return BushProvider.leafy_fields()
		return [
			{"key": "bush_type", "title": "Форма куста", "options": ["Округлый пышный", "Низкий раскидистый", "Высокий ветвистый"], "identity": true},
			{"key": "height", "title": "Высота · vox", "min": 8, "max": 96},
			{"key": "base_height", "title": "Высота веточного основания · vox", "min": 0, "max": 32, "since_version": 5},
			{"key": "spread_radius", "title": "Радиус куста · vox", "min": 4, "max": 30},
			{"key": "stem_count", "title": "Количество основных веток", "min": 1, "max": 12},
			{"key": "foliage_density", "title": "Пышность · %", "min": 20, "max": 100},
			{"key": "cluster_flatten", "title": "Уплощение масс · %", "min": 0, "max": 100},
			{"key": "structure_diversity", "title": "Разнообразие формы · %", "min": 0, "max": 100},
			{"key": "roughness", "title": "Неровность края · %", "min": 0, "max": 100},
			{"key": "foliage_style", "title": "Стиль листвы", "options": ["Пиксель-арт", "Лиственные облака"], "values": [1, 3]},
			{"key": "foliage_detail", "title": "Детализация рисунка", "min": 0, "max": 100},
			{"key": "foliage_pattern_strength", "title": "Выраженность рисунка · %", "min": 0, "max": 100},
			{"key": "foliage_color", "title": "Листва · основной цвет", "type": "color"},
			{"key": "foliage_highlight_color", "title": "Листва · светлый рисунок", "type": "color"},
			{"key": "foliage_shadow_color", "title": "Листва · тёмный рисунок", "type": "color"},
			{"key": "stem_color", "title": "Стебли", "type": "color"},
		]
	if generator_id == ROCK:
		var rock_fields: Array[Dictionary] = [
			{"key": "rock_type", "title": "Форма объекта", "options": ["Валун", "Угловатый камень", "Плоская плита", "Сросток кристаллов", "Ледяные глыбы"], "identity": true},
			{"key": "dimensions", "title": "Размеры · vox", "type": "vector3i", "min": 3, "max": Rock.OBJECT_MAX_DIMENSION},
			{"key": "roughness", "title": "Неровность · %", "min": 0, "max": 100},
			{"key": "chips", "title": "Сколы · %", "min": 0, "max": 100},
			{"key": "stone_color", "title": "Цвет камня", "type": "color"},
			{"key": "generation_version", "title": "Алгоритм · совместимость", "options": ["Прежний штамп", "Объёмные формы"], "offset": 1, "advanced": true},
			{"key": "density", "title": "Плотность сетки", "options": ["16 vox / блок", "32 vox / блок"], "values": [16,32], "advanced": true},
		]
		rock_fields.append_array(Rock.cluster_fields())
		rock_fields.append_array(Rock.Surface.fields())
		return rock_fields
	if generator_id != LARGE_TREE:
		return []
	var fields: Array[Dictionary] = [
		{"key": "tree_type", "title": "Тип дерева · выбор актуальной формы для новой генерации", "options": ["Саванна", "Дуб", "Берёза", "Клён", "Ель"], "identity": true},
		{"key": "branch_direction", "title": "Направление ветвей", "options": ["По типу дерева", "Вверх", "В стороны", "Слегка вниз"]},
		{"key": "crown_shape", "title": "Силуэт", "options": ["Широкая крона", "Вытянутая", "Ярусная"]},
		{"key": "height", "title": "Высота · vox", "min": 64, "max": 256},
		{"key": "trunk_width", "title": "Толщина ствола · vox", "min": 3, "max": 24},
		{"key": "crown_spread", "title": "Ширина кроны", "min": 25, "max": 85},
		{"key": "branchiness", "title": "Ветвистость", "min": 0, "max": 100},
		{"key": "structure_diversity", "title": "Разнообразие каркаса · %", "min": 0, "max": 100},
		{"key": "foliage_amount", "title": "Количество листвы", "min": 0, "max": 100},
		{"key": "foliage_volume_form", "title": "Форма листвы", "options": ["Обычная", "Плоские элементы · B"]},
		{"key": "foliage_element_size", "title": "Размер плоских элементов · vox", "options": ["Крупные · 8 × 4 × 8", "Мелкие · 4 × 2 × 4"]},
		{"key": "foliage_style", "title": "Стиль листвы", "options": ["Прежняя", "Пиксель-арт · пробная", "Листовые побеги · пробные", "Лиственные облака · пробные"]},
		{"key": "foliage_leaf_size", "title": "Размер листика · vox", "min": 3, "max": 12},
		{"key": "foliage_leaf_accents", "title": "Выраженность листиков · %", "min": 0, "max": 100},
		{"key": "foliage_detail", "title": "Детализация листвы", "min": 0, "max": 100},
		{"key": "foliage_pattern_strength", "title": "Выраженность рисунка · %", "min": 0, "max": 100},
		{"key": "foliage_along", "title": "Листва вдоль ветвей · %", "min": 0, "max": 100},
		{"key": "bark_color", "title": "Кора", "type": "color"},
		{"key": "foliage_color", "title": "Листва", "type": "color"},
	]
	for item in [
		["branch_thickness", "Толщина ветвей", 25, 100],
		["branch_taper", "Сужение ветвей", 0, 100],
		["branch_curve", "Изгиб ветвей", 0, 100],
		["branch_start", "Начало ветвления", 20, 55],
		["cluster_size", "Размер масс листвы", 65, 180],
		["cluster_flatten", "Уплощение листвы", 0, 100],
		["canopy_cohesion", "Связность кроны", 0, 100],
		["irregularity", "Неровность", 0, 100],
		["root_flare", "Расширение корней", 0, 100],
	]:
		fields.append({"key": item[0], "title": item[1], "min": item[2], "max": item[3], "advanced": true})
	fields.append({"key": "generation_version", "title": "Совместимость · алгоритм", "options": ["Классический", "Крупные формы", "Характер дерева", "Дуб · развилки и крона", "Берёза · лёгкие ветви", "Клён · округлая крона", "Клён · высокая крона", "Дуб · взрослый раскидистый", "Саванна · зонтичная", "Ель · хвойные ярусы", "Дуб · разнообразный каркас", "Клён · разнообразный каркас", "Берёза · разнообразный каркас", "Саванна · разнообразный каркас", "Ель · разнообразный каркас", "Дуб · композиция и центральные развилки", "Дуб · боковое вторичное ветвление"], "offset": 1, "advanced": true})
	fields.append({"key": "leaf_density", "title": "Плотность · классический", "min": 20, "max": 100, "advanced": true})
	fields.append({"key": "density", "title": "Плотность сетки", "options": ["16 vox / блок", "32 vox / блок"], "values": [16, 32], "advanced": true})
	for field in LargeTreeProvider.BarkPattern.fields():
		field["advanced"] = true
		fields.append(field)
	return fields


static func creation_description(recipe: Resource) -> String:
	if recipe.generator_id == BUSH and int(recipe.parameters.get("generation_version", 1)) == BushProvider.LEAFY_VERSION:
		return "Куст с широкой листвой"
	if recipe.generator_id == BUSH and int(recipe.parameters.get("generation_version", 1)) == BushProvider.FOLIAGE_VOLUME_VERSION:
		var shapes := BushProvider.FoliageVolume.SHAPE_NAMES
		return shapes[clampi(int(recipe.parameters.get("foliage_shape", 0)), 0, shapes.size() - 1)]
	for field in creation_fields(recipe.generator_id):
		if not bool(field.get("identity", false)) or not field.has("options"): continue
		var value: int = int(recipe.parameters.get(field.key, 0))
		var index: int = field.values.find(value) if field.has("values") else value - int(field.get("offset", 0))
		if index >= 0 and index < field.options.size(): return str(field.options[index])
	return ""


static func creation_presets(generator_id: String, legacy := false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if generator_id == CLIFF:
		for shape in CliffProvider.TITLES.size():
			var recipe := default_recipe(CLIFF)
			recipe.parameters.shape = shape
			if shape==1: recipe.parameters.merge({"width_m":5.5,"depth_m":2.5,"height_m":2.25},true)
			if shape==2: recipe.parameters.merge({"depth_m":4.5,"height_m":2.0},true)
			if shape==3: recipe.parameters.merge({"soil_depth_m":1.5,"form_strength":85},true)
			recipe.resource_name = CliffProvider.TITLES[shape]
			result.append({"name":CliffProvider.TITLES[shape],"recipe":recipe})
		return result
	if generator_id == BUILDING:
		var estate := default_recipe(BUILDING)
		estate.resource_name = "Усадьба с двором"
		estate.parameters.merge({
			"width_m": 6.5, "depth_m": 5.0, "floors": 2, "floor_height_m": 2.5,
			"roof_shape": BuildingProvider.Layout.ROOF_FLAT, "corner_posts": false,
			"wing_side": 1, "wing_width_m": 2.0, "wing_length_m": 2.75,
			"opposite_wing": true, "opposite_roof": 0, "opposite_width_m": 2.0, "opposite_length_m": 2.75,
			"entry_style": 1, "window_style": 2,
		}, true)
		estate.structure = {
			"version": 1, "door": {"side": 0, "t": 0.5},
			"windows": [{"side": 0, "t": 0.23, "level": 0}, {"side": 0, "t": 0.77, "level": 0},
				{"side": 5, "t": 0.5, "level": 0}, {"side": 8, "t": 0.5, "level": 0}],
			"facade_details": [{"kind": "balcony", "side": 0, "t": 0.5, "level": 1},
				{"kind": "balcony", "side": 2, "t": 0.5, "level": 1}],
		}
		return [{"name":"Прибрежный дом","recipe":default_recipe(BUILDING)}, {"name":estate.resource_name,"recipe":estate}]
	if generator_id == LARGE_TREE and not legacy:
		var species=load("res://scripts/ember_tree_species.gd")
		for kind in 5:
			var recipe:=Recipe.new();recipe.generator_id=LARGE_TREE;recipe.seed=7
			recipe.parameters=species.accepted_parameters(kind);recipe.resource_name="Тип · "+species.TITLES[kind]
			result.append({"name":recipe.resource_name,"recipe":recipe})
		return result
	if generator_id == BUSH:
		if not legacy:
			var shrub := default_recipe(BUSH)
			shrub.resource_name = "Кусты · Ягодный с широкой листвой"
			shrub.seed = 173
			shrub.parameters.merge({"generation_version": BushProvider.LEAFY_VERSION, "height": 16,
				"spread_radius": 20, "stem_count": 6, "foliage_density": 90, "foliage_color": Color("688844"),
				"foliage_highlight_color": Color("81a455"), "foliage_shadow_color": Color("507640"),
				"stem_color": Color("576136"), "berry_clusters": 3, "berry_color": Color("e65c81"),
				"size_variation": 10}, true)
			shrub.parameters = normalized_parameters(BUSH, shrub.parameters)
			result.append({"name": shrub.resource_name, "recipe": shrub})
			for shape in BushProvider.FoliageVolume.SHAPE_NAMES.size():
				var volume := default_recipe(BUSH)
				volume.resource_name = "Кусты · " + str(BushProvider.FoliageVolume.SHAPE_NAMES[shape]) + " · дубовая листва"
				volume.seed = 173
				var module := shape >= BushProvider.FoliageVolume.STRAIGHT
				var span: int = BushProvider.FoliageVolume.MODULE_SPAN if module else 76
				volume.parameters.merge({"generation_version": BushProvider.FOLIAGE_VOLUME_VERSION,
					"foliage_shape": shape, "height": 19, "spread_radius": 14 if shape else 21, "hedge_length": span,
					"foliage_density": 94, "leaf_size": 100, "foliage_color": BushProvider.FoliageVolume.OAK_GREEN, "size_variation": 8}, true)
				volume.parameters = normalized_parameters(BUSH, volume.parameters)
				result.append({"name": volume.resource_name, "recipe": volume})
		for item in [
			{"name": "Кусты · Облака листвы · пробный", "type": 0, "height": 24, "radius": 20, "flatten": 15},
			{"name": "Кусты · Низкий раскидистый", "type": 1, "height": 16, "radius": 23, "flatten": 45},
			{"name": "Кусты · Высокий ветвистый", "type": 2, "height": 42, "radius": 15, "flatten": 10},
		]:
			var recipe := default_recipe(BUSH)
			recipe.parameters.merge({"generation_version": 2, "bush_type": item.type, "height": item.height,
				"spread_radius": item.radius, "cluster_flatten": item.flatten, "foliage_density": 85, "stem_count": 6}, true)
			if int(item.type) == 0:
				recipe.parameters.merge({"generation_version": 5, "base_height": 2, "foliage_style": 3, "foliage_pattern_strength": 60}, true)
			else:
				recipe.parameters.merge({"generation_version": 6, "base_height": 1 if int(item.type) == 1 else 3, "foliage_style": 3, "foliage_pattern_strength": 60}, true)
			recipe.parameters = normalized_parameters(BUSH, recipe.parameters)
			recipe.resource_name = item.name
			result.append({"name": item.name, "recipe": recipe})
		var garden := garden_bush_recipe()
		result.append({"name": garden.resource_name, "recipe": garden})
		return result
	if generator_id == ROCK:
		for item in [
			{"name": "Камни · Валун", "type": 0, "dimensions": Vector3i(24,18,21), "roughness": 35, "chips": 15},
			{"name": "Камни · Угловатый", "type": 1, "dimensions": Vector3i(24,23,20), "roughness": 15, "chips": 40},
			{"name": "Камни · Плоская плита", "type": 2, "dimensions": Vector3i(36,7,28), "roughness": 20, "chips": 20},
			{"name": "Оформление · Замшелый валун", "type": 0, "dimensions": Vector3i(24,18,21), "roughness": 25, "chips": 15, "surface": {"surface_strength": 65, "moss_coverage": 65, "moss_drape": 55, "moss_highlight_color": Color("586738"), "moss_highlight_strength": 25}},
			{"name": "Оформление · Камень с жилой", "type": 1, "dimensions": Vector3i(24,23,20), "roughness": 15, "chips": 40, "surface": {"surface_strength": 45, "mineral_pattern": 2, "mineral_vein_style": 1, "mineral_width": 2, "mineral_color": Color("8b8170")}},
			{"name": "Оформление · Слоистая плита", "type": 2, "dimensions": Vector3i(36,9,28), "roughness": 15, "chips": 20, "surface": {"stone_color": Color("63503c"), "surface_strength": 35, "mineral_pattern": 1, "mineral_direction": 0, "mineral_spacing": 5, "mineral_width": 2, "mineral_color": Color("a1845c")}},
			{"name": "Кристаллы · Острые сростки", "type": 3, "dimensions": Vector3i(36,40,30), "roughness": 0, "chips": 10, "surface": {"stone_color": Color("18334f"), "crystal_count": 5, "crystal_width": 9, "crystal_variation": 80, "crystal_lean": 55, "crystal_tip": 1, "crystal_base_size": 30, "surface_strength": 25, "surface_patch_size": 24}},
			{"name": "Кристаллы · Обломанные столбы", "type": 3, "dimensions": Vector3i(32,38,28), "roughness": 0, "chips": 30, "surface": {"stone_color": Color("20415a"), "crystal_count": 4, "crystal_width": 9, "crystal_variation": 75, "crystal_lean": 65, "crystal_tip": 0, "crystal_base_size": 35, "surface_strength": 20, "surface_patch_size": 24}},
			{"name": "Лёд · Крупные глыбы", "type": 4, "dimensions": Vector3i(40,30,34), "roughness": 0, "chips": 25, "surface": {"stone_color": Color("284e60"), "crystal_count": 3, "crystal_width": 16, "crystal_variation": 65, "crystal_lean": 35, "crystal_tip": 0, "crystal_base_size": 25, "surface_strength": 20, "surface_patch_size": 24, "mineral_pattern": 1, "mineral_direction": 0, "mineral_color": Color("527581"), "mineral_width": 2, "mineral_spacing": 9, "mineral_strength": 40}},
		]:
			var recipe := default_recipe(ROCK)
			recipe.parameters.merge({"generation_version": 2, "rock_type": item.type, "dimensions": item.dimensions, "roughness": item.roughness, "chips": item.chips}, true)
			recipe.parameters.merge(item.get("surface", {}), true)
			if int(item.type) >= 3: recipe.parameters.crystal_base_enabled = false
			recipe.parameters = normalized_parameters(ROCK, recipe.parameters)
			recipe.resource_name = item.name
			result.append({"name": item.name, "recipe": recipe})
		return result
	if generator_id != LARGE_TREE: return result
	for item in [
		{"name": "Тип · Саванна", "parameters": {"tree_type": 0, "generation_version": 14, "crown_shape": 0, "trunk_width": 8, "crown_spread": 80, "branch_thickness": 60, "branch_taper": 80, "branch_curve": 80, "cluster_size": 115, "cluster_flatten": 65, "branch_start": 38, "foliage_along": 85, "root_flare": 25}},
		{"name": "Тип · Дуб", "parameters": {"tree_type": 1, "generation_version": 17, "trunk_width": 14, "crown_spread": 78, "branch_thickness": 85, "branch_curve": 70, "branch_taper": 70, "cluster_size": 115, "cluster_flatten": 15, "branch_start": 26, "foliage_along": 75, "root_flare": 80, "bark_pattern": true, "bark_pattern_direction": 1, "bark_pattern_length": 14, "bark_pattern_density": 65, "bark_pattern_color": Color("3f2c23")}},
		{"name": "Тип · Берёза", "parameters": {"tree_type": 2, "generation_version": 13, "trunk_width": 6, "crown_spread": 55, "branch_thickness": 35, "branch_taper": 80, "cluster_size": 100, "cluster_flatten": 15, "foliage_along": 45, "root_flare": 35, "bark_color": Color("d6d2bd"), "bark_pattern": true, "bark_pattern_direction": 0, "bark_pattern_length": 5, "bark_pattern_density": 70, "bark_pattern_color": Color("302b29")}},
		{"name": "Тип · Клён", "parameters": {"tree_type": 3, "generation_version": 12, "trunk_width": 8, "crown_spread": 60, "branch_thickness": 65, "branch_taper": 70, "cluster_size": 115, "cluster_flatten": 15, "branch_start": 30, "foliage_along": 85, "root_flare": 45, "foliage_color": Color("659845")}},
		{"name": "Тип · Ель", "parameters": {"tree_type": 4, "generation_version": 15, "trunk_width": 6, "crown_spread": 55, "branch_thickness": 40, "branch_taper": 85, "branch_curve": 60, "branch_start": 20, "cluster_size": 115, "cluster_flatten": 15, "foliage_along": 85, "root_flare": 30, "foliage_color": Color("38654a")}},
		{"name": "База · Широкая крона", "parameters": {"crown_shape": 0}},
		{"name": "База · Стройное дерево", "parameters": {"crown_shape": 1, "crown_spread": 40}},
		{"name": "База · Осенние ярусы", "parameters": {"crown_shape": 2, "foliage_color": Color("c67432"), "foliage_amount": 85}},
	]:
		var recipe := Recipe.new();recipe.generator_id=generator_id;recipe.parameters=LargeTreeProvider.defaults()
		recipe.parameters.merge(item.parameters, true)
		recipe.parameters = normalized_parameters(generator_id, recipe.parameters)
		recipe.resource_name = item.name
		result.append({"name": item.name, "recipe": recipe})
	return result


static func candidate_limit(recipe: Resource) -> int:
	if recipe.generator_id in [BUILDING, CLIFF]: return 1
	# Exact meshes, not lower-detail previews. Bound simultaneous CPU/GPU memory.
	if recipe.generator_id == LARGE_TREE:
		return 2 if int(recipe.parameters.get("height", 96)) > 128 else 4
	if recipe.generator_id == BUSH:
		return 2 if int(recipe.parameters.get("height", 10)) > 64 or int(recipe.parameters.get("spread_radius", 5)) > 24 else 4
	if recipe.generator_id == ROCK:
		var dimensions: Vector3i = normalized_parameters(ROCK, recipe.parameters).dimensions
		if maxi(dimensions.x, maxi(dimensions.y, dimensions.z)) > 64: return 1
		return 2 if maxi(dimensions.x, maxi(dimensions.y, dimensions.z)) > 48 else 4
	return 4
## Registry for modular editor-only voxel content providers.

const Recipe = preload("res://addons/ember_import/ember_voxel_generator_recipe.gd")
const Rock = preload("res://addons/ember_import/ember_voxel_rock_generator.gd")
const TreeProvider = preload("res://addons/ember_import/ember_voxel_tree_generator.gd")
const BushProvider = preload("res://addons/ember_import/ember_voxel_bush_generator.gd")
const GrassProvider = preload("res://addons/ember_import/ember_voxel_grass_generator.gd")
const LargeTreeProvider = preload("res://addons/ember_import/ember_voxel_large_tree_generator.gd")
const CliffProvider = preload("res://addons/ember_import/ember_voxel_cliff_generator.gd")
const BuildingProvider = preload("res://addons/ember_import/ember_voxel_building_generator.gd")

const ROCK := "rock"
const TREE := "tree"
const BUSH := "bush"
const GRASS := "grass"
const LARGE_TREE := "large_tree"
const BUILDING := "building"
const CLIFF := "cliff"


static func default_recipe(generator_id: String) -> Resource:
	var recipe := Recipe.new()
	recipe.generator_id = generator_id
	recipe.seed = 0
	recipe.parameters = normalized_parameters(
		generator_id, LargeTreeProvider.defaults() if generator_id == LARGE_TREE else {}
	)
	if generator_id==LARGE_TREE:
		recipe.seed=7;recipe.parameters=load("res://scripts/ember_tree_species.gd").accepted_parameters(1)
	if generator_id==CLIFF: recipe.parameters.form_strength=65
	return recipe


static func garden_bush_recipe() -> Resource:
	var recipe := default_recipe(BUSH)
	recipe.resource_name = "Кусты · Садовый с рисованной листвой"
	recipe.seed = 173
	recipe.parameters.merge({"generation_version": 7, "height": 25, "spread_radius": 21,
		"stem_count": 3, "foliage_density": 64, "foliage_color": Color("628148"), "garden_shrub": true}, true)
	recipe.parameters = normalized_parameters(BUSH, recipe.parameters)
	return recipe


static func normalized_parameters(generator_id: String, parameters: Dictionary) -> Dictionary:
	match generator_id:
		CLIFF:
			return CliffProvider.normalize(parameters)
		BUILDING:
			return BuildingProvider.normalize(parameters)
		ROCK:
			return Rock.normalize(parameters)
		TREE:
			return TreeProvider.normalize(parameters)
		BUSH:
			return BushProvider.normalize(parameters)
		GRASS:
			return GrassProvider.normalize(parameters)
		LARGE_TREE:
			return LargeTreeProvider.normalize(parameters)
	return {}


static func validation_errors(recipe: Resource) -> Array[String]:
	var errors: Array[String] = []
	if not recipe is Recipe:
		errors.append("У процедурного штампа нет корректного рецепта.")
		return errors
	if recipe.generator_id not in [ROCK, TREE, BUSH, GRASS, LARGE_TREE, BUILDING, CLIFF]:
		errors.append("Неизвестный генератор: %s" % recipe.generator_id)
	if recipe.seed < 0:
		errors.append("Seed генератора не может быть отрицательным.")
	if recipe.generator_id==LARGE_TREE and bool(recipe.parameters.get("painted_tree",false)):
		errors.append_array(load("res://scripts/ember_tree_surface.gd").settings_errors(recipe.parameters))
	if recipe.family_id.validate_filename() != recipe.family_id and not recipe.family_id.is_empty():
		errors.append("Некорректный ID семейства вариаций.")
	if recipe.variation_name.strip_edges().is_empty() or recipe.variation_name.length() > 80 or recipe.family_title.length() > 160:
		errors.append("Имя вариации должно содержать 1–80 символов, семейства — до 160.")
	if recipe.generator_id == BUILDING:
		errors.append_array(BuildingProvider.Layout.errors(recipe.structure, BuildingProvider.normalize(recipe.parameters)))
	elif not recipe.structure.is_empty():
		if recipe.generator_id == LARGE_TREE:
			errors.append_array(LargeTreeProvider.structure_errors(recipe.structure))
		else:
			errors.append("Этот генератор ещё не поддерживает сохранённую структуру.")
	return errors


static func build(
	recipe: Resource,
	color: Color,
	material: Dictionary,
	title: String,
	model_id := "generated_voxel_source",
) -> Dictionary:
	var errors := validation_errors(recipe)
	if not errors.is_empty():
		return {"error": errors[0]}
	match recipe.generator_id:
		CLIFF:
			return CliffProvider.build(recipe.parameters, recipe.seed, color, material, title, model_id)
		BUILDING:
			return BuildingProvider.build(recipe.parameters, recipe.seed, color, material, title, model_id,recipe.structure)
		ROCK:
			return Rock.build(
				recipe.parameters, recipe.seed, color, material, title, model_id
			)
		TREE:
			return TreeProvider.build(
				recipe.parameters, recipe.seed, color, material, title, model_id
			)
		BUSH:
			return BushProvider.build(
				recipe.parameters, recipe.seed, color, material, title, model_id
			)
		GRASS:
			return GrassProvider.build(
				recipe.parameters, recipe.seed, color, material, title, model_id
			)
		LARGE_TREE:
			var result: Dictionary
			if not recipe.structure.is_empty():
				result=LargeTreeProvider.build_on_structure(recipe.parameters, recipe.structure, recipe.seed, material, title, model_id)
			else:result=LargeTreeProvider.build(recipe.parameters, recipe.seed, color, material, title, model_id)
			if not result.has("error") and bool(recipe.parameters.get("painted_tree",false)):
				load("res://scripts/ember_tree_surface.gd").publish(result,recipe.parameters,recipe.seed)
			return result
	return {"error": "Для рецепта нет генератора."}


## Provider capabilities and UI descriptors. The panel contains no tree math.
static func editing_fields(recipe: Resource) -> Array:
	if recipe.generator_id in [BUILDING, CLIFF] and validation_errors(recipe).is_empty():
		var fields: Array=[]
		for descriptor in (CliffProvider.fields() if recipe.generator_id == CLIFF else BuildingProvider.fields()):
			var field: Dictionary=descriptor.duplicate(true);field.label=field.title;field.group="Форма уступа" if recipe.generator_id == CLIFF else "Форма дома"
			fields.append(field)
		return fields
	if validation_errors(recipe).is_empty() and recipe.generator_id == BUSH and int(recipe.parameters.get("generation_version", 1)) >= 2:
		var fields: Array = []
		for descriptor in creation_fields(BUSH, recipe):
			if int(descriptor.get("since_version", 2)) > int(recipe.parameters.generation_version): continue
			var field := descriptor.duplicate(true)
			if field.key == "stem_count" and int(recipe.parameters.generation_version) < 5: field["min"] = 3
			field["label"] = field.title
			if field.key == "height" and int(recipe.parameters.generation_version) in [5, 6, 7]: field["label"] = "Высота листвы · vox"
			field["group"] = "Куст"
			fields.append(field)
		return fields
	if validation_errors(recipe).is_empty() and recipe.generator_id == ROCK and int(recipe.parameters.get("generation_version", 1)) == 2:
		var fields: Array = []
		for descriptor in creation_fields(ROCK):
			if descriptor.get("advanced", false): continue
			if str(descriptor.key).begins_with("crystal_") and int(recipe.parameters.get("rock_type", 0)) < 3: continue
			var field := descriptor.duplicate(true)
			field["label"] = field.title
			field["group"] = field.get("section", "Форма камня")
			fields.append(field)
		return fields
	if not validation_errors(recipe).is_empty() or recipe.generator_id != LARGE_TREE or int(recipe.parameters.get("generation_version", 1)) < 2:
		return []
	var fields: Array = [
		{"key": "branch_thickness", "label": "Толщина ветвей · % ствола", "group": "Каркас", "min": 25, "max": 100},
		{"key": "branch_taper", "label": "Сужение ветвей · %", "group": "Каркас", "min": 0, "max": 100},
		{"key": "foliage_volume_form", "label": "Форма листвы", "group": "Листва", "options": ["Обычная", "Плоские элементы · B"]},
		{"key": "foliage_amount", "label": "Количество листвы · %", "group": "Листва", "min": 0, "max": 100},
		{"key": "cluster_size", "label": "Размер пучков · %", "group": "Листва", "min": 65, "max": 180},
		{"key": "cluster_flatten", "label": "Приплюснутость · %", "group": "Листва", "min": 0, "max": 100},
		{"key": "canopy_cohesion", "label": "Сомкнутость · %", "group": "Листва", "min": 0, "max": 100},
		{"key": "irregularity", "label": "Неровность листвы · %", "group": "Листва", "min": 0, "max": 100},
		{"key": "foliage_color", "label": "Цвет листвы", "group": "Цвета", "type": "color"},
		{"key": "bark_color", "label": "Цвет коры", "group": "Цвета", "type": "color"},
	]
	if int(recipe.parameters.generation_version) == 21:
		fields.append({"key": "oak_branch_form", "label": "Ветвление дуба", "group": "Каркас",
			"options": ["Классическое", "Раскидистое", "Изогнутый ствол", "Две вершины", "Прямой ствол", "Две вершины (прежняя проба)"],
			"values": [0, 1, 2, LargeTreeProvider.FORKED_OAK_FORM, 4, 3]})
		if int(recipe.parameters.get("oak_branch_form", 0)) == LargeTreeProvider.FORKED_OAK_FORM:
			fields.append({"key": "oak_root_collar", "label": "Плавные корневые наплывы", "group": "Каркас", "type": "bool"})
			fields.append({"key": "oak_crown_growth", "label": "Рост ветвей и кроны", "group": "Каркас", "type": "bool"})
			fields.append({"key": "root_flare", "label": "Расширение корней · %", "group": "Каркас", "min": 0, "max": 100})
		fields.append({"key": "branch_curve", "label": "Изгиб ствола и ветвей · %", "group": "Каркас", "min": 0, "max": 100})
		fields.append({"key": "branch_start", "label": "Начало ветвей · % высоты", "group": "Каркас", "min": 20, "max": 55})
	if int(recipe.parameters.generation_version) in [21,22,23,24,25]:
		if int(recipe.parameters.generation_version)==25:
			fields.append({"key":"crown_shape","label":"Построение ели","group":"Каркас","options":["Первая проба","Разветвлённые лапы"],"values":[0,1]})
			fields.append({"key":"crown_spread","label":"Ширина кроны · %","group":"Каркас","min":25,"max":85})
			fields.append({"key":"branch_start","label":"Начало ярусов · % высоты","group":"Каркас","min":20,"max":55})
		if int(recipe.parameters.generation_version)==23:
			fields.append({"key":"crown_shape","label":"Форма клёна","group":"Каркас","options":["Широкая · сохранённая","Вытянутая · основа"],"values":[0,1]})
		for field in [
			{"key":"main_branch_count","label":"Основные ветви","group":"Ветвление","min":3,"max":10},
			{"key":"branch_splits","label":"Ответвлений на ветвь","group":"Ветвление","min":1,"max":3},
			{"key":"branch_levels","label":"Уровни ветвления","group":"Ветвление","min":2,"max":4},
			{"key":"branch_count_variation","label":"Разнообразие развилок · %","group":"Ветвление","min":0,"max":100}]:
			if int(recipe.parameters.generation_version)==25:
				if field.key=="main_branch_count":field.label="Ярусы ветвей"
				if field.key=="main_branch_count" and int(recipe.parameters.crown_shape)==1:field.max=12
				if field.key=="branch_count_variation":field.label="Неравномерность ярусов · %"
			fields.append(field)
	if bool(recipe.parameters.get("painted_tree",false)):
		fields=fields.filter(func(field: Dictionary):return field.key not in ["foliage_volume_form","foliage_amount","foliage_detail","cluster_size","cluster_flatten","canopy_cohesion","foliage_color","bark_color"])
		for descriptor in [{"key":"height","label":"Высота · vox","group":"Каркас","min":32,"max":128},{"key":"trunk_width","label":"Толщина ствола · vox","group":"Каркас","min":3,"max":24},{"key":"crown_spread","label":"Ширина кроны · %","group":"Каркас","min":25,"max":85},{"key":"branch_start","label":"Начало ветвей · % высоты","group":"Каркас","min":20,"max":80}]:
			if not fields.any(func(field):return field.key==descriptor.key):fields.append(descriptor)
		fields.append_array([
			{"key": "tree_leaf_layout", "label": "Размещение", "group": "Листва",
				"options": ["По породе", "Вдоль ветвей", "Перекрёстные карточки", "С перекрытием"]},
		])
		for field in [
			{"key": "tree_leaf_size", "label": "Размер листьев · %"},
			{"key": "tree_leaf_clumping", "label": "Кучность вдоль ветви · %"},
			{"key": "tree_leaf_tip_bias", "label": "Сдвиг от основания к концу · %"},
		]:
			var range_values: Vector3i = LargeTreeProvider.LEAF_CONTROLS[field.key]
			field.merge({"group": "Листва", "min": range_values.x, "max": range_values.y})
			fields.append(field)
		fields.append_array([
			{"key":"tree_leaf_density","label":"Плотность листвы · %","group":"Листва","min":0,"max":100},
			{"key":"tree_leaf_local","label":"Плотность группы ветвей","group":"Листва","type":"tree_parts"},
			{"key":"bark_color","label":"Цвет коры","group":"Кора","type":"color"},
			{"key":"foliage_color","label":"Листва · основной цвет","group":"Цвет листвы","type":"color"},
			{"key":"tree_leaf_secondary_color","label":"Листва · дополнительный цвет","group":"Цвет листвы","type":"color"},
			{"key":"tree_leaf_palette_strength","label":"Переход двух цветов · % (0 — прежняя окраска)","group":"Цвет листвы","min":0,"max":100},
			{"key":"tree_leaf_depth","label":"Глубина тёмных участков · %","group":"Листва и свет","min":0,"max":100},
			{"key":"tree_leaf_receive","label":"Приём теней · %","group":"Листва и свет","min":0,"max":100},
			{"key":"tree_rim_enabled","label":"Световая кромка","group":"Листва и свет","type":"bool"},
			{"key":"tree_wood_rim","label":"Кромка коры · %","group":"Листва и свет","min":0,"max":100},
			{"key":"tree_leaf_rim","label":"Кромка листвы · %","group":"Листва и свет","min":0,"max":100}])
		fields.append({"key": "tree_branch_edits", "label": "Ветвь и её побеги", "group": "Отдельная ветвь", "type": "tree_branch_edits"})
		fields.push_front({"key": "tree_bark_texture", "label": "Рисунок коры", "group": "Текстуры дерева", "type": "tree_artwork"})
		fields.push_front({"key": "tree_leaf_atlas", "label": "Рисунок листьев", "group": "Текстуры дерева", "type": "tree_artwork"})
		return fields
	if int(recipe.parameters.get("tree_type", 0)) > 0 or int(recipe.parameters.get("generation_version", 1)) in [9, 14]:
		fields.insert(3, {"key": "foliage_along", "label": "Листва вдоль ветвей · %", "group": "Листва", "min": 0, "max": 100})
	if LargeTreeProvider.FoliagePattern.supported(recipe.parameters):
		fields.insert(2, {"key": "foliage_style", "label": "Стиль листвы", "group": "Листва", "options": ["Прежняя", "Пиксель-арт · пробная", "Листовые побеги · пробные", "Лиственные облака · пробные"]})
		if int(recipe.parameters.get("foliage_style", 0)) == 2:
			fields.insert(3, {"key": "foliage_leaf_size", "label": "Размер листика · vox", "group": "Листва", "min": 3, "max": 12})
		if int(recipe.parameters.get("foliage_style", 0)) == 3:
			fields.insert(3, {"key": "foliage_leaf_size", "label": "Размер деталей · vox", "group": "Листва", "min": 3, "max": 12})
			fields.insert(4, {"key": "foliage_leaf_accents", "label": "Выраженность листиков · %", "group": "Листва", "min": 0, "max": 100})
			if int(recipe.parameters.get("foliage_cloud_version", 1)) >= 2:
				fields.insert(5, {"key": "foliage_detail", "label": "Размер рисунка · детализация", "group": "Листва", "min": 0, "max": 100})
				fields.insert(6, {"key": "foliage_pattern_strength", "label": "Выраженность рисунка · %", "group": "Листва", "min": 0, "max": 100})
		if int(recipe.parameters.get("foliage_style", 0)) == 1:
			fields.insert(3, {"key": "foliage_detail", "label": "Детализация листвы", "group": "Листва", "min": 0, "max": 100})
			if int(recipe.parameters.get("foliage_pattern_version", 1)) >= 2:
				fields.insert(4, {"key": "foliage_pattern_strength", "label": "Выраженность рисунка · %", "group": "Листва", "min": 0, "max": 100})
	for descriptor in LargeTreeProvider.BarkPattern.fields():
		descriptor["label"] = descriptor.title
		descriptor["group"] = "Рисунок коры"
		fields.append(descriptor)
	for index in fields.size():
		if str(fields[index].key) != "foliage_volume_form": continue
		var form: Dictionary = fields[index]
		fields.remove_at(index)
		form.group = "Форма"
		fields.push_front(form)
		break
	if int(recipe.parameters.get("foliage_volume_form", 0)) == 1:
		fields.insert(1, {"key": "foliage_element_size", "label": "Размер плоских элементов · vox", "group": "Форма", "options": ["Крупные · 8 × 4 × 8", "Мелкие · 4 × 2 × 4"]})
	return fields


static func freeze_structure(recipe: Resource) -> Dictionary:
	var errors := validation_errors(recipe)
	if not errors.is_empty():
		return {"error": errors[0]}
	if recipe.generator_id in [ROCK, BUSH, BUILDING, CLIFF] and not editing_fields(recipe).is_empty():
		# These providers reproduce geometry from parameters + seed, without a tree frame.
		return {"recipe": recipe.duplicate(true)}
	if not recipe.structure.is_empty():
		return {"recipe": recipe.duplicate(true)}
	if editing_fields(recipe).is_empty():
		return {"error": "Для этого рецепта ещё нет редактора структуры."}
	var built := build(recipe, Color.WHITE, {}, "Каркас")
	if built.has("error"):
		return built
	var frozen := recipe.duplicate(true)
	frozen.parameters = normalized_parameters(recipe.generator_id, recipe.parameters)
	frozen.structure = built.structure.duplicate(true)
	return {"recipe": frozen}


static func variant_cache_key(recipe: Resource, geometry: EmberVoxelModelResource) -> String:
	if recipe == null or geometry == null:
		return ""
	return "%s:%d:%s:%s:%d:%d:%d" % [
		str(recipe.get("generator_id")),
		int(recipe.get("seed")),
		var_to_str(recipe.get("parameters")),
		geometry.model_id,
		hash(geometry.voxels),
		hash(geometry.palette),
		hash(geometry.material),
	]


static func build_variants(
	recipe: Resource,
	base_geometry: EmberVoxelModelResource,
) -> Dictionary:
	var errors := validation_errors(recipe)
	if not errors.is_empty():
		return {"error": errors[0]}
	if base_geometry == null or not base_geometry.validation_errors().is_empty():
		return {"error": "Основная геометрия процедурного источника повреждена."}
	var settings := normalized_parameters(recipe.generator_id, recipe.parameters)
	var count := clampi(int(settings.get("variant_count", 1)), 1, 8)
	var variants: Array[EmberVoxelModelResource] = [base_geometry]
	if count == 1:
		return {"variants": variants, "parameters": settings}
	if base_geometry.palette.size() < 2:
		return {"error": "У процедурного источника нет рабочего цвета."}
	var random := RandomNumberGenerator.new()
	random.seed = maxi(0, int(recipe.seed)) + 32452843
	for variant_index in range(1, count):
		var variant_parameters := _variant_parameters(recipe.generator_id, settings, random)
		var variant_recipe := recipe.duplicate(true)
		variant_recipe.seed = maxi(0, int(recipe.seed)) + variant_index * 104729
		variant_recipe.parameters = variant_parameters
		var built := build(
			variant_recipe,
			base_geometry.palette[1],
			base_geometry.material,
			"%s · вариант %d" % [base_geometry.display_name, variant_index + 1],
			"%s_variant_%d" % [base_geometry.model_id, variant_index + 1],
		)
		if built.has("error"):
			return built
		variants.append(built.geometry)
	return {"variants": variants, "parameters": settings}


static func recommended_spacing(recipe: Resource) -> int:
	var errors := validation_errors(recipe)
	if not errors.is_empty():
		return 1
	var settings := normalized_parameters(recipe.generator_id, recipe.parameters)
	match recipe.generator_id:
		ROCK:
			return Rock.recommended_spacing(settings)
		TREE:
			return TreeProvider.recommended_spacing(settings)
		BUSH:
			return BushProvider.recommended_spacing(settings)
		GRASS:
			return GrassProvider.recommended_spacing(settings)
	return 1


static func placement_defaults(recipe: Resource) -> Dictionary:
	if validation_errors(recipe).is_empty() and recipe.generator_id == GRASS:
		return {
			"application": 3,
			"spread": 2,
			"conform": false,
			"allow_conform": false,
			"up_only": true,
		}
	return {}


static func _variant_parameters(
	generator_id: String,
	settings: Dictionary,
	random: RandomNumberGenerator,
) -> Dictionary:
	match generator_id:
		ROCK:
			return Rock.variant_parameters(settings, random)
		TREE:
			return TreeProvider.variant_parameters(settings, random)
		BUSH:
			return BushProvider.variant_parameters(settings, random)
		GRASS:
			return GrassProvider.variant_parameters(settings, random)
	return settings.duplicate(true)
