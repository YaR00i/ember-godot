## Real detailed stone: isolate full snow coverage from grain/light, then orbit.
extends SceneTree
const Paint=preload("res://scripts/ember_mesh_moss_target.gd")
const Moss=preload("res://scripts/ember_object_moss.gd")
func _initialize():run.call_deferred()
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var scene=Node3D.new();root.add_child(scene);current_scene=scene
 var rock=load("res://prefabs/voxels/vox_painted_rock_group.tscn").instantiate();scene.add_child(rock);rock.set_world_look(0)
 for f in 60:await process_frame
 var visual=rock.get_node("Mesh");var bounds=visual.global_transform*visual.get_aabb();var center=bounds.get_center()
 var paint=Paint.new();paint.visual_path=NodePath("../Mesh");paint.cover_kind=12;var mask=PackedByteArray();mask.resize(Moss.BYTE_COUNT);mask.fill(255);paint.moss_mask=mask;rock.add_child(paint)
 for f in 15:await process_frame
 var native=not paint._snow_bindings.is_empty() and paint._cover==null
 var code=""
 if native:
  var material=visual.material_override
  var body=FileAccess.get_file_as_string("res://shaders/ember_compact_terrain_body.gdshaderinc").replace("render_mode cull_back;","render_mode cull_back, unshaded;")
  var snow=FileAccess.get_file_as_string("res://shaders/ember_object_snow.gdshaderinc").replace("ember_snow_colour(world_position)","vec3(1.0,0.0,1.0)")
  body=body.replace('#include "res://shaders/ember_object_snow.gdshaderinc"',snow)
  code=material.shader.code.replace('#include "res://shaders/ember_compact_terrain_body.gdshaderinc"',body)
  var shader=Shader.new();shader.code=code;material.shader=shader
 else:
  code=paint._overlay.shader.code.replace('render_mode depth_draw_never;','render_mode depth_draw_never, unshaded;').replace('color = ember_snow_colour(cover_world_position);','color = vec3(1.0,0.0,1.0);')
  var shader=Shader.new();shader.code=code;paint._overlay.shader=shader
 print("ROCK_CHECK native=",native)
 var probes=[]
 for surface in visual.mesh.get_surface_count():
  var arrays=visual.mesh.surface_get_arrays(surface);var vertices=arrays[Mesh.ARRAY_VERTEX];var normals=arrays[Mesh.ARRAY_NORMAL];var indices=arrays[Mesh.ARRAY_INDEX]
  for i in range(0,indices.size() if indices!=null and indices.size() else vertices.size(),3):
   var ids=[indices[i],indices[i+1],indices[i+2]] if indices!=null and indices.size() else [i,i+1,i+2]
   var n=(visual.global_basis.inverse().transposed()*(normals[ids[0]]+normals[ids[1]]+normals[ids[2]])).normalized()
   if n.y<.85:continue
   for bary in [Vector3(.33,.33,.34),Vector3(.6,.2,.2),Vector3(.2,.6,.2),Vector3(.2,.2,.6)]:
    var point=visual.to_global(vertices[ids[0]]*bary.x+vertices[ids[1]]*bary.y+vertices[ids[2]]*bary.z)
    probes.append([point,n])
 print("ROCK_CHECK probes=",probes.size()," material=",visual.material_override.shader.resource_path)
 var camera=Camera3D.new();scene.add_child(camera);camera.fov=48;camera.make_current()
 var directory="user://snow_rock_check";DirAccess.make_dir_recursive_absolute(directory)
 var missing=[];var valid_samples=0
 for disabled in ([false] if native else [false,true]):
  if not native:
   var diagnostic=Shader.new();diagnostic.code=code.replace('depth_draw_never, unshaded','depth_draw_never, unshaded, depth_test_disabled') if disabled else code;paint._overlay.shader=diagnostic
  var absent=0;var count=0
  for frame in 48:
   var angle=-.5+frame/47.0
   var eye=center+Vector3(sin(angle)*80,65,cos(angle)*80);camera.look_at_from_position(eye,center)
   await process_frame;await RenderingServer.frame_post_draw
   var image=root.get_texture().get_image()
   for probe in probes:
    var point=probe[0];var normal=probe[1]
    var query=PhysicsRayQueryParameters3D.create(eye,point-normal*.3)
    var hit=scene.get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty() or hit.position.distance_to(point)>.4:continue
    var uv=camera.unproject_position(point)*Vector2(image.get_size())/root.get_visible_rect().size
    var pink=false
    for dy in range(-1,2):
     for dx in range(-1,2):
      var xy=Vector2i(uv)+Vector2i(dx,dy)
      if xy.x<0 or xy.y<0 or xy.x>=image.get_width() or xy.y>=image.get_height():continue
      var c=image.get_pixelv(xy)
      pink=pink or (c.r>.8 and c.b>.8 and c.g<.2)
    absent+=int(not pink);count+=1
   if frame in [0,24,47]:image.save_png(directory+"/%s_%d.png"%["off" if disabled else "on",frame])
  var rate=float(absent)/max(1,count);missing.append(rate);valid_samples=max(valid_samples,count)
  print("ROCK_CHECK depth_disabled=",disabled," missing=",rate," count=",count)
 print("ROCK_CHECK ",missing);quit(1 if missing[0]>.01 or not native or valid_samples<1000 else 0)
