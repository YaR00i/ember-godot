extends "res://tools/test_world_gameplay_stress.gd"
## Reuses the accepted 576m source, production scene/mesher/cover and population.
## Native Forward+ only for measurements. All writes require a disposable marker.
## -- phase=build|run|preview|play fixture=<absolute-dir> output=<absolute-dir>
##    [suite=route|comparison|ablation|distance|population|reference|all] [sample=3]
## Manual play keeps extra NPC bodies still by default; npc-motion=on opts in.
const Terrain=preload("res://scripts/prototypes/ember_terrain_pilot_resource.gd")
const MapCreation=preload("res://addons/ember_import/ember_compact_map_creation.gd")
const CONFIG="res://tools/fixtures/city_world_benchmark.json"
var options:Dictionary={}
var config:Dictionary={}
var scene:Node
var map:EmberMapLoader
var camera:Camera3D
var observer:Node3D
var focus_position:=Vector3.ZERO
var categories:Dictionary={}
var result:Dictionary={"samples":[],"route":[],"validation":{},"errors":[]}
var started_ms:=Time.get_ticks_msec()
var poses:Array=[]
var measure_viewports:Array[RID]=[]
var npc_render_layers:Array=[]
class CityPopulationActor extends "res://tools/test_world_gameplay_stress.gd".PopulationActor:
 var benchmark_motion_enabled:=true
 func _physics_process(dt:float)->void:
  if benchmark_motion_enabled:super._physics_process(dt)

func _init()->void:
 for arg in OS.get_cmdline_user_args():
  var pair=arg.trim_prefix("--").split("=",true,1)
  if pair.size()==2:options[pair[0]]=pair[1].replace("\\","/")
 if not FileAccess.file_exists("res://.city-engine-review"):
  printerr("Refusing: disposable .city-engine-review project required");quit(2);return
 if not options.has("fixture") or not options.has("output"):
  printerr("Required: phase=build|run|preview|play fixture=<dir> output=<dir>");quit(2);return
 POP=options.fixture;OUT=options.output
 if not POP.is_absolute_path() or not OUT.is_absolute_path() or options.get("phase","") not in ["build","run","preview","play"]:
  printerr("Choose absolute fixture/output paths and explicit phase");quit(2);return
 config=JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
 DirAccess.make_dir_recursive_absolute(POP);DirAccess.make_dir_recursive_absolute(OUT)
 sandbox="user://ember-tests/city-%d"%OS.get_process_id()
 run_mode="render";hub_hero_stress=true
 run.call_deferred()

func save_json(name:String,data:Variant)->void:
 FileAccess.open(OUT.path_join(name+".json"),FileAccess.WRITE).store_string(JSON.stringify(data))

func stage(name:String)->void:
 result.stage=name;result.elapsed_ms=Time.get_ticks_msec()-started_ms
 save_json("progress",result);print("CITY_STAGE ",name," ",result.elapsed_ms)

