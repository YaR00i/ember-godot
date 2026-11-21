extends SceneTree
## Real overview publication and fine hosts must participate in the same floor
## capture before a water-field commit, including replacement and release.
const Terrain=preload("res://scripts/prototypes/ember_terrain_pilot_resource.gd")
const Builder=preload("res://scripts/prototypes/ember_terrain_pilot_mesh.gd")
const ProjectionOwner=preload("res://scripts/prototypes/ember_terrain_pilot_projection.gd")
const WaterOwner=preload("res://scripts/prototypes/ember_compact_planar_reflection_study.gd")
var errors:Array[String]=[]
var records:Array=[]
func check(ok:bool,label:String)->void:
 if not ok:errors.append(label)
func _initialize()->void:run.call_deferred()
func run()->void:
 var source=Terrain.new();source.width=128;source.depth=64;source.height_limit=32
 source.palette=PackedColorArray([Color.TRANSPARENT,Color.BROWN,Color.SKY_BLUE])
 for channel in source.Sections.CHANNELS:
  var values=PackedInt32Array() if channel in ["heights","water_levels"] else PackedByteArray()
  values.resize(source.width*source.depth)
  values.fill(8 if channel=="heights" else 16 if channel=="water_levels" else 2 if channel=="water_materials" else 1)
  source.set(channel,values)
 var projection=ProjectionOwner.new();root.add_child(projection);projection.set_process(false)
 projection.document=source;projection.ground_style=1
 var job=Builder.OverviewJob.new(source,Rect2i(0,0,128,64));job.run(func():return false)
 var overview=Node3D.new();projection.add_child(overview)
 for title in ["Ground","Water"]:
  var visual=MeshInstance3D.new();visual.name=title;overview.add_child(visual)
 projection._overviews[Vector2i.ZERO]={"node":overview,"data":job.result,"revision":1}
 projection._publish_overview(Vector2i.ZERO,{})
 var ground=overview.get_node("Ground") as MeshInstance3D
 check(ground.mesh!=null and ground.mesh.get_surface_count()>0,"underwater coarse geometry exists before fine residency")
 check((ground.layers & WaterOwner.REFRACTION_PASS_LAYER)!=0,"coarse lake floor visible to underwater capture")
 var fine=projection._new_tile_host("FineBeforeWaterCommit",true)
 check((fine.get_node("Ground").layers & WaterOwner.REFRACTION_PASS_LAYER)!=0,"new fine ground visible without another water commit")
 check((fine.get_node("ResidencyEdge").layers & WaterOwner.REFRACTION_PASS_LAYER)!=0,"pooled fine seam belongs to underwater pass")
 var plain=projection._new_tile_host("FineWithoutPool")
 projection._tiles[Vector2i.ZERO]=plain
 projection._publish_overview(Vector2i.ZERO,{Vector2i.ZERO:true})
 var seam=overview.get_node_or_null("ResidencyEdge") as MeshInstance3D
 check(seam!=null and (seam.layers & WaterOwner.REFRACTION_PASS_LAYER)!=0,"coarse fine boundary belongs to underwater pass")
 projection._publish_overview(Vector2i.ZERO,{})
 check((ground.layers & WaterOwner.REFRACTION_PASS_LAYER)!=0,"coarse floor restored after fine release")
 var capture=Camera3D.new();capture.cull_mask=WaterOwner.REFRACTION_PASS_LAYER;capture.projection=Camera3D.PROJECTION_ORTHOGONAL;capture.size=128;capture.far=1000
 root.add_child(capture);capture.position=Vector3(64,160,32);capture.rotation_degrees=Vector3(-90,0,0);capture.make_current()
 overview.get_node("Water").hide()
 var material=StandardMaterial3D.new();material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;material.albedo_color=Color(0.2,0.8,0.35)
 ground.material_override=material
 for i in 8:await process_frame
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  var triangles=root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
  records.append({"floor_pass_triangles":triangles})
  check(triangles>0,"native underwater pass draws the published coarse floor")
 projection.free();capture.free()
 print("TERRAIN_UNDERWATER_COVERAGE ",JSON.stringify({"pass":errors.is_empty(),"errors":errors,"render":records}))
 quit(0 if errors.is_empty() else 1)
