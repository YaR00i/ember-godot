extends SceneTree

const Generator = preload("res://addons/ember_import/ember_voxel_generator.gd")
const Provider = preload("res://addons/ember_import/ember_voxel_large_tree_generator.gd")
const Surface = preload("res://scripts/ember_tree_surface.gd")
const Geometry = preload("res://scripts/ember_tree_surface_geometry.gd")
const Species = preload("res://scripts/ember_tree_species.gd")
const RecipePanel = preload("res://addons/ember_import/ember_voxel_generator_panel.gd")
const Creation = preload("res://addons/ember_import/ember_voxel_tree_object_creation.gd")

var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
		push_error(message)

func run() -> void:
	var presets := Generator.creation_presets(Generator.LARGE_TREE)
	check_oak_leader(presets[1].recipe)
	check_individual_branches(presets)
	for kind in presets.size():
		var recipe: Resource = presets[kind].recipe
		recipe.parameters.tree_leaf_layout = 3
		recipe.parameters.tree_leaf_atlas = 3
		var built := Generator.build(recipe, Color.WHITE, {}, Species.TITLES[kind])
		if built.has("error"):
			check(false, str(built.error))
			continue
		var layout := Surface.leaf_layout(built.geometry.to_definition().model)
		check(layout.cards > 0 and roots_on_branches(built.geometry.tree_surface, layout),
			"custom foliage attached to shoots of species %d" % kind)

	var oak: Resource = presets[1].recipe.duplicate(true)
	oak.parameters.merge({"oak_branch_form": Provider.FORKED_OAK_FORM, "main_branch_count": 6,
		"branch_splits": 2, "branch_levels": 3, "tree_leaf_atlas": 2, "tree_leaf_layout": 1,
		"tree_leaf_size": 100, "tree_leaf_clumping": 50, "tree_leaf_tip_bias": 50, "tree_leaf_density": 100}, true)
	var original := Generator.build(oak, Color.WHITE, {}, "Foliage", "leaf_controls_oak")
	if original.has("error"):
		check(false, str(original.error))
		finish()
		return
	var model: Dictionary = original.geometry.to_definition().model
	var settings: Dictionary = model.treeSurface.settings
	var reference := Surface.leaf_layout(model)
	settings.tree_leaf_size = 150
	var larger := Surface.leaf_layout(model)
	check(reference.cards == larger.cards and is_equal_approx(larger.roots[0].patch.width, reference.roots[0].patch.width * 1.5),
		"leaf size changes dimensions with the same cards")
	check(larger.roots[0].point == reference.roots[0].point, "size preserves attachment")
	settings.tree_leaf_size = 100
	settings.tree_leaf_clumping = 100
	var bunched := Surface.leaf_layout(model)
	check(bunched.cards == reference.cards and site_span(bunched) < site_span(reference) * 0.65,
		"clumping moves cards together independently of density")
	settings.tree_leaf_clumping = 50
	settings.tree_leaf_tip_bias = 92
	var tips := Surface.leaf_layout(model)
	check(tips.roots[0].t > reference.roots[0].t and roots_on_branches(model.treeSurface, tips),
		"position slides along the existing shoots")
	settings.tree_leaf_tip_bias = 50
	settings.tree_leaf_density = 24
	var sparse := Surface.leaf_layout(model)
	check(sparse.cards > 0 and sparse.cards < reference.cards, "density removes sites")
	settings.tree_leaf_density = 100
	settings.tree_leaf_layout = 2
	var crossed := Surface.leaf_layout(model)
	check(crossed.cards > reference.cards and absf(crossed.roots[0].patch.normal.dot(crossed.roots[1].patch.normal)) < 0.01,
		"crossed planes share a site and are perpendicular")
	settings.tree_leaf_layout = 3
	var overlapped := Surface.leaf_layout(model)
	check(overlapped.cards > crossed.cards and overlapped.roots[0].patch.forward != crossed.roots[0].patch.forward,
		"overlap has independent arrangement")
	settings.tree_leaf_local = {"1": 0}
	var local := Surface.leaf_layout(model)
	check(local.cards < overlapped.cards and local.roots.all(func(site: Dictionary) -> bool: return site.patch.owner != 1),
		"per-branch overrides also work with custom layouts")
	var art_paths := {}
	for atlas in range(1, Surface.LEAF_ATLASES.size()):
		settings.tree_leaf_atlas = atlas
		var path := Surface.leaf_art_path(settings)
		check(ResourceLoader.exists(path), "selectable atlas can be loaded")
		art_paths[path] = true
	check(art_paths.size() == 7, "artwork selection changes atlas")
	check(revision_roundtrip(oak, original.geometry), "native preview and publication preserve foliage controls")
	finish()

