@tool
extends RefCounted
## Optional Terrain3D 1.1 provider: no GDExtension dependency in Ember.
## Only renderer RIDs change. Height/hole/morph vertex code remains upstream.
const Colours=preload("res://scripts/ember_diagnostic_lod_mesh.gd")
const DebugShader=preload("res://shaders/ember_diagnostic_lod.gdshader")
var subject:WeakRef
var terrain_material:Resource
var shader:Shader
var original_shader:RID
var surfaces:Dictionary={}
var state:Dictionary={}
var previous=""
var restored=false
var painting=false
static func supports(node:Node)->bool:return node.is_class("Terrain3D")
func start(node:Node)->void:
 subject=weakref(node)
 terrain_material=node.get("material")
 if terrain_material==null:state={"reason":"WAITING_TERRAIN3D_MATERIAL"};return
 if not terrain_material.has_method("get_shader_rid"):
  state={"reason":"UNSUPPORTED_TERRAIN3D_MATERIAL"};return
 original_shader=terrain_material.get_shader_rid()
 if not original_shader.is_valid():state={"reason":"WAITING_TERRAIN3D_SHADER"};return
 var code=RenderingServer.shader_get_code(original_shader)
 if code.is_empty():state={"reason":"WAITING_TERRAIN3D_SHADER"};return
 if not code.contains("void vertex()") or not code.contains("_vertex_spacing"):
  state={"reason":"UNSUPPORTED_TERRAIN3D_VERTEX_CONTRACT"};return
 var palette="vec3 diagnostic_tier_colour(int tier){\n"
 for i in Colours.PALETTE.size():
  var c:Color=Colours.PALETTE[i].srgb_to_linear()
  palette+="if(tier==%d)return vec3(%.8f,%.8f,%.8f);\n"%[i,c.r,c.g,c.b]
 palette+="return vec3(0.2); }\n"
 var head="uniform int ember_diagnostic_mode=3;\nvarying flat float ember_diagnostic_tier;\n"+palette
 var vertex_pattern=RegEx.new();vertex_pattern.compile("void\\s+vertex\\s*\\(\\s*\\)\\s*\\{")
 var hook=vertex_pattern.search(code)
 if hook==null:state={"reason":"UNSUPPORTED_TERRAIN3D_VERTEX_CONTRACT"};return
 code=code.left(hook.get_start())+head+"void vertex(){\n ember_diagnostic_tier=round(log2(max(length(MODEL_MATRIX[0].xyz)*_subdiv/_vertex_spacing,0.0001)));\n"+code.substr(hook.get_end())
 var begin=code.find("void fragment()")
 var opening=code.find("{",begin);var depth=1;var finish=opening+1
 while finish<code.length() and depth>0:
  if code[finish]=="{":depth+=1
  elif code[finish]=="}":depth-=1
  finish+=1
 if begin<0 or depth!=0:state={"reason":"UNSUPPORTED_TERRAIN3D_FRAGMENT_CONTRACT"};return
 var body="void fragment(){ALBEDO=ember_diagnostic_mode==3?diagnostic_tier_colour(int(ember_diagnostic_tier)):vec3(0.3); ROUGHNESS=1.;}"
 code=code.left(begin)+body+code.substr(finish)
 var render_line=code.substr(code.find("render_mode ")).get_slice(";",0)
 if not render_line.contains("unshaded"):code=code.replace("render_mode ","render_mode unshaded, ")
 shader=Shader.new();shader.code=code
func observe()->Dictionary:
 var node=subject.get_ref() if subject!=null else null
 if node==null or not node.is_inside_tree():return {"reason":"released"}
 if painting:close()
 var data=node.get("data")
 var assets=node.get("assets")
 var instances:=0
 if assets!=null:
  for asset in assets.get_mesh_list():
   if asset!=null:instances+=asset.get_instance_count()
 var regions:Array=[]
 if data!=null:
  for region:Vector2i in data.get_region_locations():regions.append([region.x,region.y])
 return {"id":str(node.get_path()),"backend":"Terrain3D","ready_regions":(regions.size() as Variant) if data!=null else null,
  "region_coordinates":regions,"foliage_instances":instances,"rendered_index_lod":null,"reason":"NATIVE_STORAGE_STATE","confidence":"backend-state"}

