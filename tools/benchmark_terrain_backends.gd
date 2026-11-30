extends SceneTree
## Paired native terrain/foliage evaluation; no source or project settings writes.
const Fixture=preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const Surface=preload("res://scripts/prototypes/ember_terrain_smooth_surface.gd")
const Grass=preload("res://scripts/ember_grass_patch.gd")
const Events=preload("res://scripts/ember_world_diagnostic_events.gd")
const View=preload("res://scripts/ember_world_diagnostic_view.gd")
class LoadProbe extends Node:
 var allowed:Dictionary={}
 var starts:Dictionary={}
 var rows:Array=[]
 var label=""
 func observe(host:Node,consumer:String,stage_name:String,details:Dictionary)->void:
  if not allowed.has(host.get_instance_id()) or consumer!="cover":return
  var id=str(host.get_instance_id())+":"+str(details.get("generation",0))
  var now=Time.get_ticks_usec()
  if stage_name=="calculating":starts[id]=now
  if stage_name=="published":
   rows.append({"label":label,"id":str(host.get_path()),"generation":details.get("generation",0),"published_us":now,"calculation_to_publication_ms":(now-int(starts[id]))/1000. if starts.has(id) else null,"instances":details.get("instances",null)})
var load_probe:LoadProbe
var options:Dictionary={}
var result:Dictionary={"errors":[],"samples":[]}
var out="";var dataset="";var scene:Node;var map:Node;var projection:Node;var camera:Camera3D;var focus:Node3D
var patches:Array=[];var terrain:Node;var candidate_materials:Array=[];var data:Dictionary={}
var hidden_ground:Dictionary={}
var render_overrides:Dictionary={}
var diagnostic_capture=false
var override_us=0
var prepared_control:Node3D
var initial_actors:Array=[]
var neutral:StandardMaterial3D
var backend="current";var begun=0;var source_sha="";var follow:Node
var published:Dictionary={};var deadline_rows:Array=[]
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
 if not ok:result.errors.append(label);printerr("TERRAIN_BACKEND_FAIL ",label)
func stage(label:String)->void:
 result.stage=label;print("TERRAIN_BACKEND_STAGE ",label," ",Time.get_ticks_msec()-begun)
 FileAccess.open(out.path_join("progress.json"),FileAccess.WRITE).store_string(JSON.stringify(result))
func frames(n:int)->void:
 for i in n:await process_frame