func run()->void:
 if options.phase=="build":await build();return
 if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
  printerr("Native Forward+ required");quit(2);return
 var isolated=Fixture.prepare(self,sandbox)
 if isolated.error!=OK:printerr("Storage isolation failed");quit(2);return
 Engine.max_fps=0;OS.low_processor_usage_mode=false
 DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
 DisplayServer.window_set_size(Vector2i(2560,1440));root.size=Vector2i(2560,1440)
 root.content_scale_size=Vector2i.ZERO
 scene=load(POP.path_join("city.tscn")).instantiate()
 scene.sandbox_storage_root=sandbox
 map=scene.get_node("Map")
 preload("res://scripts/ember_detail_preparation.gd").cache_root=OUT.get_base_dir().path_join("scatter-cache")
 root.add_child(scene);current_scene=scene
 stage("startup")
 var deadline=Time.get_ticks_msec()+600000
 var last=0
 while not scene._startup_complete and Time.get_ticks_msec()<deadline:
  await process_frame
  if Time.get_ticks_msec()-last>15000:
   result.startup_status=scene._startup_status();stage("startup_wait");last=Time.get_ticks_msec()
 if not scene._startup_complete:errors.append("Startup timeout");await done();return
 result.startup_ms=Time.get_ticks_msec()-started_ms
 var anchor=Vector3(276*16,64,264*16)
 scene._player.global_position=anchor+Vector3.UP*4
 await populate(scene,anchor)
 await population_ready(scene)
 if not errors.is_empty():await done();return
 # The player is the eighth important rig. Followers are not extra benchmark NPCs.
 if is_instance_valid(scene._party_followers):scene._party_followers.process_mode=Node.PROCESS_MODE_DISABLED;scene._party_followers.hide()
 for a in population_actors:poses.append({"position":a.global_position,"age":a.age,"animation_age":a.animation_age,"clip":a.animation_clip})
 if options.phase=="play":stage("interactive_play");return
 observer=Node3D.new();observer.name="BenchmarkFocus";scene.add_child(observer)
 var follow=EmberFollowCamera.new();follow.name="BenchmarkFollowCamera";follow.target=observer;scene.add_child(follow);follow.set_process(false)
 camera=follow._cam;camera.make_current()
 camera.far=512*16;camera.near=0.8
 measure_viewports.assign([root.get_viewport_rid()])
 for v in scene.find_children("*","SubViewport",true,false):measure_viewports.append(v.get_viewport_rid())
 for rid in measure_viewports:RenderingServer.viewport_set_measure_render_time(rid,true)
 RenderingServer.frame_pre_draw.connect(keep_camera)
 index_categories()
 result.engine=Engine.get_version_info();result.renderer=RenderingServer.get_current_rendering_method()
 result.engine_pid=OS.get_process_id()
 result.gpu=RenderingServer.get_video_adapter_name();result.resolution=str(root.size)
 result.scale=root.scaling_3d_scale;result.config=config
 result.fixture_sha=FileAccess.get_sha256(POP.path_join("manifest.json"))
 result.manifest=JSON.parse_string(FileAccess.get_file_as_string(POP.path_join("manifest.json")))
 result.streaming_enabled=ProjectSettings.get_setting("rendering/textures/streaming/enabled",false)
 result.population=population_status(scene);result.texture_inventory=texture_inventory()
 result.validation.actual_size=str(DisplayServer.window_get_size())
 result.validation.viewport_size=str(root.get_visible_rect().size)
 result.validation.scene_source=POP.path_join("city.tscn")
 for node in scene.get_children():
  if node is CanvasLayer:node.hide()
 stage("ready")
 if options.phase=="preview":
  for view in ["city_near","city_wide","forest","meadow","snow_rock","lake"]:
   set_view(view);await view_ready();await settle(5.0)
   var state=residency();save_json(view+"_state",state)
   if view in ["city_near","forest","meadow"] and state.grass.grass_instances==0:errors.append("No real grass buffers in "+view)
   await capture(view)
  await done();return
 var suite=options.get("suite","all")
 if suite in ["route","comparison","all"]:await route_benchmark()
 if suite in ["ablation","all"]:await ablation()
 if suite in ["distance","comparison","all"]:await distance_benchmark()
 if suite in ["population","all"]:await population_benchmark()
 if suite=="reference":
  for view in ["city_near","city_wide"]:
   set_view(view);await view_ready();reset_population();await settle(3.0)
   await measure("steady_ref_"+view,5.0);await capture("reference_"+view)
 await done()

