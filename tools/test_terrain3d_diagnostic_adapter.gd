extends SceneTree
const View=preload("res://scripts/ember_world_diagnostic_view.gd")
const Colours=preload("res://scripts/ember_diagnostic_lod_mesh.gd")
var errors:Array=[]
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
 for i in n:await process_frame
func check(ok:bool,label:String)->void:
 if not ok:errors.append(label);printerr("TERRAIN3D_DIAGNOSTIC_FAIL ",label)
func run()->void:
 if not ClassDB.class_exists("Terrain3D"):print("TERRAIN3D_DIAGNOSTIC skipped: optional Terrain3D absent");quit();return
 if DisplayServer.get_name()=="headless":quit(2);return
 root.size=Vector2i(640,480);root.content_scale_size=Vector2i.ZERO;DisplayServer.window_set_size(root.size)
 var world=Node3D.new();root.add_child(world);current_scene=world
 root.use_taa=false
 var environment=WorldEnvironment.new();environment.environment=Environment.new();environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color("18212b");environment.environment.tonemap_mode=Environment.TONE_MAPPER_LINEAR;world.add_child(environment)
 var camera=Camera3D.new();world.add_child(camera);camera.position=Vector3(128,110,270);camera.look_at(Vector3(128,12,128));camera.far=1500;camera.make_current()
 var terrain=ClassDB.instantiate("Terrain3D");terrain.free_editor_textures=false;terrain.mesh_size=16;terrain.mesh_lods=5;terrain.vertex_spacing=1.;terrain.region_size=256;world.add_child(terrain);terrain.region_size=256;terrain.collision.mode=0;terrain.set_camera(camera);terrain.material.world_background=0
 var height=Image.create_empty(256,256,false,Image.FORMAT_RF)
 for z in 256:
  for x in 256:height.set_pixel(x,z,Color(10.+12.*sin(x*.025)*sin(z*.025),0,0))
 var images:Array[Image]=[height,null,null];terrain.data.import_images(images,Vector3.ZERO)
 var region=terrain.data.get_region(Vector2i.ZERO)
 var control=region.get_control_map();var raw=control.get_data()
 for z in range(92,116):
  for x in range(88,112):raw.encode_u32((x+z*256)*4,4)
 region.set_control_map(Image.create_from_data(256,256,false,Image.FORMAT_RF,raw));terrain.data.update_maps(1)
 var source=terrain.material;var original_shader=source.shader_override;var original_flag=source.shader_override_enabled
 var native_height=terrain.data.get_region(Vector2i.ZERO).get_height_map().get_data().duplicate()
 var model=Node3D.new();var mi=MeshInstance3D.new();mi.name="Test_LOD0";mi.mesh=BoxMesh.new();mi.mesh.size=Vector3(10,30,10);var material=StandardMaterial3D.new();material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;material.albedo_color=Color.CORAL;mi.material_override=material;model.add_child(mi);mi.owner=model
 var packed=PackedScene.new();packed.pack(model);model.free()
 var asset=ClassDB.instantiate("Terrain3DMeshAsset");asset.scene_file=packed;asset.height_offset=0;asset.lod0_range=1000;terrain.assets.set_mesh_asset(0,asset)
 var transforms:Array[Transform3D]=[Transform3D(Basis.IDENTITY,Vector3(128,25,128))];terrain.instancer.add_transforms(0,transforms)
 await frames(30)
 var own_material=asset.get_mesh(0).surface_get_material(0)
 await RenderingServer.frame_post_draw
 var before=root.get_texture().get_image()
 var view=View.new();world.add_child(view);view.start(terrain)
 await frames(45);await RenderingServer.frame_post_draw
 var diagnostic=root.get_texture().get_image();var histogram={}
 for y in range(0,diagnostic.get_height(),2):
  for x in range(0,diagnostic.get_width(),2):
   var pixel=diagnostic.get_pixel(x,y)
   for level in Colours.PALETTE.size():
    var c:Color=Colours.PALETTE[level]
    if absf(pixel.r-c.r)+absf(pixel.g-c.g)+absf(pixel.b-c.b)<.025:histogram[level]=histogram.get(level,0)+1;break
 var background=before.get_pixel(0,0);var mismatch=0
 for y in before.get_height():
  for x in before.get_width():
   var a=before.get_pixel(x,y);var b=diagnostic.get_pixel(x,y)
   if a.is_equal_approx(background)!=b.is_equal_approx(background):mismatch+=1
 check(mismatch==0,"exact height/hole/foliage silhouette mask preserved")
 check(view.native_providers.size()==1,"same observer discovers native Terrain3D provider")
 check(histogram.size()>1,"actual native clipmap renders distinct LOD colours")
 check(terrain.material==source and source.shader_override==original_shader and source.shader_override_enabled==original_flag,"terrain author resource identity and override flags unchanged")
 check(asset.get_mesh(0).surface_get_material(0)==own_material,"foliage source surface material unchanged")
 check(terrain.data.get_region(Vector2i.ZERO).get_height_map().get_data()==native_height,"height bytes unchanged")
 var states=[]
 for adapter in view.native_providers.values():states.append(adapter.state)
 view.close();view.queue_free();await frames(30);await RenderingServer.frame_post_draw
 var after=root.get_texture().get_image();check(before.get_data()==after.get_data(),"exact rendered image restored after diagnostic session")
 var folder="user://ember-tests/terrain3d-diagnostic";DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
 before.save_png(folder+"/normal.png");diagnostic.save_png(folder+"/diagnostic.png");after.save_png(folder+"/restored.png")
 var late_view=View.new();world.add_child(late_view);late_view.start(terrain)
 var late=ClassDB.instantiate("Terrain3D");late.free_editor_textures=false;late.hide();world.add_child(late)
 await create_timer(.4).timeout
 check(late_view.native_providers.size()==2,"Terrain3D added after enable joins the observer after native initialization")
 for adapter in late_view.native_providers.values():
  if adapter.subject.get_ref()==late:check(adapter.state.get("backend","")=="Terrain3D","late native material becomes ready")
 late.queue_free();await create_timer(.4).timeout
 check(late_view.native_providers.size()==1,"released Terrain3D provider is restored and removed")
 late_view.close();late_view.queue_free();await frames(2)
 print("TERRAIN3D_DIAGNOSTIC ",JSON.stringify({"pass":errors.is_empty(),"errors":errors,"histogram":histogram,"coverage_mismatches":mismatch,"state":states,"output":ProjectSettings.globalize_path(folder)}))
 world.queue_free();await frames(3);quit(0 if errors.is_empty() else 1)