func run()->void:
 begun=Time.get_ticks_msec()
 for arg in OS.get_cmdline_user_args():
  var parts=arg.split("=",true,1)
  if parts.size()==2:options[parts[0]]=parts[1]
 if not FileAccess.file_exists("res://.city-engine-review") or DisplayServer.get_name()=="headless":quit(2);return
 out=options.get("output","user://ember-tests/terrain-backends");dataset=options.get("dataset",out.path_join("dataset"))
 DirAccess.make_dir_recursive_absolute(out);DirAccess.make_dir_recursive_absolute(dataset)
 root.size=Vector2i(2560,1440);root.content_scale_size=Vector2i.ZERO;root.scaling_3d_scale=1.
 DisplayServer.window_set_size(root.size);DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
 Engine.max_fps=0;OS.low_processor_usage_mode=false
 var isolated=Fixture.prepare(self,"user://ember-tests/terrain-backends-%d"%OS.get_process_id())
 if isolated.error!=OK:quit(2);return
 var path=options.get("map","res://scenes/landscape_compact.tscn")
 source_sha=FileAccess.get_sha256(path);result.map=path;result.source_sha=source_sha;result.engine=Engine.get_version_info()
 result.gpu=RenderingServer.get_video_adapter_name();result.resolution=str(root.size)
 if options.get("phase","") in ["loads","final"]:
  preload("res://scripts/ember_detail_preparation.gd").cache_root=out.path_join("empty-scatter-cache")
  result.cache_scope="Unique empty application scatter cache; OS/driver caches not flushed; common source floor owner retained."
 scene=load(path).instantiate();scene.sandbox_storage_root="user://ember-tests/terrain-backends-%d"%OS.get_process_id()
 root.add_child(scene);current_scene=scene;map=scene.get_node("Map")
 stage("source_startup")
 var end=Time.get_ticks_msec()+300000
 while not scene._startup_complete and Time.get_ticks_msec()<end:await process_frame
 check(scene._startup_complete,"source startup")
 if not scene._startup_complete:await finish();return
 projection=map._visual_surface_projection
 result.source_startup_ms=Time.get_ticks_msec()-begun
 for node in map.find_children("*","Node3D",true,false):
  if node is Grass and node.detail_kind in [0,2,3] and not node._is_ground_cover():patches.append(node)
 var rig=scene._player.camera_rig;rig.set_process(false)
 focus=Node3D.new();scene.add_child(focus)
 follow=preload("res://scripts/ember_follow_camera.gd").new();follow.target=focus;scene.add_child(follow);follow.set_process(false)
 camera=follow._cam;camera.make_current();camera.fov=70.;camera.far=2048.;camera.near=.8
 result.width=projection.document.width;result.depth=projection.document.depth;result.patch_count=patches.size()
 if options.get("phase","prepare")=="prepare":await prepare();await finish();return
 data=bytes_to_var_with_objects(FileAccess.get_file_as_bytes(dataset.path_join("dataset.bin")))
 check(data.source_sha==source_sha,"dataset matches current authored scene")
 if not result.errors.is_empty():await finish();return
 await compare();await finish()
func set_focus(p:Vector3)->void:
 if not data.is_empty():
  var local=projection.to_local(p);p.y=Surface.sample(data.field,Vector2(local.x,local.z))+projection.global_position.y
 focus.position=p
 camera.global_position=p+Vector3(0,100,220);camera.look_at(p+Vector3(0,12,0))
 # Production detail policy consumes a focus, not arbitrary camera coordinates.
 var local_focus=projection.to_local(p)
 projection.detail_policy.anchor=Vector2(local_focus.x,local_focus.z)
 scene._player.global_position=p+Vector3.UP*4
