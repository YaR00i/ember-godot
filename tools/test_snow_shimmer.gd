## Subpixel camera motion over sparse snow; bare surface is the control.
extends SceneTree
const Paint=preload("res://scripts/ember_mesh_moss_target.gd")
const Moss=preload("res://scripts/ember_object_moss.gd")
const Surface=preload("res://scripts/ember_surface_cover.gd")
func _initialize():run.call_deferred()
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var scene=Node3D.new();root.add_child(scene);current_scene=scene
 var env=WorldEnvironment.new();var e=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(0.07,0.09,0.12);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color.WHITE;e.ambient_light_energy=0.7;env.environment=e;scene.add_child(env)
 var light=DirectionalLight3D.new();light.rotation_degrees=Vector3(-48,-30,0);scene.add_child(light)
 var rock=Node3D.new();scene.add_child(rock)
 var visual=MeshInstance3D.new();var plane=PlaneMesh.new();plane.size=Vector2(72,72);plane.subdivide_width=31;plane.subdivide_depth=31;visual.mesh=plane;rock.add_child(visual)
 var base=StandardMaterial3D.new();base.albedo_color=Color(.13,.16,.13);base.roughness=1.0;visual.material_override=base
 var overlay=MeshInstance3D.new();overlay.mesh=plane;rock.add_child(overlay);overlay.position.y=.035
 var material=ShaderMaterial.new();material.shader=Surface.snow_shader();material.set_shader_parameter("snow",true);Surface.bind_snow(material,16.0)
 var image=Image.create(8,8,false,Image.FORMAT_RGBA8);image.fill(Color(.3,1,1,1));image.generate_mipmaps();material.set_shader_parameter("coverage_map",ImageTexture.create_from_image(image));overlay.material_override=material
 var bounds=visual.global_transform*visual.get_aabb();var center=bounds.get_center()
 var camera=Camera3D.new();scene.add_child(camera);camera.fov=48;camera.make_current()
 var eye=center+Vector3(0,320,460);camera.look_at_from_position(eye,center)
 var ground_ok=await measure(camera,overlay,visual,center,eye,"ground")
 rock.free()
 var prop=Node3D.new();scene.add_child(prop)
 var object_mesh=MeshInstance3D.new();object_mesh.name="Mesh";object_mesh.mesh=plane;object_mesh.material_override=base;object_mesh.rotation_degrees.x=80;prop.add_child(object_mesh)
 var paint=Paint.new();paint.visual_path=NodePath("../Mesh");paint.cover_kind=Surface.SNOW
 var mask=PackedByteArray();mask.resize(Moss.BYTE_COUNT);mask.fill(255);paint.moss_mask=mask;prop.add_child(paint)
 for f in 20:await process_frame
 var mesh_ok=await measure(camera,paint._cover,object_mesh,center,eye,"mesh80")
 print("SNOW_STABILITY ground=",ground_ok," mesh=",mesh_ok)
 quit(0 if ground_ok and mesh_ok else 1)

func measure(camera:Camera3D,overlay:Node3D,visual:MeshInstance3D,center:Vector3,eye:Vector3,label:String)->bool:
 camera.look_at_from_position(eye,center)
 print("SNOW_STABILITY surface=",label)
 var probes=[]
 var faces=visual.mesh.get_faces()
 for i in range(0,faces.size(),3):
  var a=visual.to_global(faces[i]);var b=visual.to_global(faces[i+1]);var c=visual.to_global(faces[i+2])
  for u in [0.15,0.35,0.55]:
   for v in [0.15,0.35,0.55]:
    if u+v<0.9:probes.append(a*u+b*v+c*(1-u-v))
 var path="user://snow_stability/"+label;DirAccess.make_dir_recursive_absolute(path);DirAccess.make_dir_recursive_absolute(path+"/frames")
 for f in 40:await process_frame
 var ranges=[];var means=[]
 for enabled in [true,false]:
  overlay.visible=enabled
  for f in 5:await process_frame
  var lo=[];var hi=[]
  for p in probes:lo.append(1.0);hi.append(0.0)
  var changes=[];var previous=[];var total=0.0;var samples=0
  for f in 36:
   camera.look_at_from_position(eye+Vector3(sin(f*0.3)*0.25,0,0),center)
   await process_frame;await RenderingServer.frame_post_draw
   var im=root.get_texture().get_image();var values=[]
   for i in probes.size():
    var uv=camera.unproject_position(probes[i])*Vector2(im.get_size())/root.get_visible_rect().size;var x=clampi(int(uv.x),1,im.get_width()-2);var y=clampi(int(uv.y),1,im.get_height()-2)
    var value=im.get_pixel(x,y).get_luminance();total+=value;samples+=1;values.append(value);lo[i]=min(lo[i],value);hi[i]=max(hi[i],value)
   if not previous.is_empty():
    for i in values.size():changes.append(abs(values[i]-previous[i]))
   previous=values
   if enabled and OS.get_cmdline_user_args().has("--capture"):
    im.resize(1280,720);im.save_png(path+"/frames/frame_%03d.png"%f)
  var amplitude=[]
  for i in probes.size():amplitude.append(hi[i]-lo[i])
  ranges.append(amplitude);means.append(total/max(1,samples));changes.sort()
  print("SNOW_STABILITY enabled=",enabled," p95/p99/max=",[changes[int(changes.size()*.95)],changes[int(changes.size()*.99)],changes[-1]])
 var excess=[];var flicker=0
 for i in probes.size():
  var delta=max(0.0,ranges[0][i]-ranges[1][i]);excess.append(delta)
  if delta>0.12:flicker+=1
 excess.sort();var rate=float(flicker)/max(1,probes.size())
 print("SNOW_STABILITY excess p95/p99/max=",[excess[int(excess.size()*.95)],excess[int(excess.size()*.99)],excess[-1]]," flicker_rate=",rate)
 # Stability must retain the snow, and nearby powder must retain visible grains.
 overlay.visible=true;camera.look_at_from_position(center+Vector3(0,32,46),center)
 for f in 5:await process_frame
 await RenderingServer.frame_post_draw
 var close=root.get_texture().get_image();var dx=0.0;var dy=0.0;var mid=close.get_size()/2;var sum=0.0;var squares=0.0;var count=0
 for y in range(mid.y-64,mid.y+64):
  for x in range(mid.x-64,mid.x+64):
   var v=close.get_pixel(x,y).get_luminance();sum+=v;squares+=v*v;count+=1
   dx+=pow(v-close.get_pixel(x+1,y).get_luminance(),2);dy+=pow(v-close.get_pixel(x,y+1).get_luminance(),2)
 var variance=squares/count-pow(sum/count,2)
 var round_grain=min(dx,dy)/max(max(dx,dy),0.0001)
 var retained=means[0]>means[1]+0.04 and variance>0.002 and round_grain>0.10
 print("SNOW_STABILITY means=",means," near_variance=",variance," grain_xy_ratio=",round_grain," retained=",retained)
 print("SNOW_STABILITY ","FAIL" if rate>0.002 or not retained else "PASS")
 return rate<=0.002 and retained
