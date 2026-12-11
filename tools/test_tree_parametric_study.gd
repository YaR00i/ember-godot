extends SceneTree
const Provider=preload("res://addons/ember_import/ember_voxel_large_tree_generator.gd")
const Layout=preload("res://addons/ember_import/ember_tree_branch_layout.gd")
const Generator=preload("res://addons/ember_import/ember_voxel_generator.gd")
const Recipe=preload("res://addons/ember_import/ember_voxel_generator_recipe.gd")
const RecipePanel=preload("res://addons/ember_import/ember_voxel_generator_panel.gd")
const Surface = preload("res://scripts/ember_tree_surface.gd")
const Geometry = preload("res://scripts/ember_tree_surface_geometry.gd")
const Creation=preload("res://addons/ember_import/ember_voxel_tree_object_creation.gd")
var errors: Array[String]=[]
func check(value: bool,message: String) -> void:
	if not value:errors.append(message);push_error(message)
func _initialize() -> void:run.call_deferred()
func recipe_for(main: int,splits: int,levels: int,variation:=0) -> Resource:
	var recipe:=Recipe.new();recipe.generator_id="large_tree";recipe.seed=7
	var p:=Provider.defaults();p.generation_version=21;p.tree_type=1;p.foliage_amount=0
	p.main_branch_count=main;p.branch_splits=splits;p.branch_levels=levels;p.branch_count_variation=variation
	recipe.parameters=Provider.normalize(p);return recipe