func build()->void:
 stage("build_begin")
 scene=load("res://scenes/landscape_compact.tscn").instantiate()
 scene.name="CityWorldBenchmark";scene.sandbox_storage_root="user://ember-tests/city-preview"
 map=scene.get_node("Map")
 var author=map.compact_terrain
 # Fresh current map-creator payload; no retired stress terrain or scatter.
 var creator_map=MapCreation.new()
 if not creator_map.prepare_sections("benchmark_city_fresh",1,1,64):errors.append(creator_map.error);await done();return
 var source=Terrain.new();source.schema_version=2;source.width=9216;source.depth=9216;source.height_limit=128
 source.palette=author.palette.duplicate();source.palette_surface_roles=author.palette_surface_roles.duplicate();source.palette_material_ids=author.palette_material_ids.duplicate()
 var road_id=source.palette.size()
 source.palette.append(Color("b9ac93"));source.palette_surface_roles.append("stone");source.palette_material_ids.append("paving")
 var snow_id=source.palette.size()
 source.palette.append(Color("dddfe3"));source.palette_surface_roles.append("soil");source.palette_material_ids.append("snow_powder")
 var flat=creator_map.source
 flat.palette=source.palette;flat.palette_surface_roles=source.palette_surface_roles;flat.palette_material_ids=source.palette_material_ids
 for z in 24:
  for x in 24:source.sections[Vector2i(x,z)]=flat
 # Shared sectioned Source format. Only fixture sections are replaced.
 var changed={}
 for key:Vector2i in source.sections:
  var origin=Vector2i(key)*384
  var bounds=Rect2i(origin,Vector2i(384,384))
  var city_rect=Rect2i(208*16,208*16,136*16,112*16)
  var lake_rect=Rect2i(216*16,96*16,144*16,96*16)
  var snow_rect=Rect2i(384*16,216*16,120*16,144*16)
  if not bounds.intersects(city_rect) and not bounds.intersects(lake_rect) and not bounds.intersects(snow_rect):continue
  var part=source.sections[key].working_copy()
  for z in part.depth:
   for x in part.width:
    var p=origin+Vector2i(x,z);var i=x+z*part.width
    if city_rect.has_point(p):
     part.heights[i]=64;part.water_levels[i]=0;part.water_materials[i]=0
     var mx=p.x/16.0-216;var mz=p.y/16.0-216
     if fposmod(mx,12.0)<4 or fposmod(mz,12.0)<4:part.top_materials[i]=road_id
    elif lake_rect.has_point(p):
     var center=Vector2(288,144);var distance=(Vector2(p)/16.0-center)/Vector2(70,46)
     if distance.length()<1:
      part.heights[i]=32+roundi(clampf((distance.length()-.7)*100,0,32));part.water_levels[i]=48;part.water_materials[i]=1
    elif snow_rect.has_point(p):
     part.top_materials[i]=snow_id
  changed[key]=part
 for key in changed:source.sections[key]=changed[key]
 var terrain_path=POP.path_join("terrain.res")
 ResourceSaver.save(source,terrain_path,ResourceSaver.FLAG_COMPRESS)
 map.compact_terrain=source;map.position=Vector3.ZERO;map.authored_size_blocks=Vector2i(576,576)
 map.get_node("Terrain").position=Vector3.ZERO
 map.get_node("WorldAnomaly").enabled=false
 map.get_node("Regions/PlayerStart").position=Vector3(276*16,80,264*16)-map.get_node("Regions").position
 var props=map.get_node("Props")
 props.position=Vector3.ZERO
 var packed_houses:Array=main_house_templates(props)
 if packed_houses.size()<3:errors.append("Current modular quarter houses missing from main");await done();return
 for child in props.get_children():props.remove_child(child);child.free()
 for z in int(config.city.rows):
  for x in int(config.city.columns):
   var house=packed_houses[(x+z)%packed_houses.size()].instantiate()
   house.name="CityHouse_%02d_%02d"%[x,z]
   house.position=Vector3((216+x*12+8)*16,64,(216+z*12+8)*16)
   props.add_child(house);house.owner=scene
 # Resolve current prefabs, never meshes embedded in an old scatter snapshot.
 var tree_packs=[];var rock_packs=[]
 for path in ["vox_painted_oak","vox_painted_birch","vox_painted_maple_autumn"]:tree_packs.append(load("res://prefabs/voxels/"+path+".tscn"))
 for path in ["vox_external_coastal_rock","vox_natural_earth_outcrop","vox_painted_rock_group"]:rock_packs.append(load("res://prefabs/voxels/"+path+".tscn"))
 var rng=RandomNumberGenerator.new();rng.seed=int(config.seed)
 var tree_count=0;var rock_count=0
 for index in (568+291):
  var rock=index>=568
  var prop=(rock_packs if rock else tree_packs)[index%3].instantiate()
  prop.name=("Rock_" if rock else "Tree_")+str(index)
  var p=Vector2(rng.randf_range(384,504),rng.randf_range(216,360)) if rock else Vector2(rng.randf_range(72,192),rng.randf_range(216,360))
  prop.position=Vector3(p.x*16,height_at(source,p),p.y*16)
  prop.set_meta("benchmark_category","rocks" if rock else "trees")
  props.add_child(prop);prop.owner=scene
  if rock:rock_count+=1
  else:tree_count+=1
 # Production berry shrubs are real world items, not placeholder geometry.
 var shrub=load("res://prefabs/items/berry_bush.scn")
 for i in 48:
  var node=shrub.instantiate();node.name="CityShrub_%02d"%i
  var p=Vector2(rng.randf_range(76,188),rng.randf_range(220,356))
  node.position=Vector3(p.x*16,height_at(source,p),p.y*16)
  node.set_meta("benchmark_category","shrubs");props.add_child(node);node.owner=scene
 var meadow=Node3D.new();meadow.name="ContinuousMeadow";map.add_child(meadow);meadow.owner=scene
 var mask={};var flowers={};var snow={};var moss={}
 for z in 16:
  for x in 16:mask[Vector2i(x,z)]=float(config.grass_density_m2);flowers[Vector2i(x,z)]=float(config.flower_density_m2);snow[Vector2i(x,z)]=200.0;moss[Vector2i(x,z)]=100.0
 var cover=load("res://content/terrain_materials/meadow_daisy_cover.tres")
 var patch_counts={"grass":0,"flowers":0,"snow":0,"moss":0}
 for z in range(0,576,4):
  for x in range(0,576,4):
   var p=Vector2(x+2,z+2)
   if Rect2(216,96,144,96).has_point(p):continue
   if Rect2(384,216,120,144).has_point(p):
    add_patch(meadow,scene,x,z,12,snow,null,"snow");patch_counts.snow+=1;continue
   var grass_mask=mask
   if Rect2(208,208,136,112).has_point(p):
    grass_mask={}
    for cell:Vector2i in mask:
     var point=Vector2(x,z)+(Vector2(cell)+Vector2.ONE*.5)*.25
     var mx=fposmod(point.x-216,12);var mz=fposmod(point.y-216,12)
     if mx<4 or mz<4 or (absf(mx-8)<2.5 and absf(mz-8)<2.5):continue
     grass_mask[cell]=mask[cell]
   if grass_mask.is_empty():continue
   add_patch(meadow,scene,x,z,0,grass_mask,null,"grass");patch_counts.grass+=1
   if (x/4+z/4)%4==0:
    add_patch(meadow,scene,x,z,3,flowers,cover,"flowers");patch_counts.flowers+=1
   if Rect2(72,216,120,144).has_point(p) and (x/4+z/4)%3==0:
    add_patch(meadow,scene,x,z,5,moss,null,"moss");patch_counts.moss+=1
 var plan=Plan.new()
 map.set_meta(Plan.META,plan)
 var packed=PackedScene.new()
 if packed.pack(scene)!=OK:errors.append("Packing city failed");await done();return
 ResourceSaver.save(packed,POP.path_join("city.tscn"))
 var manifest={"schema":2,"asset_revision":"current main modular quarter houses and current prefabs, fresh terrain","source_main_sha":FileAccess.get_sha256("res://scenes/landscape_compact.tscn"),"config":config,"houses":int(config.city.rows)*int(config.city.columns),"trees":tree_count,"rocks":rock_count,"shrubs":48,"patches":patch_counts,"terrain_sha":FileAccess.get_sha256(terrain_path),"city_sha":FileAccess.get_sha256(POP.path_join("city.tscn")),"config_sha":FileAccess.get_sha256(CONFIG),"generated_with":Engine.get_version_info().string}
 FileAccess.open(POP.path_join("manifest.json"),FileAccess.WRITE).store_string(JSON.stringify(manifest))
 result.build=manifest;scene.free();scene=null;await done()