func prepare()->void:
 stage("offline_prepare_all")
 var start=Time.get_ticks_usec()
 projection.detail_policy.enabled=false
 projection.smooth_column_limit=(projection.document.width+512)*(projection.document.depth+512)*4
 set_focus(Vector3(projection.document.width*.5,64,projection.document.depth*.5))
 var end=Time.get_ticks_msec()+240000;var pending=0;var poll=0
 while Time.get_ticks_msec()<end:
  await process_frame
  if Time.get_ticks_msec()<poll:continue
  poll=Time.get_ticks_msec()+1000;pending=0
  for patch in patches:
   if patch._dirty or patch._rebuilding or patch._visual==null or patch._visual.multimesh==null:pending+=1
  result.prepare_pending=pending;stage("offline_prepare_wait")
  if pending==0:break
 check(pending==0,"all source foliage prepared for the shared placement dataset")
 if pending>0:return
 var groups:Dictionary={};var roots=0
 for patch in patches:
  var mm:MultiMesh=patch._visual.multimesh
  if mm.instance_count==0:continue
  var signature=str(hash(var_to_bytes(mm.mesh.get("_surfaces"))))+":"+str(patch.detail_kind)+":"+str(patch.detail_variant)+":"+str(patch.detail_preset.resource_path if patch.detail_preset!=null else "")
  if not groups.has(signature):
   var material=patch._visual.material_override.duplicate()
   material.shader=material.shader.duplicate()
   groups[signature]={"mesh":mm.mesh,"material":material,"transforms":[],"kind":patch.detail_kind}
  var transforms:Array=groups[signature].transforms
  for i in mm.instance_count:transforms.append(patch._visual.global_transform*mm.get_instance_transform(i));roots+=1
 result.offline_foliage_ms=(Time.get_ticks_usec()-start)/1000.;result.groups=groups.size();result.roots=roots
 # Canonical smoothed field, with the exact fine sample spacing used by Ember.
 stage("offline_height_field")
 var field_start=Time.get_ticks_usec()
 var field:Dictionary
 var width=projection.document.width;var depth=projection.document.depth
 if FileAccess.file_exists(dataset.path_join("dataset.bin")):
  var old=bytes_to_var_with_objects(FileAccess.get_file_as_bytes(dataset.path_join("dataset.bin")))
  check(old.source_sha==source_sha,"reused canonical field belongs to same scene")
  field=old.field
 else:
  var job=Surface.FieldJob.new(projection.document,Rect2i(0,0,width,depth))
  while not job.finished:job.step(5000);await process_frame
  field=job.result
  var image=Image.create_empty(width,depth,false,Image.FORMAT_RF)
  for z in depth:
   for x in width:image.set_pixel(x,z,Color(Surface.corner(field,x,z),0,0))
   if z%32==0:await process_frame
  image.save_exr(dataset.path_join("height.exr"),true)
 var package=[]
 for group:Dictionary in groups.values():
  var index=package.size();var model=Node3D.new();var mesh=MeshInstance3D.new();mesh.name="Foliage_LOD0";mesh.mesh=group.mesh;mesh.material_override=group.material;model.add_child(mesh);mesh.owner=model
  var packed=PackedScene.new();packed.pack(model)
  var model_path=dataset.path_join("foliage_%d.scn"%index);ResourceSaver.save(packed,model_path);model.free()
  package.append({"scene":model_path,"transforms":group.transforms,"kind":group.kind})
 var stored={"source_sha":source_sha,"width":width,"depth":depth,"spacing":1.,"groups":package,"roots":roots,"field":field,"map":result.map,"projection_transform":projection.global_transform}
 FileAccess.open(dataset.path_join("dataset.bin"),FileAccess.WRITE).store_buffer(var_to_bytes_with_objects(stored))
 result.offline_height_ms=(Time.get_ticks_usec()-field_start)/1000.;result.dataset_sha=FileAccess.get_sha256(dataset.path_join("dataset.bin"))
 stage("offline_done")
