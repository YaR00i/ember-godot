extends "res://tools/test_terrain3d_map_bridge.gd"
## Real native geometry, actual combat overlay owner and underwater camera mask.
const Grid=preload("res://scripts/prototypes/ember_combat_surface_grid.gd")
const Hover=preload("res://shaders/ember_terrain_hover_grid.gdshader")
const Anomaly=preload("res://scripts/ember_world_anomaly_3d.gd")
func pixel(camera:Camera3D,point:Vector3)->Color:
	await frames(5)
	return ground_color(root.get_texture().get_image(),camera,point)
func distance(a:Color,b:Color)->float:return Vector3(a.r,a.g,a.b).distance_to(Vector3(b.r,b.g,b.b))
func gpu_pick(terrain:Node3D,point:Vector3)->Vector3:
	var origin:=point+Vector3(0,40,40);var direction:Vector3=(point-origin).normalized()
	terrain.get_intersection(origin,direction,true);await frames(5)
	return terrain.get_intersection(origin,direction,true)
func run()->void:
	if not FileAccess.file_exists("res://.city-engine-review") or DisplayServer.get_name()=="headless":quit(2);return
	DirAccess.make_dir_recursive_absolute(output)
	Prep.cache_root=output.path_join("scatter")
	var world:=Node3D.new();root.add_child(world)
	var environment:=WorldEnvironment.new();world.add_child(environment);environment.environment=Environment.new()
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color.WHITE;environment.environment.ambient_light_energy=1.0
	var map:=fixture();world.add_child(map);map.owner=world;map.get_node("TestGrass").owner=world
	var camera:=Camera3D.new();world.add_child(camera);camera.cull_mask=1;camera.current=true
	await settle(map)
	check(await map.convert_to_native_terrain(output.path_join("native"),world),"native conversion")
	if map.native_terrain_node()==null:world.free();quit(1);return
	var anomaly:=Anomaly.new();anomaly.enabled=false;map.add_child(anomaly);await frames(3)
	check(anomaly.preparations==0 and not map._native_terrain_bridge.presentation.ready,"ordinary native surface does no derivative preparation")
	var terrain:Node3D=map.native_terrain_node();var projection:Node3D=map._visual_surface_projection
	var point:=projection.to_global(Vector3(23,24,51));point.y=terrain.data.get_surface_height(point)
	camera.global_position=point+Vector3(0,55,0);camera.look_at(point,Vector3.FORWARD);terrain.set_camera(camera)
	var base:ShaderMaterial=projection._ground_material
	base.set_shader_parameter("reflection_pass_enabled",false)
	var ordinary:Color=await pixel(camera,point)
	check((int(terrain.render_layers)&(1<<(int(terrain.get_mouse_layer())-1)))!=0,"native mouse layer retained")
	var initial_pick:Vector3=await gpu_pick(terrain,point)
	check(initial_pick.is_finite() and initial_pick.distance_to(point)<1.0,"native GPU picker reaches actual ground")
	var scene_before:=map.compact_terrain.duplicate(true)
	var mesh_count:=map.find_children("*","MeshInstance3D",true,false).size()
	var physical_key:String=projection.surface_height_signature(Vector2i.ZERO)
	base.set_shader_parameter("reflection_pass_enabled",true);base.set_shader_parameter("caustic_water_level",point.y+4.0)
	camera.cull_mask=projection.UNDERWATER_FLOOR_LAYER
	var floor:Color=await pixel(camera,point)
	check(floor.g>floor.r*1.05 and floor.g>floor.b*1.05,"native underwater floor actually draws")
	base.set_shader_parameter("caustic_water_level",point.y-4.0)
	var above:Color=await pixel(camera,point)
	check(distance(above,floor)>0.2,"live water plane excludes above-water ground from floor capture")
	base.set_shader_parameter("caustic_water_level",point.y+4.0)
	camera.cull_mask=1
	var grid:=Grid.new();grid.surface_root=map;grid.arena_transform=projection.global_transform
	grid.grid_origin=Vector2(4,30);grid.grid_size=Vector2(64,32);grid.cell_size=8.0
	world.add_child(grid);grid.begin_cells();grid.set_cell(Vector2i(2,2),Color(0.02,0.1,1,0.85));grid.commit_cells()
	var blue:Color=await pixel(camera,point)
	check(blue.b>blue.g*1.2 and blue.b>blue.r*1.2,"actual combat owner paints native terrain")
	grid.set_cell(Vector2i(2,2),Color(1,0.02,0.02,0.85));grid.commit_cells()
	var red:Color=await pixel(camera,point)
	check(red.r>red.g*1.3 and red.r>red.b*1.3,"cell texture updates live without rebinding")
	var grid_pick:Vector3=await gpu_pick(terrain,point)
	check(grid_pick.distance_to(initial_pick)<0.1,"overlay leaves native GPU picking unchanged")
	camera.cull_mask=projection.UNDERWATER_FLOOR_LAYER
	check(distance(await pixel(camera,point),floor)<0.025,"combat grid stays out of the underwater capture")
	camera.cull_mask=1
	grid.free()
	check(distance(await pixel(camera,point),ordinary)<0.025,"battle teardown restores native artwork")
	var hover:=ShaderMaterial.new();hover.shader=Hover
	hover.set_shader_parameter("fade_center",Vector2(23,51));hover.set_shader_parameter("brush_radius",8.0);hover.set_shader_parameter("fade_radius",16.0)
	hover.set_shader_parameter("selected_origin",Vector2(19,47));hover.set_shader_parameter("selected_size",8.0)
	var selected_tiles:Array[Vector2i]=[Vector2i.ZERO]
	projection.set_editor_hover_overlay(hover,selected_tiles)
	var selected:Color=await pixel(camera,point)
	check(distance(selected,ordinary)>0.1,"editor selection follows native surface")
	grid=Grid.new();grid.surface_root=map;grid.arena_transform=projection.global_transform
	grid.grid_origin=Vector2(4,30);grid.grid_size=Vector2(64,32);grid.cell_size=8.0
	world.add_child(grid);grid.set_cell(Vector2i(2,2),Color(1,0.02,0.02,0.85));grid.commit_cells()
	check(distance(await pixel(camera,point),red)<0.025,"battle takes priority over existing hover")
	grid.free()
	check(distance(await pixel(camera,point),selected)<0.025,"battle release restores existing hover")
	check(map.save_native_terrain(),"save while native overlay is active")
	var packed:=PackedScene.new();check(packed.pack(world)==OK,"pack while native overlay is active")
	var saved_path:=output.path_join("active-overlay.tscn")
	check(ResourceSaver.save(packed,saved_path)==OK,"save scene while native overlay is active")
	var saved_text:=FileAccess.get_file_as_string(saved_path)
	check(not saved_text.contains("ember_overlay_world_to_source") and not saved_text.contains("arena_xz"),"transient native pass is not serialized")
	hover.set_shader_parameter("fade_center",Vector2(200,200))
	check(distance(await pixel(camera,point),ordinary)<0.025,"moving brush parameters update without replacing material")
	selected_tiles.clear();projection.set_editor_hover_overlay(null,selected_tiles)
	check(distance(await pixel(camera,point),ordinary)<0.025,"editor teardown restores native artwork")
	check(map.find_children("*","MeshInstance3D",true,false).size()==mesh_count,"overlays create no duplicate terrain mesh")
	check(projection.surface_height_signature(Vector2i.ZERO)==physical_key,"overlays preserve grass/physics content key")
	check(map.compact_terrain.same_terrain_data(scene_before),"transient passes never edit author data")
	check(map.save_native_terrain(),"save with transient visual consumers")
	print("NATIVE_CONSUMERS_PIXELS ordinary=",ordinary," floor=",floor," above=",above," blue=",blue," red=",red," selected=",selected)
	root.get_texture().get_image().save_png(output.path_join("surface-consumers.png"))
	world.free();await frames(3)
	if errors.is_empty():print("NATIVE_SURFACE_CONSUMERS PASS floor/live-water/combat/editor/restore/no-duplicate/source-unchanged/lazy-derivatives")
	quit(0 if errors.is_empty() else 1)