func main_house_templates(props:Node)->Array:
 var packed=[]
 for id in ["quarter_home_0","quarter_home_1","quarter_home_2"]:
  var members=[];var anchor=Vector3.ZERO
  for node in props.get_children():
   if node.get_meta("_ember_construction_plot","")==id:
    members.append(node)
    if node.get_meta("_ember_house_plinth",false):anchor=node.position
  if members.is_empty():continue
  var house=Node3D.new();house.name=id
  for member in members:
   var node=member.duplicate();node.position-=anchor;house.add_child(node)
   own_tree(node,house)
  var boxes:Array=[]
  collect_mesh_bounds(house,Transform3D.IDENTITY,boxes)
  if not boxes.is_empty():
   var bounds:AABB=boxes[0]
   for box:AABB in boxes:bounds=bounds.merge(box)
   var center=bounds.get_center();center.y=0
   for child in house.get_children():child.position-=center
   house.set_meta("benchmark_size_m",bounds.size/16.0)
  var data=PackedScene.new();data.pack(house)
  ResourceSaver.save(data,POP.path_join(id+".scn"),ResourceSaver.FLAG_COMPRESS)
  packed.append(load(POP.path_join(id+".scn")));house.free()
 return packed

func collect_mesh_bounds(node:Node,pose:Transform3D,boxes:Array)->void:
 var current=pose*node.transform if node is Node3D else pose
 if node is MeshInstance3D and node.mesh:boxes.append(current*node.get_aabb())
 for child in node.get_children():collect_mesh_bounds(child,current,boxes)