func make_candidate()->void:
 var start=Time.get_ticks_usec()
 terrain=ClassDB.instantiate("Terrain3D");terrain.name="Terrain3DCandidate"
 terrain.region_size=512;terrain.vertex_spacing=data.spacing;terrain.mesh_size=32;terrain.mesh_lods=7;terrain.free_editor_textures=false
 scene.add_child(terrain);terrain.set_camera(camera);terrain.region_size=512;terrain.collision.mode=0
 terrain.material.world_background=0
 var base_code=FileAccess.get_file_as_string("res://addons/terrain_3d/extras/shaders/minimum.gdshader")
 var fragment=base_code.find("void fragment()")
 base_code=base_code.left(fragment)+"void fragment(){vec2 uv=UV;vec2 uv2=UV2;ALBEDO=vec3(0.12,0.32,0.15);ROUGHNESS=1.;}"
 base_code=base_code.replace("render_mode ","render_mode unshaded, ")
 var shader=Shader.new();shader.code=base_code;terrain.material.shader_override=shader;terrain.material.shader_override_enabled=true
 var image=Image.load_from_file(dataset.path_join("height.exr"));image.convert(Image.FORMAT_RF)
 var offset=projection.global_position
 check(projection.global_basis.is_equal_approx(Basis.IDENTITY),"paired terrain source uses translation without rotation/scale")
 var origin=Vector2i(floori(offset.x/512.)*512,floori(offset.z/512.)*512)
 var inset=Vector2i(roundi(offset.x),roundi(offset.z))-origin
 var size=Vector2i(ceili(float(inset.x+data.width)/512.)*512,ceili(float(inset.y+data.depth)/512.)*512)
 var padded=Image.create_empty(size.x,size.y,false,Image.FORMAT_RF)
 padded.blit_rect(image,Rect2i(0,0,image.get_width(),image.get_height()),inset)
 var controls=PackedByteArray();controls.resize(size.x*size.y*4)
 for z in size.y:
  for x in size.x:
   if x<inset.x or x>=inset.x+data.width or z<inset.y or z>=inset.y+data.depth:controls.encode_u32((x+z*size.x)*4,4)
 var control=Image.create_from_data(size.x,size.y,false,Image.FORMAT_RF,controls)
 var maps:Array[Image]=[padded,control,null];terrain.data.import_images(maps,Vector3(origin.x,0,origin.y))
 terrain.show_grey=false;terrain.show_checkered=false;terrain.show_colormap=false
 for node in projection.find_children("Ground","MeshInstance3D",true,false):
  terrain.render_layers=node.layers;break
 result.terrain_import_ms=(Time.get_ticks_usec()-start)/1000.
 start=Time.get_ticks_usec()
 for index in data.groups.size():
  var group:Dictionary=data.groups[index]
  var asset=ClassDB.instantiate("Terrain3DMeshAsset");asset.scene_file=load(group.scene)
  asset.cast_shadows=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  asset.height_offset=0.;asset.last_lod=0;asset.last_shadow_lod=0;asset.shadow_impostor=0
  asset.lod0_range=(projection.detail_policy.detail_release_m+16.)*16.;asset.fade_margin=0.
  terrain.assets.set_mesh_asset(index,asset)
  var mesh=asset.get_mesh(0)
  for surface in mesh.get_surface_count():
   var material=mesh.surface_get_material(surface)
   if material is ShaderMaterial:
    material.set_shader_parameter("world_detail_fade_enabled",true)
    material.set_shader_parameter("world_detail_fade_range",Vector2(16.,24.)*16.)
    candidate_materials.append(material)
 for id in data.groups.size():
  var transforms:Array[Transform3D]=[];transforms.assign(data.groups[id].transforms)
  terrain.instancer.add_transforms(id,transforms,PackedColorArray(),false)
 terrain.instancer.update_mmis()
 var limit=Time.get_ticks_msec()+30000
 while Time.get_ticks_msec()<limit:
  await process_frame
  if native_root_count()==int(data.roots):break
 result.native_roots=native_root_count();result.expected_roots=data.roots
 result.native_groups=[];result.native_regions=[]
 for asset in terrain.assets.get_mesh_list():
  result.native_groups.append({"id":asset.id,"count":asset.get_instance_count(),"lods":asset.get_lod_count()})
 for loc in terrain.data.get_region_locations():
  var count=0;var reg=terrain.data.get_region(loc)
  for cells in reg.instances.values():
   for triple in cells.values():count+=triple[0].size()
  result.native_regions.append({"loc":str(loc),"stored_roots":count})
 check(native_root_count()==int(data.roots),"native Terrain3D publishes every identical foliage placement")
 result.prepared_foliage_upload_ms=(Time.get_ticks_usec()-start)/1000.
 var error=0.;var count=0;var rng=RandomNumberGenerator.new();rng.seed=20261108
 for i in 2000:
  var at=Vector2(rng.randf_range(2,data.width-3),rng.randf_range(2,data.depth-3))
  var height=terrain.data.get_surface_height(projection.to_global(Vector3(at.x,0,at.y)))
  if is_finite(height):error=maxf(error,absf(height-Surface.sample(data.field,at)));count+=1
 result.height_samples=count;result.max_height_difference_m=error/16.
 check(count==2000 and error/16.<.005,"matching fine height field within 5mm")
 terrain.hide()
func native_root_count()->int:
 var count=0
 for asset in terrain.assets.get_mesh_list():
  if asset!=null:count+=asset.get_instance_count()
 return count