func check_oak_leader(preset: Resource) -> void:
	for form in [2, 4]:
		var recipe := preset.duplicate(true)
		recipe.parameters.merge({"oak_branch_form": form, "main_branch_count": 6, "branch_levels": 3,
			"branch_splits": 2}, true)
		var built := Generator.build(recipe, Color.WHITE, {}, "Oak leader", "oak_leader_%d" % form)
		if built.has("error"):
			check(false, str(built.error))
			continue
		var model: Dictionary = built.geometry.to_definition().model
		for placement in [0, 3]:
			model.treeSurface.settings.tree_leaf_layout = placement
			var foliage := Surface.leaf_layout(model)
			var tip_cards: Array = foliage.roots.filter(func(root: Dictionary) -> bool:
				return root.branch == 0 and root.t >= 0.95)
			check(tip_cards.size() >= 2 and roots_on_branches(model.treeSurface, foliage),
				"oak form %d layout %d retains anchored foliage on the leader at default density" % [form, placement])
		model.treeSurface.settings.tree_leaf_density = 0
		check(Surface.leaf_layout(model).cards == 0, "zero density removes leader foliage")

func check_individual_branches(presets: Array) -> void:
	for profile in [[0, 0], [1, 2], [1, Provider.FORKED_OAK_FORM], [2, 0], [3, 0], [4, 0]]:
		var kind := int(profile[0])
		var form := int(profile[1])
		var preset: Resource = presets[kind].recipe
		var recipe := preset.duplicate(true)
		recipe.parameters.merge({"main_branch_count": 6, "branch_levels": 3, "branch_splits": 2,
			"tree_leaf_layout": 0 if kind in [0, 4] else 3, "tree_leaf_density": 75}, true)
		if kind == 1:
			recipe.parameters.oak_branch_form = form
		var frozen := Generator.freeze_structure(recipe)
		if frozen.has("error"):
			check(false, str(frozen.error))
			continue
		recipe = frozen.recipe
		var baseline := Generator.build(recipe, Color.WHITE, {}, "Before", "branch_edits")
		var base_model: Dictionary = baseline.geometry.to_definition().model
		var base_layout := Surface.leaf_layout(base_model)
		recipe.parameters.tree_branch_revision = Surface.revision(recipe.parameters, recipe.seed)
		recipe.parameters.tree_branch_edits = {"1": {"density": 0}}
		var cut := Generator.build(recipe, Color.WHITE, {}, "Pruned", "branch_edits")
		var cut_layout := Surface.leaf_layout(cut.geometry.to_definition().model)
		check(cut_layout.roots.all(func(site: Dictionary) -> bool: return site.branch != 1), "zero clears only the selected branch")
		check(other_branch_patches(cut_layout, 1) == other_branch_patches(base_layout, 1), "removing leaves preserves neighboring patches")
		recipe.parameters.tree_branch_edits = {"1": {"density": 100, "shift": -25, "variant": 2}}
		var changed := Generator.build(recipe, Color.WHITE, {}, "Moved", "branch_edits")
		var changed_model: Dictionary = changed.geometry.to_definition().model
		var changed_layout := Surface.leaf_layout(changed_model)
		check(other_branch_patches(changed_layout, 1) == other_branch_patches(base_layout, 1), "reroll and slide are isolated")
		var changed_leaves: Array = changed_layout.roots.filter(func(site: Dictionary) -> bool: return site.branch == 1)
		check(changed_leaves.any(func(site: Dictionary) -> bool: return float(site.t) < float(site.site_t) - 0.15),
			"slid leaves move toward the branch base for species %d" % kind)
		check(roots_on_branches(changed_model.treeSurface, changed_layout), "slid leaves remain attached for species %d" % kind)
		recipe.parameters.tree_branch_edits["1"]["shoots"] = 1
		recipe.parameters.tree_branch_edits["1/1"] = {"density": 0}
		var grown := Generator.build(recipe, Color.WHITE, {}, "Added shoot", "branch_edits")
		if grown.has("error"):
			check(false, str(grown.error))
			continue
		var structure: Dictionary = grown.geometry.tree_surface.structure
		var added := Geometry.branches(structure).filter(func(branch: Dictionary) -> bool: return branch.get("edit_key") == "1/1")
		check(added.size() == 1 and added[0].parent == 1 and Surface.validation_errors(grown.geometry.tree_surface).is_empty(),
			"added branch is part of the validated prefab structure")
		check(Surface.same_values(structure.lines.slice(0, baseline.structure.lines.size()), baseline.structure.lines),
			"adding a shoot preserves the original branch geometry")
		var grown_layout := Surface.leaf_layout(grown.geometry.to_definition().model)
		check(added.size() == 1 and grown_layout.roots.all(func(site: Dictionary) -> bool: return site.branch != added[0].id),
			"added shoots are addressable for their own edits")
		recipe.structure = structure
		recipe.parameters.tree_branch_edits["1/1"] = {"density": 100, "attachment": 34, "yaw": 80, "pitch": 49, "shoots": 1}
		var moved := Generator.build(recipe, Color.WHITE, {}, "Moved shoot", "branch_edits")
		if moved.has("error"):
			check(false, str(moved.error))
			continue
		var moved_model: Dictionary = moved.geometry.to_definition().model
		var moved_branches := Geometry.branches(moved.structure)
		var shoot: Dictionary = moved_branches.filter(func(branch: Dictionary) -> bool: return branch.get("edit_key") == "1/1")[0]
		var tangent := (Geometry.point_at(moved_branches[1], 0.46) - Geometry.point_at(moved_branches[1], 0.34)).normalized()
		var heading := Vector3(tangent.x, 0, tangent.z).normalized().rotated(Vector3.UP, deg_to_rad(80.0))
		var expected_axis := (heading + Vector3.UP * tan(deg_to_rad(49.0))).normalized()
		var actual_axis: Vector3 = (shoot.path[-1] - shoot.path[0]).normalized()
		check(is_equal_approx(shoot.attachment, 0.34) and shoot.path[0].distance_to(Geometry.point_at(moved_branches[1], 0.34)) < 0.001,
			"attachment follows the actual parent branch")
		check(actual_axis.dot(expected_axis) > 0.9999 and shoot.path[-1].distance_to(added[0].path[-1]) > 0.1,
			"yaw and pitch change the generated shoot axis")
		check(Surface.validation_errors(moved.geometry.tree_surface).is_empty() and roots_on_branches(moved_model.treeSurface, Surface.leaf_layout(moved_model)),
			"moving a shoot keeps its child and foliage attached to the rebuilt structure")
		check(Surface.same_values(moved.structure.lines.slice(0, baseline.structure.lines.size()), baseline.structure.lines),
			"moving a shoot preserves unrelated wood")