func own_tree(node:Node,owner_node:Node)->void:
 node.owner=owner_node
 for child in node.get_children():own_tree(child,owner_node)

func populate(world:Node,anchor:Vector3)->void:
 check(await Hoshi.prepare_resources(world),"current native character resources prepared")
 var passive_count=128 if options.get("suite","")=="population" else int(config.npc_count)
 for i in passive_count+int(config.important_characters)-1:
  var placement=i if passive_count==32 or i<passive_count else i-passive_count+12
  var point=Vector3((277.0+(placement%2)*1.5)*16,anchor.y,(240.0+floori(placement/2.0)*2.0)*16)
  check(await map._visual_surface_projection.prepare_floor_query(point),"NPC support")
  var actor=CityPopulationActor.new();actor.name="PopulationNPC_%02d"%i;actor.position=map.safe_spawn_world(point)+Vector3.UP*.1
  # Keep the intended physics tick visible to WorldRecovery. The controller
  # itself stays inert until its ordinary streamed support barrier completes.
  actor.benchmark_motion_enabled=false
  actor.age=i*.618;actor.animation_slot=i;actor.animation_phase_offset=i*.113;actor.simulation_essential=i>=passive_count
  actor.collision_layer=2;actor.collision_mask=1|4
  var shape=CollisionShape3D.new();var capsule=CapsuleShape3D.new();capsule.height=23.68;capsule.radius=3.2;shape.shape=capsule;shape.position.y=11.84;actor.add_child(shape);world.add_child(actor)
  var visual=make_population_visual();actor.add_child(visual);visual.important_character=i>=passive_count
  check(visual.setup(actor,16.0),"current Hoshi loaded")
  population_actors.append(actor);population_visuals.append(visual);await process_frame
 # WorldRecovery owns holding/restoring physics while support is absent.
 await physics_frame;await physics_frame
 var recovery=world.get_node_or_null("WorldRecovery")
 var deadline=Time.get_ticks_msec()+90000
 while is_instance_valid(recovery) and Time.get_ticks_msec()<deadline:
  var pending=false
  for actor in population_actors:
   if recovery._pending_support.has(actor.get_instance_id()):pending=true;break
  if not pending:break
  await process_frame
 if is_instance_valid(recovery):
  for actor in population_actors:
   if recovery._pending_support.has(actor.get_instance_id()):errors.append("NPC streamed support activation timeout");return
 for i in population_actors.size():
  var actor=population_actors[i]
  actor.benchmark_motion_enabled=options.phase!="play" or options.get("npc-motion","off")=="on"
  if not actor.benchmark_motion_enabled:actor.animation_clip="walk" if i%3==0 else "idle"

func population_status(world:Node)->Dictionary:
 var data=super.population_status(world)
 data.houses=int(config.city.rows)*int(config.city.columns);data.important_characters=int(config.important_characters);data.passive_npcs=population_actors.size()-int(config.important_characters)+1
 return data

func make_population_visual()->Node3D:
 return MeasuredHoshi.new() if options.get("suite","")=="ablation" else PopulationVisual.new()

func height_at(source:Resource,p:Vector2)->float:
 return source.origin_y+source.column_value("heights",int(p.x*16)+int(p.y*16)*source.width)

func add_patch(parent:Node,owner_node:Node,x:int,z:int,kind:int,mask:Dictionary,pattern:Resource,category:String)->void:
 var patch=Grass.new();patch.name="%s_%d_%d"%[category,x,z];patch.position=Vector3(x*16,0,z*16)
 patch.painted_only=true;patch.detail_kind=kind;patch.density_cells=mask;patch.scatter_seed=int(config.seed)
 patch.tuft_size=STRESS_TUFT_SIZE
 if pattern!=null:patch.cover_pattern=pattern
 patch.set_meta("benchmark_category",category);parent.add_child(patch);patch.owner=owner_node

var camera_pose:=Transform3D.IDENTITY
func keep_camera()->void:
 if is_instance_valid(camera):camera.global_transform=camera_pose;camera.make_current()
 if is_instance_valid(observer):observer.global_position=focus_position