func run() -> void:
	check(Provider.LATEST_VERSIONS[1]==17 and Provider.normalize({"generation_version":22,"tree_type":1}).generation_version==17,"opt-in21 retains presets")
	check_forked_oak()
	check_oak_growth()
	var counts: Array=[]
	for input in [[3,1,2],[6,2,3],[10,3,4]]:
		var recipe:=recipe_for(input[0],input[1],input[2])
		var a:=Generator.build(recipe,Color.WHITE,{},"Count","count_lab")
		check(not a.has("error") and a.geometry.validation_errors().is_empty() and Provider.structure_errors(a.structure).is_empty(),"bounded valid Source "+str(input))
		var branches: Array=Layout.plan(recipe.parameters,recipe.seed)
		var main:=0;var orders:={};var children:={}
		for branch: Dictionary in branches:
			if branch.order==1:main+=1
			orders[branch.order]=int(orders.get(branch.order,0))+1
			if branch.order>1:children[branch.parent]=int(children.get(branch.parent,0))+1
			if branch.parent>=0:
				check(branch.path[0].distance_to(Layout.sample(branches[branch.parent].path,branch.attachment))<0.0001,"actual parent attachment")
				check(branch.radius<Layout.radius(branches[branch.parent],branch.attachment),"child thinner at fork")
		for branch: Dictionary in branches:
			if branch.order>0 and branch.order<input[2]:check(children.get(branch.id)==input[1],"configured split count without jitter")
		check(main==input[0] and orders.has(input[2]) and not orders.has(input[2]+1),"main count and depth are independent")
		check(a.structure.lines.size()<=768 and a.structure.groups.size()<=128,"bounded worst case")
		counts.append(branches.size())
		var frozen: Resource=Generator.freeze_structure(recipe).recipe
		var restored:=Generator.build(frozen,Color.WHITE,{},"Reopen","count_lab")
		check(restored.geometry.voxels==a.geometry.voxels and restored.geometry.collision_voxels==a.geometry.collision_voxels,"freeze keeps exact Source")
	check(counts[0]<counts[1] and counts[1]<counts[2],"density settings really change branch counts")
	var recipe:=recipe_for(8,3,4,75)
	var first:=Generator.build(recipe,Color.WHITE,{},"Tree","parametric_test")
	var repeat:=Generator.build(recipe,Color.WHITE,{},"Tree","parametric_test")
	check(first.geometry.voxels==repeat.geometry.voxels and first.structure.lines==repeat.structure.lines,"same seed and settings reproduce Source/supports")
	var variation_counts:={}
	for seed in [0,1,7,31,197,74019]:
		var plan:=Layout.plan(recipe.parameters,seed);variation_counts[plan.size()]=true
	check(variation_counts.size()>1,"count variation works across seeds")
	recipe.structure=first.structure.duplicate(true)
	var changed:=recipe.duplicate(true);changed.parameters.main_branch_count=10
	var dense:=Generator.build(changed,Color.WHITE,{},"Dense","dense_test")
	check(dense.structure.lines!=first.structure.lines and dense.structure.parameters.main_branch_count==10,"frozen recipe rebuilds topology on count edit")
	for pair in [["branch_splits",1],["branch_levels",2],["branch_count_variation",0]]:
		changed=recipe.duplicate(true);changed.parameters[pair[0]]=pair[1]
		var revised:=Generator.build(changed,Color.WHITE,{},"Revised","revised_test")
		check(not revised.has("error") and revised.structure.lines!=first.structure.lines and revised.structure.parameters[pair[0]]==pair[1],"frozen recipe responds to "+pair[0])
	changed=recipe.duplicate(true);changed.seed=31
	check(Generator.build(changed,Color.WHITE,{},"Seed","seed_test").structure.branch_seed==31,"seed edit updates stored hierarchy")
	changed=recipe.duplicate(true);changed.parameters.tree_type=2
	check(Generator.build(changed,Color.WHITE,{},"Mismatch","mismatch_test").has("error"),"reject incompatible frozen profile without missing-key access")
	changed=recipe.duplicate(true);changed.parameters.bark_color=Color("a06a45")
	check(Generator.build(changed,Color.WHITE,{},"Colour","colour_test").structure.lines==first.structure.lines,"appearance edit keeps supports")
	var directory:="user://tree-parametric-tests-%d"%Time.get_ticks_usec();DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory.path_join("sources")))
	check(ResourceSaver.save(recipe,directory.path_join("parametric_test.tres"))==OK and ResourceSaver.save(first.geometry,directory.path_join("sources/source.tres"))==OK,"private Recipe and Source save")
	var reopened_source: Resource=ResourceLoader.load(directory.path_join("sources/source.tres"),"",ResourceLoader.CACHE_MODE_IGNORE)
	check(reopened_source.voxels==first.geometry.voxels and reopened_source.palette==first.geometry.palette and reopened_source.collision_voxels==first.geometry.collision_voxels,"Source reopen exact")
	var reopen: Resource=ResourceLoader.load(directory.path_join("parametric_test.tres"),"",ResourceLoader.CACHE_MODE_IGNORE)
	check(Generator.build(reopen,Color.WHITE,{},"Reopen","parametric_test").geometry.voxels==first.geometry.voxels,"save/reopen exact")
	var panel:=RecipePanel.new();root.add_child(panel);panel.recipe_directory=directory
	var keys: Array[String]=["main_branch_count","branch_splits","branch_levels","branch_count_variation"]
	check(panel.open_source(first.geometry,{"field_keys":keys}),"existing recipe panel opens21")
	check(panel.controls.size()==4 and panel.controls.has("main_branch_count"),"same descriptors supply focused LAB fields")
	panel.controls.main_branch_count.value=10
	check(panel.recipe.parameters.main_branch_count==10 and panel.creation==null,"input changes draft without rebuilding")
	panel.undo_parameters();check(panel.recipe.parameters.main_branch_count==8,"parameter Undo")
	panel.redo_parameters();check(panel.recipe.parameters.main_branch_count==10,"parameter Redo")
	panel.prepare();check(panel.creation!=null,"existing prepared-preview transaction")
	if panel.creation!=null:
		check(panel.creation.recipe.structure.parameters.main_branch_count==10,"prepared recipe stores regenerated hierarchy")
		var baked:=Generator.build(panel.creation.recipe,Color.WHITE,{},"Exact",panel.creation.source.model_id)
		check(baked.geometry.voxels==panel.creation.source.voxels,"preview equals saved recipe output")
	panel.discard();check(panel.recipe.parameters.main_branch_count==8 and panel.creation==null,"discard restores recipe and removes preview")
	check(first.geometry.voxels==repeat.geometry.voxels,"original Source remains unchanged")
	panel.free()
	print("TREE_PARAMETRIC_TEST ","PASS" if errors.is_empty() else errors," counts=",counts)
	quit(0 if errors.is_empty() else 1)


