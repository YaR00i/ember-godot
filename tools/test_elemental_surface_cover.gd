extends "res://tools/test_wall_moss.gd"

const Cover := preload("res://scripts/ember_surface_cover.gd")
const Encounter := preload("res://scripts/ember_field_encounter.gd")
const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const Terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")
const BattleView := preload("res://scenes/prototypes/combat_grid_3d_world.tscn")
const SavePath := "user://ember_elemental_surface_fixture.tscn"


func _run() -> void:
	var scene := Node3D.new()
	scene.name = "ElementalCoverFixture"
	var map := EmberMapLoader.new()
	map.name = "Map"
	map.compact_terrain = _terrain()
	map.compact_ground_style = 1
	scene.add_child(map)
	map.owner = scene
	var props := Node3D.new()
	props.name = "Props"
	map.add_child(props)
	props.owner = scene
	var asset := _unprepared_instance()
	props.add_child(asset)
	asset.owner = scene
	asset.position = Vector3(45, 6, 24)
	root.add_child(scene)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-38, 28, 0)
	scene.add_child(light)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.look_at_from_position(Vector3(33, 42, 70), Vector3(33, 5, 34))
	camera.make_current()
	var history := UndoRedo.new()
	var brush := Brush.new()
	root.add_child(brush)
	var brush_panel := brush.build_panel()
	brush.add_child(brush_panel)
	brush_panel.hide()
	brush.activate_details(scene, map, history)
	brush.radius_m = 0.42
	brush.spacing_blocks = 0.09
	brush.density_per_m2 = 200.0
	var projection := map._visual_surface_projection
	var deadline := Time.get_ticks_msec() + 30000
	while projection.pending_tile_count() > 0 and Time.get_ticks_msec() < deadline:
		await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	brush.detail_kind = Cover.WET
	var wet_start := Vector3(24, 5, 40)
	var wet_end := Vector3(40, 5, 40)
	_press(brush, camera, wet_start, true)
	_drag(brush, camera, wet_end)
	_press(brush, camera, wet_end, false)
	_stamp(brush, Vector3(56, 5, 8))
	brush.detail_kind = Cover.ICE
	_stamp(brush, Vector3(24, 5, 24))
	_stamp(brush, Vector3(45, 7, 24))
	_check(asset.get_node_or_null("SurfaceIce") != null, "ice paints an unprepared nested mesh")
	brush.detail_kind = Cover.WET
	_stamp(brush, Vector3(45, 7, 24))
	_check(asset.get_node_or_null("SurfaceWet") != null, "wet finish paints the same mesh")
	var wet_mask: PackedByteArray = asset.get_node("SurfaceWet").moss_mask.duplicate()
	brush.erase = true
	_stamp(brush, Vector3(45, 7, 24))
	_check(asset.get_node("SurfaceWet").moss_mask != wet_mask, "eraser reduces wet coverage")
	history.undo()
	_check(asset.get_node("SurfaceWet").moss_mask == wet_mask, "undo restores erased wet coating")
	history.undo()
	_check(asset.get_node_or_null("SurfaceWet") == null, "undo removes the wet mesh coating")
	history.redo()
	_check(asset.get_node_or_null("SurfaceWet") != null, "redo restores the wet mesh coating")
	brush.erase = false
	brush.detail_kind = Cover.FIRE
	_stamp(brush, Vector3(24, 5, 56))
	_stamp(brush, Vector3(40, 5, 56))
	_stamp(brush, Vector3(8, 5, 8))
	_stamp(brush, Vector3(45, 7, 24))
	_check(asset.get_node_or_null("SurfaceFire") != null, "fire uses the shared unprepared-mesh brush")
	brush.select_kind(Cover.CRYSTAL - 1)
	_check(brush.detail_kind == Cover.CRYSTAL, "crystallization selects the shared coating brush")
	_stamp(brush, Vector3(24, 5, 8))
	_stamp(brush, Vector3(40, 5, 8))
	_stamp(brush, Vector3(45, 7, 24))
	var crystal_target := asset.get_node_or_null("SurfaceCrystal")
	_check(crystal_target != null, "crystallization paints an unprepared nested mesh")
	if crystal_target != null:
		_check(crystal_target._tufts != null and crystal_target._tufts.mesh != null,
			"crystal groups grow outward from the mesh")
		var crystal_mask: PackedByteArray = crystal_target.moss_mask.duplicate()
		brush.erase = true
		_stamp(brush, Vector3(45, 7, 24))
		_check(crystal_target.moss_mask != crystal_mask, "eraser removes crystal coverage")
		history.undo()
		_check(crystal_target.moss_mask == crystal_mask, "undo restores crystal coverage")
		history.redo()
		_check(crystal_target.moss_mask != crystal_mask, "redo repeats crystal erasure")
		history.undo()
		brush.erase = false
	_press(brush, camera, Vector3(8, 5, 24), true)
	brush.cancel_stroke()
	_check(brush.commit_stroke() == 0, "cancel discards the crystal stroke")
	brush.select_kind(Cover.SMOLDER - 1)
	_stamp(brush, Vector3(56, 5, 56))
	_stamp(brush, Vector3(45, 7, 24))
	_check(asset.has_node("SurfaceSmolder"), "smoldering ground uses the shared mesh brush")
	brush.select_kind(Cover.SMOLDER_SOIL - 1)
	_stamp(brush, Vector3(56, 5, 24))
	_stamp(brush, Vector3(45, 7, 24))
	_check(asset.has_node("SurfaceSmolderSoil"), "smoldering soil is selectable and paints the same mesh")
	brush.detail_kind = Cover.WET
	var surfaces := Encounter.painted_surface_cells(map, 7, 5, Vector3.ZERO, {})
	_press(brush, camera, Vector3(8, 5, 40), true)
	brush.cancel_stroke()
	_check(brush.commit_stroke() == 0 and Encounter.painted_surface_cells(map, 7, 5, Vector3.ZERO, {}) == surfaces,
		"cancelled ground stroke does not enter battle state")
	var chosen := Vector2i(1, 2)
	var connected := Vector2i(2, 2)
	var separate := Vector2i(3, 0)
	var drawn_ice := Vector2i(1, 1)
	var fire_cell := Vector2i(1, 3)
	var linked_fire := Vector2i(2, 3)
	var separate_fire := Vector2i(0, 0)
	_check(surfaces.get(chosen) == "wet" and surfaces.get(connected) == "wet", "one wet stroke reaches two battle cells")
	_check(surfaces.get(separate) == "wet" and surfaces.get(drawn_ice) == "frozen", "separate puddle and painted ice project")
	_check(surfaces.get(fire_cell) == "burning_leaves" and surfaces.get(linked_fire) == "burning_leaves"
		and surfaces.get(separate_fire) == "burning_leaves", "painted fire projects into two distinct areas: " + str(surfaces))
	_check(surfaces.get(Vector2i(1, 0)) == "crystallized" and surfaces.get(Vector2i(2, 0)) == "crystallized"
		and not surfaces.has(Vector2i(0, 1)), "two crystal cells project and a cancelled cell stays clear: " + str(surfaces))
	_check(surfaces.get(Vector2i(3, 3)) == "smoldering_ground", "charcoal projects as its own finish")
	_check(surfaces.get(Vector2i(3, 1)) == "smoldering_soil", "soil projects as a distinct finish")
	var packed := PackedScene.new()
	_check(packed.pack(scene) == OK and ResourceSaver.save(packed, SavePath) == OK, "save authored surfaces")
	brush.deactivate()
	brush.free()
	history.free()
	scene.free()
	scene = (ResourceLoader.load(SavePath, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	root.add_child(scene)
	map = scene.get_node("Map")
	await process_frame
	_check(Encounter.painted_surface_cells(map, 7, 5, Vector3.ZERO, {}) == surfaces, "reopen restores all painted footprints")
	_check(scene.has_node("Map/Props/Imported/SurfaceIce"), "reopen restores mesh ice")
	_check(scene.has_node("Map/Props/Imported/SurfaceFire"), "reopen restores mesh fire")
	_check(scene.has_node("Map/Props/Imported/SurfaceCrystal"), "reopen restores mesh crystal")
	_check(scene.has_node("Map/Props/Imported/SurfaceSmolder"), "reopen restores mesh charcoal")
	_check(scene.has_node("Map/Props/Imported/SurfaceSmolderSoil"), "reopen restores mesh soil")
	var finished := {}
	var render_deadline := Time.get_ticks_msec() + 15000
	while finished.size() < 6 and Time.get_ticks_msec() < render_deadline:
		await process_frame
		for patch in map.get_node("Props").get_children():
			if "detail_kind" not in patch or not Cover.is_elemental(patch.detail_kind): continue
			if not patch.validation_errors().is_empty(): continue
			if patch.detail_kind == Cover.FIRE or Cover.is_visual(patch.detail_kind):
				if patch._folded_leaves != null and patch._folded_leaves.visible:
					finished[patch.detail_kind] = patch
				continue
			var decal: Decal = patch._leaf_decal
			if decal == null or not decal.visible or decal.texture_orm == null: continue
			if patch.detail_kind == Cover.WET and (patch._folded_leaves == null or patch._folded_leaves.mesh == null): continue
			finished[patch.detail_kind] = true
	_check(finished.size() == 6, "reopened elemental patches produce visible render layers")
	var soil_patch: Node = finished.get(Cover.SMOLDER_SOIL)
	if soil_patch != null:
		var soil_material: ShaderMaterial = soil_patch._folded_leaves.material_override
		_check(soil_material.get_shader_parameter("smolder_soil") == true
			and soil_material.get_shader_parameter("soil_albedo") == Cover.Soil.albedo_texture,
			"soil reuses the authored ground texture")
	var crystal_patch: Node = finished.get(Cover.CRYSTAL)
	_check(crystal_patch != null and crystal_patch._folded_leaves.mesh.get_surface_count() == 2,
		"reopened ground has crystal crust and raised formations")
	var fire_patch: Node = finished.get(Cover.FIRE)
	if fire_patch != null:
		var material: ShaderMaterial = fire_patch._folded_leaves.material_override
		Cover.set_fire_battle_area(map, Rect2(16, 16, 48, 32))
		_check(material.get_shader_parameter("suppression") == Vector4(16, 16, 64, 48), "combat masks out authored fire only inside its field")
		Cover.set_fire_battle_area(map, Rect2())
		_check(material.get_shader_parameter("suppression") == Vector4.ZERO, "return restores authored fire")
	var state := Grid.initial_state()
	for row: Dictionary in state.grid.cells.values():
		row["tags"] = []
		row["group"] = ""
		row["terrain"] = 0
		row["blocked"] = false
		row["elevation"] = 0
	state.units["mira"]["cell"] = Vector2i(0, 2)
	state.units["mira"]["actions"] = ["chill"]
	for id in state.units:
		state.units[id]["nextAt"] = 0.0 if id == "mira" else 100.0
	Encounter.install_painted_surfaces(state, surfaces)
	_check(Grid.cell_definition(state, Vector2i(1, 0)).get("visualCover", "") == "crystallized"
		and Grid.cell_definition(state, Vector2i(1, 0)).tags.is_empty()
		and Grid.cell_definition(state, Vector2i(3, 3)).tags.is_empty(), "new finishes are visual layers")
	var source := state.duplicate(true)
	var preview := Combat.preview(state, "freeze_surface", "", Combat.INVALID_CELL, chosen)
	var changes: Dictionary = preview.get("cellChanges", {})
	_check(preview.get("ok", false) and changes.size() == 2 and changes.has(Terrain.cell_key(connected)),
		"preview freezes the connected painted puddle only: " + str(preview.get("reason", "")))
	_check(state == source, "preview leaves authored combat state intact")
	var view := BattleView.instantiate() as EmberCombatGrid3DWorld
	view.existing_world_surface = true
	view.world_surface_floor = Callable(map, "surface_floor_sample")
	view.world_surface_paint = func(point: Vector3, kind: int) -> float:
		return Cover.painted_density_at(map, point, kind)
	scene.add_child(view)
	view.configure(state, "", "", Combat.INVALID_CELL, false)
	var crystal_mesh := view.get_node_or_null("CombatOverlays3D/WorldSurfaceStates") as MeshInstance3D
	var battle_crystal: ShaderMaterial
	if crystal_mesh != null:
		for index in crystal_mesh.mesh.get_surface_count():
			var material := crystal_mesh.mesh.surface_get_material(index) as ShaderMaterial
			if material.get_shader_parameter("crystal"):
				battle_crystal = material
	_check(battle_crystal != null, "field combat renders the painted crystals")
	_check(view.has_node("CombatOverlays3D/WorldSurfaceStates/CrystalGrowth"),
		"battle extension adds formations outside the painted crystals")
	view.update_action_preview(preview, "", chosen, Combat.INVALID_CELL)
	_check(view.has_node("CombatOverlays3D/WorldSurfacePreview"), "battle preview builds translucent frost")
	var preview_mask := _battle_mask(view, "WorldSurfacePreview")
	_check(preview_mask != null and preview_mask.get_pixel(0, 0).a == 0.0, "battle preview keeps transparent corners")
	view.update_action_preview(preview, "", chosen, Combat.INVALID_CELL)
	_check(view.get_node("CombatOverlays3D/WorldSurfacePreview").visible, "same hover keeps the preview visible")
	view.update_action_preview({}, "", Combat.INVALID_CELL, Combat.INVALID_CELL)
	_check(not view.has_node("CombatOverlays3D/WorldSurfacePreview"), "cancelling removes frost preview")
	var after := Combat.commit(state, preview)
	_check("frozen" in Grid.cell_definition(after, chosen).get("tags", [])
		and "frozen" in Grid.cell_definition(after, connected).get("tags", [])
		and "wet" in Grid.cell_definition(after, separate).get("tags", []), "commit matches preview and leaves unrelated wet cells")
	view.configure(after, "", "", Combat.INVALID_CELL, false)
	_check(view.has_node("CombatOverlays3D/WorldSurfaceStates"), "battle view draws committed ice")
	var applied_mask := _battle_mask(view, "WorldSurfaceStates")
	_check(applied_mask != null and preview_mask != null and applied_mask.get_data() == preview_mask.get_data(),
		"preview and commit use the same authored frost silhouette")
	var spill := Cover.battle_texture({Vector2i.ZERO: false}, Rect2(-0.75, -0.75, 1.5, 1.5),
		Transform3D.IDENTITY, Vector3.ZERO, 1.2, Callable()).get_image()
	_check(spill.get_pixel(26, 15).a > 0.05 and spill.get_pixel(26, 26).a == 0.0,
		"procedural wet footprint spills past a cell edge and rounds away from the corner")
	var crystal_spill := Cover.battle_texture({Vector2i.ZERO: false, Vector2i.RIGHT: false},
		Rect2(-1.0, -1.0, 3.0, 2.0), Transform3D.IDENTITY, Vector3.ZERO, 1.2, Callable(), Cover.CRYSTAL).get_image()
	_check(crystal_spill.get_pixel(7, 20).a > 0.05 and crystal_spill.get_pixel(30, 20).a > 0.70
		and crystal_spill.get_pixel(4, 4).a == 0.0, "crystal extends beyond the cell and merges at the shared edge")
	state.units["mira"]["cell"] = Vector2i(1, 2)
	state.units["mira"]["actions"] = ["douse"]
	view.configure(state, "", "", Combat.INVALID_CELL, false)
	var quench := Combat.preview(state, "quench_leaves", "", Combat.INVALID_CELL, fire_cell)
	var wet_changes: Dictionary = quench.get("cellChanges", {})
	_check(quench.get("ok", false) and wet_changes.size() == 2 and wet_changes.has(Terrain.cell_key(linked_fire)),
		"quench preview covers the connected fire only: " + str(quench.get("reason", "")))
	view.update_action_preview(quench, "", fire_cell, Combat.INVALID_CELL)
	_check(view.has_node("CombatOverlays3D/WorldSurfacePreview"), "quench draws the wet result in preview")
	_check(not view.has_node("QuenchSteam"), "quench preview has no transient steam")
	view.update_action_preview({}, "", Combat.INVALID_CELL, Combat.INVALID_CELL)
	_check(not view.has_node("CombatOverlays3D/WorldSurfacePreview") and "burning_leaves" in Grid.cell_definition(state, fire_cell).tags,
		"cancelling quench restores the fire")
	var quenched := Combat.commit(state, quench)
	_check("wet" in Grid.cell_definition(quenched, fire_cell).tags
		and "wet" in Grid.cell_definition(quenched, linked_fire).tags
		and "burning_leaves" in Grid.cell_definition(quenched, separate_fire).tags,
		"quench commit follows preview and preserves separate fire")
	view.queue_action_animation(state, quench)
	view.configure(quenched, "", "", Combat.INVALID_CELL, false)
	var steam := view.get_node_or_null("QuenchSteam")
	_check(steam != null and steam.get_child_count() == 1, "commit emits one cloud over the two connected cells")
	if steam != null and steam.get_child_count() == 1:
		var cloud := steam.get_child(0) as MeshInstance3D
		var first := view._world_position(fire_cell)
		var second := view._world_position(linked_fire)
		var midpoint := (first + second) * 0.5
		_check(Vector2(cloud.position.x, cloud.position.z).is_equal_approx(Vector2(midpoint.x, midpoint.z)),
			"steam is centered on the changed area")
		_check(maxf(cloud.scale.x, cloud.scale.z) > minf(cloud.scale.x, cloud.scale.z),
			"the cloud footprint follows the connected cells")
	var clumps := EmberCombatGrid3DWorld._quench_cloud_clumps({
		Vector2i(0, 0): true, Vector2i(1, 0): true, Vector2i(2, 0): true,
		Vector2i(2, 1): true, Vector2i(3, 1): true, Vector2i(5, 4): true,
	})
	_check(clumps.size() == 3 and clumps[0].size() == 3 and clumps[1].size() == 2
		and clumps[2] == [Vector2i(5, 4)], "steam follows a bent patch and keeps isolated cells separate")
	await create_timer(1.65).timeout
	_check(not view.has_node("QuenchSteam"), "steam clears after its short lifetime")
	_check_painted_thaw(view, map, state, drawn_ice)
	await RenderingServer.frame_post_draw
	await process_frame
	print("Elemental surface failures: ", _failures)
	quit(1 if _failures else 0)


func _check_painted_thaw(view: EmberCombatGrid3DWorld, map: Node3D, state: Dictionary, drawn_ice: Vector2i) -> void:
	var point := Vector3(drawn_ice.x + 0.5, 0.0, drawn_ice.y + 0.5) * 16.0
	var source_patch: Node
	var decal: Decal
	for patch in get_nodes_in_group(Cover.ICE_PATCHES):
		if not map.is_ancestor_of(patch) or patch._ice_decal_source == null:
			continue
		var local: Vector3 = patch._leaf_decal.to_local(point)
		if absf(local.x) < patch._leaf_decal.size.x * 0.5 and absf(local.z) < patch._leaf_decal.size.z * 0.5:
			source_patch = patch
			decal = patch._leaf_decal
			break
	_check(source_patch != null and decal != null, "the painted ice has a native ground decal")
	if source_patch == null or decal == null:
		return
	var source: Texture2D = source_patch._ice_decal_source
	var cold := state.duplicate(true)
	for id in cold.units:
		cold.units[id].nextAt = 0.0 if id == "protagonist" else 100.0
	cold.units.protagonist.cell = drawn_ice + Vector2i.LEFT
	cold.units.protagonist.actions = ["kindle"]
	var thaw := Combat.preview(cold, "ignite_leaves", "", Combat.INVALID_CELL, drawn_ice)
	_check(thaw.get("ok", false) and thaw.get("cellChanges", {}).has(Terrain.cell_key(drawn_ice)),
		"heat targets authored ice through the common command")
	if not thaw.get("ok", false):
		return
	view.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (16.0 / view.CELL_SIZE)), Vector3.ZERO)
	var wet := Combat.commit(cold, thaw)
	view.configure(wet, "", "", Combat.INVALID_CELL, false)
	var uv_point := decal.to_local(point)
	var uv := Vector2(uv_point.x / decal.size.x, uv_point.z / decal.size.z) + Vector2.ONE * 0.5
	var source_image := source.get_image()
	var pixel := Vector2i(uv * Vector2(source_image.get_size()))
	var masked := decal.texture_albedo.get_image()
	_check(source_image.get_pixelv(pixel).a > 0.0 and masked.get_pixelv(pixel).a == 0.0,
		"the thaw hides the authored ice at the affected cell using a temporary decal mask")
	view.configure(cold, "", "", Combat.INVALID_CELL, false)
	_check(decal.texture_albedo == source, "restoring the battle snapshot restores the authored ice")
	view.configure(wet, "", "", Combat.INVALID_CELL, false)
	view.free()
	_check(decal.texture_albedo == source and not map.has_meta(Cover.THAWED_ICE),
		"leaving the battle restores the original paint and drops the temporary mask")


func _battle_mask(view: Node3D, name: String) -> Image:
	var overlay := view.get_node_or_null("CombatOverlays3D/" + name) as MeshInstance3D
	if overlay == null: return null
	var material := overlay.mesh.surface_get_material(0) as ShaderMaterial
	return material.get_shader_parameter("coverage_map").get_image() if material != null else null


func _stamp(brush: Node, point: Vector3) -> void:
	var hit: Dictionary = brush._ray(point + Vector3.UP * 24, point - Vector3.UP * 24)
	if not hit.is_empty():
		brush._moss_ray = Vector3.DOWN
		brush._append(hit.position)
	brush.commit_stroke()