func set_view(id:String)->void:
 var at=Vector3(276,4,264);var eye=Vector3(276,7,282);var fov=40.0
 match id:
  "city_near":eye=Vector3(276,10,282);at=Vector3(276,4,268)
  "city_wide":eye=Vector3(380,110,410);at=Vector3(280,3,260);fov=70
  "forest":eye=Vector3(132,8,290);at=Vector3(140,4,276);fov=70
  "meadow":eye=Vector3(280,7,405);at=Vector3(285,4,390);fov=40
  "snow_rock":eye=Vector3(440,9,310);at=Vector3(450,3,280);fov=70
  "lake":eye=Vector3(285,10,195);at=Vector3(288,3,144);fov=70
  "distance":eye=Vector3(348,24,350);at=Vector3(280,4,268);fov=70
 camera.fov=fov;camera.look_at_from_position(eye*16,at*16);camera_pose=camera.global_transform;camera.make_current()
 focus_position=at*16
 result.current_camera={"view":id,"eye_m":str(eye),"target_m":str(at),"fov":camera.fov,"far_m":camera.far/16}

func settle(seconds:float)->void:
 var until=Time.get_ticks_msec()+int(seconds*1000)
 while Time.get_ticks_msec()<until:await process_frame

func view_ready()->void:
 var timeout=360000 if options.get("suite","")=="ablation" and result.current_camera.view=="snow_rock" else 120000
 var deadline=Time.get_ticks_msec()+timeout
 var stable=0
 var last=0
 while Time.get_ticks_msec()<deadline:
  var state=residency()
  if state.terrain_pending==0 and state.objects.get("pending",0)==0 and state.grass.pending==0:stable+=1
  else:stable=0
  if stable>=3:return
  if Time.get_ticks_msec()-last>15000:
   save_json("view_wait",{"camera":result.current_camera,"state":state});last=Time.get_ticks_msec()
  await settle(.5)
 errors.append("View preparation timeout: "+str(result.current_camera))

func index_categories()->void:
 categories={}
 for visual in population_visuals:
  for mesh in visual.find_children("*","GeometryInstance3D",true,false):npc_render_layers.append({"node":weakref(mesh),"layers":mesh.layers})
 for node in map.get_node("Props").get_children():
  var category=str(node.get_meta("benchmark_category","buildings" if node.name.begins_with("CityHouse") or node.name.begins_with("PopulationHouse") else "other"))
  if not categories.has(category):categories[category]=[]
  categories[category].append(node)
 for node in map.get_node("ContinuousMeadow").get_children():
  var category=str(node.get_meta("benchmark_category","other"))
  if not categories.has(category):categories[category]=[]
  categories[category].append(node)

func toggle(category:String,enabled:bool)->void:
 if category=="npc_render":
  # Leave the visual wrapper visible so animation LOD does not skip its driver.
  for record in npc_render_layers:
   var mesh=record.node.get_ref()
   if is_instance_valid(mesh):mesh.layers=record.layers if enabled else 0
 elif category=="npc_animation":
  for v in population_visuals:v.set_process(enabled)
 elif category=="npc_secondary":
  for v in population_visuals:
   for modifier in v.skeleton.find_children("*","SpringBoneSimulator3D",true,false):modifier.active=enabled
 elif category=="npc_motion":
  for a in population_actors:a.benchmark_motion_enabled=enabled;a.set_physics_process(enabled)
 elif category=="materials":root.debug_draw=Viewport.DEBUG_DRAW_DISABLED if enabled else Viewport.DEBUG_DRAW_LIGHTING
 elif category=="water":
  for tile in map._visual_surface_projection._tiles.values():
   var mesh=tile.get_node_or_null("Water")
   if mesh:mesh.visible=enabled
  var reflection=scene.get_node_or_null("PlanarReflection")
  if reflection:reflection.process_mode=Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
 else:
  for node in categories.get(category,[]):node.visible=enabled

func reset_population()->void:
 for i in population_actors.size():
  var actor=population_actors[i];actor.global_position=poses[i].position;actor.age=poses[i].age;actor.animation_age=poses[i].animation_age;actor.animation_clip=poses[i].clip;actor.velocity=Vector3.ZERO;actor.reset_physics_interpolation()
  population_visuals[i].motion.play(poses[i].clip);population_visuals[i].motion.seek(0,true)

func residency()->Dictionary:
 var projection=map._visual_surface_projection
 var detail=preload("res://scripts/ember_detail_preparation.gd").for_projection(projection)
 var active_physics=0;var active_visual=0
 for actor in population_actors:
  if actor.is_physics_processing() and actor.can_process() and actor.benchmark_motion_enabled:active_physics+=1
 for visual in population_visuals:
  if visual.is_processing() and visual.can_process():active_visual+=1
 return {"ground_tiles":projection._tiles.size(),"overviews":projection._overviews.size(),"terrain_pending":projection.pending_tile_count(),"objects":map.object_detail_profile(),"population":population_status(scene),"active_npc_physics":active_physics,"active_visual_drivers":active_visual,"cache_hits":detail.hits,"cache_misses":detail.misses,"preparation_waiters":detail._budget_waiters.size(),"streaming_bytes":streaming_bytes(),"grass":grass_status(scene)}