func check_forked_oak() -> void:
	var recipe := recipe_for(6, 2, 3)
	recipe.parameters.oak_branch_form = 3
	var frozen := Generator.freeze_structure(recipe)
	if frozen.has("error"):
		check(false, str(frozen.error))
		return
	recipe = frozen.recipe
	recipe.parameters.oak_branch_form = Provider.FORKED_OAK_FORM
	var built := Generator.build(recipe, Color.WHITE, {}, "Forked oak", "forked_oak")
	if built.has("error"):
		check(false, str(built.error))
		return
	check(Provider.structure_errors(built.structure).is_empty(), "forked oak rebuilds a valid saved hierarchy")
	var lines: Array = built.structure.lines
	var leaders := lines.filter(func(line: Dictionary) -> bool: return line.order == 1 and line.t0 == 0.0)
	check(leaders.size() == 2 and leaders.all(func(line: Dictionary) -> bool:
		return line.parent_id == 0 and line.parent_t == 1.0), "two independent leaders start on the same trunk endpoint")
	for id in [1, 2]:
		var laterals := lines.filter(func(line: Dictionary) -> bool: return line.parent_id == id and line.t0 == 0.0)
		check(laterals.size() == 3, "each leader carries three branches")
	var saved_fork: Resource = recipe.duplicate(true)
	saved_fork.structure = built.structure.duplicate(true)
	var legacy: Resource = saved_fork.duplicate(true)
	legacy.parameters.erase("oak_root_collar")
	legacy.structure.parameters.erase("oak_root_collar")
	var reopened := Generator.build(legacy, Color.WHITE, {}, "Saved oak", "saved_oak")
	check(not reopened.has("error") and reopened.geometry.voxels == built.geometry.voxels
		and reopened.geometry.collision_voxels == built.geometry.collision_voxels,
		"fork saved before collar control keeps wood and collision")
	var proposed: Resource = saved_fork.duplicate(true)
	proposed.parameters.oak_root_collar = true
	var collared := Generator.build(proposed, Color.WHITE, {}, "Root collar", "root_collar")
	check(not collared.has("error"), "root collar regenerates a frozen oak")
	if not collared.has("error"):
		var combined: Array = collared.structure.lines
		var roots := combined.filter(func(line: Dictionary) -> bool: return line.order < 0 and line.t1 == 1.0)
		var upper := combined.filter(func(line: Dictionary) -> bool: return line.order > 0)
		var previous_upper := lines.filter(func(line: Dictionary) -> bool: return line.order > 0)
		check(Provider.structure_errors(collared.structure).is_empty() and collared.geometry.validation_errors().is_empty(),
			"new root collar is a valid Source and hierarchy")
		check(combined[0].r0 > lines[0].r0 and roots.size() == 4 and roots.all(func(line: Dictionary) -> bool:
			return line.finish.y < 0.0), "broader bole and four tapered roots enter the soil")
		check(upper == previous_upper, "root collar preserves the above-ground branch supports")
		proposed.structure = collared.structure.duplicate(true)
		var test_dir := "user://tree-root-collar-%d" % Time.get_ticks_usec()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(test_dir))
		var test_path := test_dir.path_join("root_collar.tres")
		check(ResourceSaver.save(proposed, test_path) == OK, "root collar recipe saves")
		var disk := ResourceLoader.load(test_path, "", ResourceLoader.CACHE_MODE_IGNORE)
		var again := Generator.build(disk, Color.WHITE, {}, "Root collar", "root_collar")
		check(not again.has("error"), "root collar recipe reopens")
		if not again.has("error"):
			var surface := preload("res://scripts/ember_tree_surface.gd")
			check(surface.same_values(again.structure.lines, combined), "root collar supports survive recipe text precision")
			check(again.geometry.collision_voxels == collared.geometry.collision_voxels, "root collar collision survives recipe reopen")
		var fields := Generator.editing_fields(disk)
		check(fields.any(func(field: Dictionary) -> bool: return field.key == "oak_root_collar")
			and fields.any(func(field: Dictionary) -> bool: return field.key == "root_flare"), "author can tune root collar from the existing recipe panel")
		var panel := RecipePanel.new()
		root.add_child(panel)
		panel.recipe_directory = test_dir
		var field_keys: Array[String] = ["oak_root_collar", "root_flare"]
		var opened := panel.open_source(collared.geometry, {"field_keys": field_keys})
		check(opened and panel.controls.has("oak_root_collar"), "recipe panel opens the collar controls")
		if opened and panel.controls.has("oak_root_collar"):
			panel.controls.oak_root_collar.button_pressed = false
			check(not panel.recipe.parameters.oak_root_collar, "collar switch changes the draft")
			panel.undo_parameters()
			check(panel.recipe.parameters.oak_root_collar, "collar switch undo restores on")
			panel.redo_parameters()
			check(not panel.recipe.parameters.oak_root_collar, "collar switch redo restores off")
			panel.discard()
			check(panel.recipe.parameters.oak_root_collar, "discard restores the saved collar")
		panel.free()
	var old_as_fork: Dictionary = recipe.structure.duplicate(true)
	old_as_fork.parameters.oak_branch_form = Provider.FORKED_OAK_FORM
	check(not Provider.structure_errors(old_as_fork).is_empty(), "ordinary branches cannot be loaded as a two-leader fork")