func make_prepared_control()->void:
 prepared_control=Node3D.new();prepared_control.name="PreparedFoliageControl";scene.add_child(prepared_control)
 var count=0
 for id in data.groups.size():
  var group:Dictionary=data.groups[id];var clusters:Dictionary={}
  for t:Transform3D in group.transforms:
   var cell=Vector2i(floori(t.origin.x/64.),floori(t.origin.z/64.))
   if not clusters.has(cell):clusters[cell]=[]
   clusters[cell].append(t)
  for transforms:Array in clusters.values():
   var mesh=terrain.assets.get_mesh_asset(id).get_mesh(0)
   var many=MultiMeshInstance3D.new();many.multimesh=MultiMesh.new();many.multimesh.transform_format=MultiMesh.TRANSFORM_3D;many.multimesh.mesh=mesh;many.multimesh.instance_count=transforms.size()
   for i in transforms.size():many.multimesh.set_instance_transform(i,transforms[i]);count+=1
   many.material_override=mesh.surface_get_material(0);many.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;prepared_control.add_child(many)
 check(count==int(data.roots),"prepared current control has the same root count")
 result.prepared_control_instances=count;result.prepared_control_clusters=prepared_control.get_child_count();prepared_control.hide()
func select_backend(choice:String)->void:
 backend=choice
 terrain.visible=choice=="terrain3d"
 projection.set_process(true) # Same source floor/collision/cover/observer clocks in all cases.
 prepared_control.visible=choice=="current_prepared"
 for patch in patches:
  if choice!="current":
   if patch._rebuilding:patch._dirty=true
   patch._detail_resident=false
   preload("res://scripts/ember_detail_preparation.gd").cancel_patch(patch)
  else:patch._detail_poll_epoch=-1
  patch.process_mode=Node.PROCESS_MODE_INHERIT if choice=="current" else Node.PROCESS_MODE_DISABLED
  patch.set_process(choice=="current")
func visibility_dirty(id:int)->void:
 if render_overrides.has(id):render_overrides[id].dirty=true
func override_instance(node:GeometryInstance3D,wanted:bool,ground:bool)->void:
 var id=node.get_instance_id()
 if not render_overrides.has(id):
  render_overrides[id]={"dirty":true,"visible":null,"material":null}
  node.visibility_changed.connect(visibility_dirty.bind(id))
 var cached:Dictionary=render_overrides[id]
 if cached.dirty or cached.visible!=wanted:
  RenderingServer.instance_set_visible(node.get_instance(),wanted);cached.visible=wanted;cached.dirty=false
 if ground and not diagnostic_capture:
  var material=node.material_override.get_instance_id() if node.material_override!=null else 0
  if cached.material!=material:
   RenderingServer.instance_geometry_set_material_override(node.get_instance(),neutral.get_rid());cached.material=material
func apply_ground()->void:
 var start=Time.get_ticks_usec()
 for host in projection.get_children():
  for label in ["Ground","ResidencyEdge"]:
   var node=host.get_node_or_null(label)
   if node is MeshInstance3D:override_instance(node,backend!="terrain3d" and node.is_visible_in_tree(),true)
 for patch in patches:
  if is_instance_valid(patch._visual):override_instance(patch._visual,backend=="current" and patch._visual.is_visible_in_tree(),false)
 override_us=Time.get_ticks_usec()-start
func route_point(distance_m:float)->Vector3:
 var corners=[Vector2(12,12),Vector2(60,12),Vector2(60,60),Vector2(12,60),Vector2(12,12)]
 var segment=clampi(int(distance_m/48.),0,3);var t=clampf((distance_m-segment*48.)/48.,0.,1.)
 var at:Vector2=corners[segment].lerp(corners[segment+1],t)*16.
 return projection.to_global(Vector3(at.x,64,at.y))