func streaming_bytes()->int:
 return Engine.get_singleton("TextureStreaming").get_memory_budget_bytes_used() if Engine.has_singleton("TextureStreaming") else -1

func texture_inventory()->Dictionary:
 var data={"classes":{},"streamed_paths":[],"nonstreamed_image_paths":[]}
 var seen={};var pending:Array=[]
 for node in scene.find_children("*","GeometryInstance3D",true,false):
  if node.material_override:pending.append(node.material_override)
  if node.material_overlay:pending.append(node.material_overlay)
  if node is MeshInstance3D:
   for i in node.get_surface_override_material_count():
    var m=node.get_active_material(i)
    if m:pending.append(m)
  elif node is MultiMeshInstance3D and node.multimesh and node.multimesh.mesh:
   for i in node.multimesh.mesh.get_surface_count():
    var m=node.multimesh.mesh.surface_get_material(i)
    if m:pending.append(m)
 while not pending.is_empty():
  var object=pending.pop_back()
  if object==null or seen.has(object.get_instance_id()):continue
  seen[object.get_instance_id()]=true
  if object is Texture:
   var klass=object.get_class();data.classes[klass]=int(data.classes.get(klass,0))+1
   if klass=="StreamedTexture2D":data.streamed_paths.append(object.resource_path)
   elif object is Texture2D and not object.resource_path.is_empty():data.nonstreamed_image_paths.append(object.resource_path)
  if object is Resource:
   for prop in object.get_property_list():
    if prop.type==TYPE_OBJECT:
     var value=object.get(prop.name)
     if value is Texture or value is Material:pending.append(value)
 return data

func measure(label:String,seconds:float=-1,movement:Dictionary={})->Dictionary:
 if seconds<0:seconds=float(options.get("sample",config.sample_seconds))
 var rows:Array=[];var began=Time.get_ticks_usec();var previous=began
 var counters_before=[]
 if options.get("suite","")=="ablation":
  for i in population_actors.size():
   var actor=population_actors[i];var visual=population_visuals[i]
   actor.measure_calls=true;visual.measure_calls=true
   counters_before.append([actor.measured_usec,actor.measured_calls,visual.measured_usec,visual.measured_calls])
 while Time.get_ticks_usec()-began<seconds*1000000 or rows.size()<90:
  if movement.has("from"):
   var phase=clampf(float(Time.get_ticks_usec()-began)/1000000.0/seconds,0,1)
   camera_pose=movement["from"].interpolate_with(movement.to,phase)
   focus_position=movement.focus_from.lerp(movement.focus_to,phase)
  elif movement.has("spin"):
   var phase=clampf(float(Time.get_ticks_usec()-began)/1000000.0/seconds,0,1)
   var base:Transform3D=movement.spin
   camera_pose=Transform3D(Basis(Vector3.UP,phase*TAU)*base.basis,base.origin)
  await process_frame
  var now=Time.get_ticks_usec();var gpu=0.0;var cpu=0.0
  for rid in measure_viewports:
   gpu+=RenderingServer.viewport_get_measured_render_time_gpu(rid);cpu+=RenderingServer.viewport_get_measured_render_time_cpu(rid)
  if RenderingServer.has_method("get_frame_setup_time_gpu"):gpu+=RenderingServer.call("get_frame_setup_time_gpu")
  if RenderingServer.has_method("get_frame_setup_time_cpu"):cpu+=RenderingServer.call("get_frame_setup_time_cpu")
  rows.append([float(now-previous)/1000,gpu,cpu,Performance.get_monitor(Performance.TIME_PROCESS)*1000,Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000,Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),Performance.get_monitor(Performance.MEMORY_STATIC),streaming_bytes()]);previous=now
 var fields=["wall_ms","gpu_ms","render_cpu_ms","process_ms","physics_ms","draws","primitives","vram_bytes","static_bytes","streaming_bytes"]
 var summary={"label":label,"camera":result.current_camera.duplicate(),"movement":str(movement),"frames":rows.size(),"seconds":float(Time.get_ticks_usec()-began)/1000000,"metrics":{},"residency":residency(),"textures":texture_inventory()}
 for column in fields.size():
  var values=[]
  for row in rows:values.append(row[column])
  summary.metrics[fields[column]]=stats(values)
 summary.fps=1000.0/float(summary.metrics.wall_ms.median)
 if not counters_before.is_empty():
  summary.actor_cpu=[]
  for i in population_actors.size():
   var actor=population_actors[i];var visual=population_visuals[i];var before=counters_before[i]
   var physics_calls=actor.measured_calls-before[1];var visual_calls=visual.measured_calls-before[3]
   summary.actor_cpu.append({"node":actor.name,"important":visual.important_character,"physics_calls":physics_calls,"physics_total_us":actor.measured_usec-before[0],"visual_calls":visual_calls,"visual_total_us":visual.measured_usec-before[2]})
 result.samples.append(summary)
 save_json(label,{"fields":fields,"rows":rows,"summary":summary});stage(label)
 return summary