func poll(mode:int,index_lods_enabled:bool=true)->Dictionary:
 var node=subject.get_ref() if subject!=null else null
 if node==null or not node.is_inside_tree():return {"reason":"released"}
 if restored:restored=false;start(node)
 if shader==null and str(state.get("reason","")).begins_with("WAITING_"):start(node)
 if shader==null:return state
 if node.get("material")!=terrain_material:
  close();restored=false;start(node)
  if shader==null:return state
 painting=true
 RenderingServer.material_set_shader(terrain_material.get_material_rid(),shader.get_rid())
 RenderingServer.material_set_param(terrain_material.get_material_rid(),"ember_diagnostic_mode",mode)
 var foliage_unknown=0;var index_unknown=0;var assets=node.get("assets");var instances=0
 if assets!=null:
  for asset in assets.get_mesh_list():
   if asset==null:continue
   instances+=asset.get_instance_count()
   if asset.material_override!=null:
    foliage_unknown+=1;continue # Native per-instance override masks surface materials.
   for lod in asset.get_lod_count():
    var mesh=asset.get_mesh(lod)
    if mesh==null:continue
    var has_inner_lods=false
    if mesh is ArrayMesh:
     for packed:Dictionary in mesh.get("_surfaces"):
      if not packed.get("lods",[]).is_empty():has_inner_lods=true
    if has_inner_lods and index_lods_enabled:index_unknown+=1
    for surface in mesh.get_surface_count():
     var key=str(mesh.get_instance_id())+":"+str(surface)
     if not surfaces.has(key):
      var material=ShaderMaterial.new();material.shader=DebugShader
      material.set_shader_parameter("solid_colour",true)
      material.set_shader_parameter("diagnostic_colour",Colours.PALETTE[mini(lod,Colours.PALETTE.size()-1)])
      surfaces[key]={"mesh":weakref(mesh),"surface":surface,"original":mesh.surface_get_material(surface),"diagnostic":material,"tier":lod}
     var row:Dictionary=surfaces[key]
     var source=mesh.surface_get_material(surface)
     if source is ShaderMaterial:
      for name in ["world_detail_fade_enabled","world_detail_anchor","world_detail_fade_range"]:
       var value=source.get_shader_parameter(name)
       if value!=null:row.diagnostic.set_shader_parameter(name,value)
     row.diagnostic.set_shader_parameter("diagnostic_colour",Colours.PALETTE[mini(lod,Colours.PALETTE.size()-1)] if mode==3 and not (has_inner_lods and index_lods_enabled) else Color("7b8794"))
     RenderingServer.mesh_surface_set_material(mesh.get_rid(),surface,row.diagnostic.get_rid())
 state={"backend":"Terrain3D","version":str(node.get("version")),"ready_regions":node.data.get_region_locations().size(),"clipmap_lods":node.mesh_lods,"mesh_size":node.mesh_size,"vertex_spacing":node.vertex_spacing,"foliage_instances":instances,"foliage_diagnostic_surfaces":surfaces.size(),"foliage_override_unknown_assets":foliage_unknown,"foliage_inner_lod_unknown_meshes":index_unknown,"queue_rank":null,"rendered_index_lod":null,"foliage_inner_index_lod":null,"confidence":"native-clipmap-scale-and-foliage-representation","reason":""}
 return state
func close()->void:
 if restored:return
 restored=true
 if painting and is_instance_valid(terrain_material) and original_shader.is_valid():RenderingServer.material_set_shader(terrain_material.get_material_rid(),original_shader)
 for row:Dictionary in surfaces.values():
  var mesh=row.mesh.get_ref()
  if mesh!=null:
   var material=mesh.surface_get_material(row.surface)
   RenderingServer.mesh_surface_set_material(mesh.get_rid(),row.surface,material.get_rid() if material!=null else RID())
 painting=false;surfaces.clear();shader=null;terrain_material=null