func other_branch_patches(layout: Dictionary, except: int) -> Array:
	return layout.roots.filter(func(site: Dictionary) -> bool: return site.branch != except).map(
		func(site: Dictionary) -> Array: return [site.branch, site.t, site.patch])


func roots_on_branches(data: Dictionary, leaf_layout: Dictionary) -> bool:
	var branches := Geometry.branches(data.structure)
	var offset := Vector3(data.pivot.x, 0, data.pivot.y)
	for root: Dictionary in leaf_layout.roots:
		var expected := (Geometry.point_at(branches[root.branch], root.t) + offset) / float(data.settings.density)
		if (root.get("attachment", root.point) as Vector3).distance_to(expected) > 0.0001:
			return false
	return true

func site_span(layout: Dictionary) -> float:
	var branch: int = layout.roots[0].branch
	var low := 1.0
	var high := 0.0
	for site: Dictionary in layout.roots:
		if site.branch == branch:
			low = minf(low, site.t)
			high = maxf(high, site.t)
	return high - low

func revision_roundtrip(recipe: Resource, source: EmberVoxelModelResource) -> bool:
	var directory := "user://tree-foliage-controls-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var saved_path := Creation.recipe_path(source.model_id, directory)
	if ResourceSaver.save(recipe, saved_path) != OK:
		return false
	var panel := RecipePanel.new()
	root.add_child(panel)
	panel.recipe_directory = directory
	var keys := ["tree_leaf_atlas", "tree_bark_texture", "tree_leaf_layout", "tree_leaf_size", "tree_leaf_clumping",
		"tree_leaf_tip_bias", "tree_leaf_density", "tree_leaf_local"]
	if not panel.open_source(source, {"field_keys": keys + ["tree_branch_edits"], "source_directory": directory.path_join("sources"),
		"prefab_directory": directory.path_join("prefabs")}):
		panel.free()
		return false
	var creation_fields := Generator.creation_fields(Generator.LARGE_TREE, recipe)
	for key in keys:
		check(panel.controls.has(key) and creation_fields.any(func(field: Dictionary) -> bool: return field.key == key),
			"control appears in creation and recipe panels: " + key)
	var authored := {"tree_leaf_atlas": 3, "tree_bark_texture": 3, "tree_leaf_layout": 3, "tree_leaf_size": 125,
		"tree_leaf_clumping": 76, "tree_leaf_tip_bias": 67, "tree_leaf_density": 64}
	var shelf := panel.controls.tree_leaf_atlas as ItemList
	check(shelf != null and shelf.item_count >= 9, "native foliage shelf lists the atlases and import action")
	for index in Surface.LEAF_ATLASES.size():
		check(shelf.get_item_icon(index) != null, "atlas tile has a real preview")
	shelf.select(3)
	shelf.item_selected.emit(3)
	check(panel.recipe.parameters.tree_leaf_atlas == 3, "clicking the atlas tile updates the recipe")
	var bark_shelf := panel.controls.tree_bark_texture as ItemList
	check(bark_shelf != null and bark_shelf.item_count >= 7, "native bark shelf lists the bark textures and import action")
	bark_shelf.select(3)
	bark_shelf.item_selected.emit(3)
	check(panel.recipe.parameters.tree_bark_texture == 3, "clicking the bark tile updates the recipe")
	for key in authored:
		panel.set_parameter(key, authored[key])
	var branch = panel.controls.tree_branch_edits
	for index in range(1, branch.branches.item_count):
		if branch.branches.get_item_metadata(index) == "1":
			branch.branches.select(index)
			branch.branches.item_selected.emit(index)
			break
	branch.add_shoot.pressed.emit()
	branch.local_density.button_pressed = true
	branch.shift.value = -20
	branch.reroll.pressed.emit()
	panel.undo_parameters()
	check(not panel.recipe.parameters.tree_branch_edits["1"].has("variant"), "branch edits use recipe Undo")
	panel.redo_parameters()
	var before_wood := Generator.build(panel.recipe, Color.WHITE, {}, "Original branch", source.model_id)
	check(branch._shoot_form.visible and branch._shoot_controls.yaw.get_parent().visible and not branch._shoot_controls.attachment.get_parent().visible,
		"existing branch exposes its own controls")
	branch._shoot_controls.yaw.value = 20
	branch._shoot_controls.pitch.value = -8
	branch._shoot_controls.length_percent.value = 92
	panel.undo_parameters()
	check(not panel.recipe.parameters.tree_branch_edits["1"].has("length_percent"), "existing branch length uses recipe Undo")
	panel.redo_parameters()
	var after_wood := Generator.build(panel.recipe, Color.WHITE, {}, "Edited branch", source.model_id)
	if not before_wood.has("error") and not after_wood.has("error"):
		var old_plan := Geometry.branches(before_wood.structure)
		var edited_plan := Geometry.branches(after_wood.structure)
		var old_path: Array = old_plan[1].path
		var edited_path: Array = edited_plan[1].path
		check(old_path[0].distance_to(edited_path[0]) < 0.002 and edited_path[-1].distance_to(old_path[-1]) > 0.1,
			"existing branch bends at its original anchor")
		check(absf(edited_path[-1].distance_to(edited_path[0]) / old_path[-1].distance_to(old_path[0]) - 0.92) < 0.001,
			"existing branch length changes by the requested factor")
		check(Provider.structure_errors(after_wood.structure).is_empty(), "moving an existing branch keeps its descendants attached")
	else:
		check(false, "existing branch edit can rebuild: " + str(after_wood.get("error", before_wood.get("error"))))
	check(branch.select_key("1/1"), "added shoot can be selected by its stable key")
	branch._shoot_controls.attachment.value = 35
	branch._shoot_controls.yaw.value = 85
	branch._shoot_controls.pitch.value = 50
	panel.undo_parameters()
	check(not panel.recipe.parameters.tree_branch_edits["1/1"].has("pitch"), "shoot placement uses recipe Undo")
	panel.redo_parameters()
	panel.prepare()
	if panel.creation == null:
		panel.free()
		return false
	var holder := Node3D.new()
	root.add_child(holder)
	var history := UndoRedo.new()
	var creation: Creation = panel.creation
	var ok := creation.save_to_library(holder, history)
	if ok:
		var saved := Creation.load_recipe(creation.source.model_id, directory)
		for key in authored:
			ok = ok and saved.parameters[key] == authored[key]
		var result := Generator.build(saved, Color.WHITE, {}, "Reopened", creation.source.model_id)
		ok = ok and not result.has("error") and Surface.same_values(result.structure.lines, creation.source.tree_surface.structure.lines)
		ok = ok and saved.parameters.tree_branch_edits.get("1") == {"density": 100, "shift": -20, "variant": 1, "shoots": 1, "yaw": 20, "pitch": -8, "length_percent": 92}
		ok = ok and saved.parameters.tree_branch_edits.get("1/1") == {"attachment": 35, "yaw": 85, "pitch": 50}
		ok = ok and Surface.leaf_art_path(result.geometry.tree_surface.settings).ends_with("v10_lobed.res")
		ok = ok and Surface.bark_art_path(result.geometry.tree_surface.settings) == Species.BIRCH_BARK
	holder.free()
	history.free()
	panel.free()
	return ok

func finish() -> void:
	print("TREE FOLIAGE CONTROLS ", "PASS" if errors.is_empty() else errors)
	quit(0 if errors.is_empty() else 1)