func readiness()->Dictionary:
 var needed=0;var late=0;var instances=0;var native_ready=backend!="terrain3d" or native_root_count()==int(data.roots)
 for patch in patches:
  var area:Rect2=patch._world_area();var at=Vector2(focus.position.x,focus.position.z)
  if at.distance_to(at.clamp(area.position,area.end))>12.*16.:continue
  needed+=1
  if backend=="current":
   if patch._dirty or patch._rebuilding or patch._visual==null or patch._visual.multimesh==null:late+=1
   elif patch._visual.multimesh!=null:instances+=patch._visual.multimesh.instance_count
  elif not native_ready:late+=1
 return {"required_patches":needed,"late_patches":late,"published_instances_near":instances if backend=="current" else null}
func stats(values:Array)->Dictionary:
 if values.is_empty():return {}
 var ordered=values.duplicate();ordered.sort();var n=ordered.size();var over=0
 for v in ordered:
  if v>8.3333:over+=1
 return {"median":ordered[int(n*.5)],"p95":ordered[mini(n-1,int(n*.95))],"p99":ordered[mini(n-1,int(n*.99))],"max":ordered[-1],"over_8_33_percent":100.*over/n}
func measure_route(label:String,speed:float)->void:
 stage(label)
 if load_probe!=null:load_probe.label=label+"_settle"
 for pose in initial_actors:
  var actor=pose.node
  actor.global_transform=pose.transform;actor.velocity=Vector3.ZERO;actor.reset_physics_interpolation()
 set_focus(route_point(0));await frames(90)
 if load_probe!=null:load_probe.label=label
 var rid=root.get_viewport_rid();RenderingServer.viewport_set_measure_render_time(rid,true)
 var rows=[];var walls=[];var cpus=[];var gpus=[];var last=Time.get_ticks_usec();var elapsed=0.;var next_check=0.;var readiness_rows=[]
 while elapsed<192./speed:
  var at=route_point(elapsed*speed);set_focus(at)
  
  if backend!="current":
   for material in candidate_materials:material.set_shader_parameter("world_detail_anchor",Vector3(at.x,0,at.z))
  await process_frame
  var now=Time.get_ticks_usec();var wall=(now-last)/1000.;last=now;elapsed+=wall/1000.
  var cpu=RenderingServer.viewport_get_measured_render_time_cpu(rid);var gpu=RenderingServer.viewport_get_measured_render_time_gpu(rid)
  walls.append(wall);cpus.append(cpu);gpus.append(gpu)
  rows.append([elapsed,wall,cpu,gpu])
  if elapsed>=next_check:
   var state=readiness();state.override_us=override_us;state.time=elapsed;state.distance_m=elapsed*speed;readiness_rows.append(state);next_check=elapsed+.1
 var late_samples=0;var max_late=0
 for row in readiness_rows:
  if row.late_patches>0:late_samples+=1;max_late=maxi(max_late,row.late_patches)
 var sample={"label":label,"backend":backend,"speed_mps":speed,"wall_ms":stats(walls),"render_cpu_ms":stats(cpus),"gpu_ms":stats(gpus),"mean_fps":1000.*walls.size()/maxf(.001,walls.reduce(func(a,b):return a+b,0.)),"rows":rows,"readiness":readiness_rows,"late_samples":late_samples,"max_late_patches":max_late}
 result.samples.append(sample)
 if load_probe!=null:load_probe.label="between_intervals"
 stage(label+"_done")