func capture(label:String)->void:
 await RenderingServer.frame_post_draw
 var image=root.get_texture().get_image()
 var job=NpcCapture.new();job.image=image;job.path=OUT.path_join(label+".png");job.task_id=WorkerThreadPool.add_task(job.write);npc_captures.append(job)
 await drain_npc_captures()

func route_benchmark()->void:
 # A deterministic camera track; samples include streaming/preparation hitches.
 var names=["city_near","city_wide","forest","meadow","snow_rock","lake","city_near"]
 for index in names.size():
  var name=names[index];var before=camera_pose;var prior_focus=focus_position
  set_view(name)
  var target=camera_pose
  var movement={}
  if index>0 and index not in [2,4,6]:
   movement={"from":before,"to":target,"focus_from":prior_focus,"focus_to":focus_position}
  var trace=await measure("route_%02d_%s"%[index,name],5.0,movement)
  camera_pose=target
  result.route.append(trace)
  await view_ready();await settle(3.0);await capture("route_%02d_%s"%[index,name])
  await measure("steady_%02d_%s"%[index,name],3.0)
 await measure("route_07_fast_turn",2.0,{"spin":camera_pose})
 set_view("city_near");await view_ready();await settle(3.0)
 await measure("route_08_warm_return",5.0)

func ablation()->void:
 var probes={"city_near":["grass","buildings","npc_render","npc_animation","npc_secondary","npc_motion","materials"],"city_wide":["grass","flowers","trees","buildings","snow","water","npc_render","materials"],"forest":["grass","flowers","moss","trees","shrubs","materials"],"meadow":["grass","flowers"],"snow_rock":["snow","rocks"],"lake":["water"]}
 for view in ["city_near","city_wide","forest","meadow","snow_rock","lake"]:
  set_view(view);await view_ready();await settle(6.0)
  for category in probes[view]:
   reset_population();await settle(float(config.settle_seconds))
   await measure(view+"_"+category+"_A")
   toggle(category,false);reset_population();await settle(float(config.settle_seconds));await measure(view+"_"+category+"_off")
   toggle(category,true);reset_population();await settle(float(config.settle_seconds));await measure(view+"_"+category+"_B")

func distance_benchmark()->void:
 set_view("distance")
 for distance in config.draw_distances_m:
  camera.far=float(distance)*16;result.current_camera.far_m=distance
  await view_ready();await settle(3.0);await measure("distance_%dm"%distance)
 camera.far=512*16

func population_benchmark()->void:
 set_view("city_near")
 var max_passive=population_actors.size()-int(config.important_characters)+1
 for count in [0,8,16,32,64,128]:
  for i in population_actors.size():
   var active=i<count or i>=max_passive
   population_actors[i].process_mode=Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
   population_visuals[i].visible=active
  await settle(3.0);await measure("population_8heroes_%dnpcs"%count)
 for i in population_actors.size():population_actors[i].process_mode=Node.PROCESS_MODE_INHERIT;population_visuals[i].show()

func done()->void:
 await drain_npc_captures()
 result.errors=errors;result.pass=errors.is_empty();result.elapsed_ms=Time.get_ticks_msec()-started_ms
 save_json("result",result)
 if RenderingServer.frame_pre_draw.is_connected(keep_camera):RenderingServer.frame_pre_draw.disconnect(keep_camera)
 if is_instance_valid(scene):scene.queue_free();await frames(4)
 print("CITY_DONE ",JSON.stringify({"pass":errors.is_empty(),"errors":errors,"elapsed_ms":result.elapsed_ms}))
 quit(0 if errors.is_empty() else 1)