func check_oak_growth() -> void:
	var recipe: Resource = load("res://content/editor/voxel_generators/vox_painted_oak.tres").duplicate(true)
	recipe.parameters.merge({"oak_branch_form": Provider.FORKED_OAK_FORM, "main_branch_count": 10,
		"branch_splits": 3, "branch_levels": 4, "branch_count_variation": 51,
		"oak_root_collar": true, "tree_leaf_layout": 2, "tree_leaf_density": 76,
		"tree_bark_texture": "res://content/tree_artwork/bark/339e7860281e25e24f237c511d42fd4560ac8f3814171b3678c0726dcb73a79e.res"}, true)
	var legacy := Generator.freeze_structure(recipe)
	check(not legacy.has("error"), "baseline fork freezes")
	if legacy.has("error"):
		return
	recipe = legacy.recipe
	recipe.parameters.erase("oak_crown_growth")
	recipe.structure.parameters.erase("oak_crown_growth")
	var before := Generator.build(recipe, Color.WHITE, {}, "Oak growth", "oak_growth")
	check(not before.has("error"), "old fork without the growth field opens")
	if before.has("error"):
		return
	recipe.parameters.oak_crown_growth = true
	var built := Generator.build(recipe, Color.WHITE, {}, "Oak growth", "oak_growth")
	check(not built.has("error"), "growth setting rebuilds a frozen fork")
	if built.has("error"):
		return
	var model: Dictionary = built.geometry.to_definition().model
	check(Surface.active(model), "new growth publishes the painted tree surface")
	if not Surface.active(model):
		return
	var branches := Geometry.branches(built.structure)
	var buds := branches.filter(func(branch: Dictionary) -> bool:
		return branch.order >= 3 and branch.attachment < 0.9)
	check(Provider.structure_errors(built.structure).is_empty() and built.geometry.validation_errors().is_empty()
		and built.structure.lines.size() <= 768 and built.structure.groups.size() <= 128 and buds.size() > 10
		and built.structure.lines != before.structure.lines and built.geometry.collision_voxels != before.geometry.collision_voxels,
		"new lateral buds change valid bounded supports and collision")
	var roots := branches.filter(func(branch: Dictionary) -> bool: return branch.order < 0)
	var legacy_roots := Geometry.branches(before.structure).filter(func(branch: Dictionary) -> bool: return branch.order < 0)
	check(roots.map(func(branch: Dictionary) -> Array: return branch.path) ==
		legacy_roots.map(func(branch: Dictionary) -> Array: return branch.path), "branch growth preserves the root paths")
	var leaves := Surface.leaf_layout(model)
	var data: Dictionary = model.treeSurface
	var offset := Vector3(data.pivot.x, 0, data.pivot.y)
	check(leaves.cards > 100 and leaves.roots.all(func(leaf: Dictionary) -> bool:
		return leaf.point.distance_to((Geometry.point_at(branches[leaf.branch], leaf.t) + offset) / data.settings.density) < 0.0001),
		"all cards stay rooted on the new woody shoots")
	var mesh := Surface.build(model)
	var bark := mesh.surface_get_material(0) as ShaderMaterial
	check(is_equal_approx(float(bark.get_shader_parameter("painted_bark_period_m")), 2.20),
		"soft oak artwork carries its authored repeat into the actual surface")
	var repeat := Generator.build(recipe, Color.WHITE, {}, "Oak growth", "oak_growth")
	check(not repeat.has("error") and repeat.structure.lines == built.structure.lines, "new growth is deterministic")
	var second: Resource = recipe.duplicate(true)
	second.seed = 31
	var another := Generator.build(second, Color.WHITE, {}, "Second oak", "oak_growth_second")
	check(not another.has("error") and Provider.structure_errors(another.structure).is_empty()
		and another.structure.lines != built.structure.lines, "a different seed gives a different valid crown")

	var test_dir := "user://tree-crown-growth-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(test_dir))
	var saved_path := test_dir.path_join("oak.tres")
	recipe.structure = built.structure.duplicate(true)
	check(ResourceSaver.save(recipe, saved_path) == OK, "growth recipe saves")
	var disk := ResourceLoader.load(saved_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	var reopened := Generator.build(disk, Color.WHITE, {}, "Oak growth", "oak_growth")
	check(not reopened.has("error") and Surface.same_values(reopened.structure.lines, built.structure.lines)
		and reopened.geometry.collision_voxels == built.geometry.collision_voxels,
		"growth recipe reopens with the same supports and collision")
	disk.parameters.oak_crown_growth = false
	var restored := Generator.build(disk, Color.WHITE, {}, "Oak growth", "oak_growth")
	check(not restored.has("error") and restored.geometry.voxels == before.geometry.voxels,
		"turning off new growth restores the previous fork")
	disk.parameters.erase("oak_crown_growth")
	disk.structure = before.structure.duplicate(true)
	disk.structure.parameters.erase("oak_crown_growth")
	check(ResourceSaver.save(disk, test_dir.path_join("oak_growth.tres")) == OK, "editor fixture has a legacy recipe")
	var panel := RecipePanel.new()
	root.add_child(panel)
	panel.recipe_directory = test_dir
	var field_keys: Array[String] = ["oak_crown_growth"]
	var opened := panel.open_source(before.geometry, {"field_keys": field_keys})
	check(opened and panel.controls.has("oak_crown_growth"), "existing editor opens the growth setting on old forks")
	if opened and panel.controls.has("oak_crown_growth"):
		panel.controls.oak_crown_growth.button_pressed = true
		check(panel.recipe.parameters.oak_crown_growth, "editor enables oak growth")
		panel.undo_parameters()
		check(not panel.recipe.parameters.oak_crown_growth, "undo restores the previous crown")
		panel.redo_parameters()
		check(panel.recipe.parameters.oak_crown_growth, "redo restores new growth")
		panel.discard()
		check(not panel.recipe.parameters.oak_crown_growth, "discard restores the saved fork")
	panel.free()