func compare()->void:
 result.scope="Same authored main72m, objects, animated rigs, source foliage placements/meshes/materials; neutral matched ground fragments. Camera flight moves player focus; same source terrain/floor/cover clocks and physical owner remain active in every case. Matched shadow flags. Actor mode is recorded. Not production migration or final art/gameplay acceptance."
 result.actor_mode=options.get("actors","live")
 for actor in scene.find_children("*","CharacterBody3D",true,false):
  initial_actors.append({"node":actor,"transform":actor.global_transform})
  if actor==scene._player or result.actor_mode=="paused":actor.set_physics_process(false)
 for layer in scene.find_children("*","CanvasLayer",true,false):layer.hide()
 neutral=StandardMaterial3D.new();neutral.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;neutral.albedo_color=Color(.12,.32,.15).linear_to_srgb()
 await make_candidate();make_prepared_control()
 RenderingServer.frame_pre_draw.connect(apply_ground)
 if options.get("probe","")=="true":return
 if options.get("phase","")=="visual":await visual_route();return
 if options.get("phase","")=="loads":
  load_probe=LoadProbe.new();scene.add_child(load_probe)
  for patch in patches:load_probe.allowed[patch.get_instance_id()]=true
  Events.subscribe(load_probe)
  for choice in ["current","current_prepared","terrain3d"]:
   select_backend(choice);load_probe.label=choice
   await measure_route("empty_cache_"+choice,20.)
  Events.unsubscribe(load_probe);result.publications=load_probe.rows
  await visual_route();return
 if not result.errors.is_empty():return
 if options.get("phase","")=="final":
  load_probe=LoadProbe.new();scene.add_child(load_probe)
  for patch in patches:load_probe.allowed[patch.get_instance_id()]=true
  Events.subscribe(load_probe)
 for speed in [8.,20.]:
  select_backend("current");await measure_route("current_%d"%int(speed),speed)
  select_backend("current_prepared");await measure_route("current_prepared_%d"%int(speed),speed)
  select_backend("terrain3d");await measure_route("terrain3d_%d"%int(speed),speed)
  select_backend("current");await measure_route("current_return_%d"%int(speed),speed)
 if load_probe!=null:Events.unsubscribe(load_probe);result.publications=load_probe.rows
 # Captures and diagnostics are outside every performance interval.
 for choice in ["current","current_prepared","terrain3d"]:
  select_backend(choice);set_focus(route_point(16.));await frames(90)
  if choice!="current":
   for material in candidate_materials:material.set_shader_parameter("world_detail_anchor",Vector3(focus.position.x,0,focus.position.z))
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png(out.path_join(choice+"-normal.png"))
  diagnostic_capture=true
  var view=View.new();scene.add_child(view);view.start(map);await frames(240)
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png(out.path_join(choice+"-diagnostic.png"))
  if choice=="terrain3d":
   result.native_diagnostics=[]
   for adapter in view.native_providers.values():result.native_diagnostics.append(adapter.state)
  view.close();view.queue_free();diagnostic_capture=false
  for row in render_overrides.values():row.material=null
  await frames(4)
 stage("comparison_done")
func visual_route()->void:
 result.scope="Warm visual replay only; JPEG capture timing is not benchmark FPS or cold reveal proof."
 for choice in ["current","current_prepared","terrain3d"]:
  select_backend(choice)
  var folder=out.path_join(choice);DirAccess.make_dir_recursive_absolute(folder)
  set_focus(route_point(8.));await frames(120)
  var start=Time.get_ticks_msec();var frame=0
  while Time.get_ticks_msec()-start<5000:
   var elapsed=(Time.get_ticks_msec()-start)/1000.
   set_focus(route_point(8.+elapsed*4.))
   if choice!="current":
    for material in candidate_materials:material.set_shader_parameter("world_detail_anchor",Vector3(focus.position.x,0,focus.position.z))
   await RenderingServer.frame_post_draw
   root.get_texture().get_image().save_jpg(folder.path_join("%04d.jpg"%frame),.88);frame+=1
   await create_timer(.06).timeout
  result[choice+"_capture_frames"]=frame
 stage("visual_done")
func finish()->void:
 if RenderingServer.frame_pre_draw.is_connected(apply_ground):RenderingServer.frame_pre_draw.disconnect(apply_ground)
 check(FileAccess.get_sha256(result.map)==source_sha,"authored scene SHA unchanged")
 result.pass=result.errors.is_empty()
 FileAccess.open(out.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(result))
 print("TERRAIN_BACKEND_RESULT ",JSON.stringify({"pass":result.pass,"errors":result.errors,"output":out,"sample_count":result.samples.size()}))
 if is_instance_valid(scene):scene.queue_free();await frames(4)
 quit(0 if result.pass else 1)
