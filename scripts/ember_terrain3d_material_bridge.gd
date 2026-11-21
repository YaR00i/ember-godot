@tool
extends RefCounted
## Keeps Terrain3D's displacement/holes/morph/normals and Ember's existing
## surface artwork/lighting functions. Palette intent is sampled independently
## of clipmap topology; native indices never become material IDs.
const Materials=preload("res://scripts/ember_voxel_surface_materials.gd")
const Smooth=preload("res://scripts/prototypes/ember_terrain_smooth_surface.gd")
const MINIMUM="res://addons/terrain_3d/extras/shaders/minimum.gdshader"
const MAX_SLOTS:=32
const BATTLE_GRID="res://shaders/ember_combat_surface_grid.gdshader"
const EDITOR_GRID="res://shaders/ember_terrain_hover_grid.gdshader"

static func mesh_shader(base:Shader)->Shader:
	# Existing mesh/anomaly vertex path, native material intent. Derived geometry
	# never becomes a second editable height source.
	var native:=FileAccess.get_file_as_string(MINIMUM)
	var original:Shader=base.get_meta("ember_feature_base",base)
	var body:=Materials._expand_terrain_feature_code(original.code)
	var prefix:=native.left(native.find("void vertex()"))
	var pattern:=RegEx.new();pattern.compile("render_mode[^;]*;")
	prefix=pattern.sub(prefix,"render_mode blend_mix,depth_draw_opaque,cull_back,diffuse_burley,specular_schlick_ggx;",false)
	pattern.compile("varying[^;]*;");prefix=pattern.sub(prefix,"",true)
	prefix=prefix.replace("//uniform highp sampler2DArray _color_maps","uniform highp sampler2DArray _color_maps")
	var lines:=PackedStringArray()
	for line in body.split("\n"):
		if line.strip_edges().begins_with("shader_type ") or line.strip_edges().begins_with("render_mode "):continue
		lines.append(line)
	body="\n".join(lines)
	pattern.compile("ivec3 painted_slots\\s*=[^;]*;")
	body=pattern.sub(body,"ivec3 painted_slots; vec3 painted_blend; ember_native_palette((ember_world_to_source*vec4(terrain_world_position,1.0)).xz,painted_slots,painted_blend);",false)
	pattern.compile("vec3 painted_blend\\s*=[^;]*;");body=pattern.sub(body,"",false)
	var fragment:=body.find("void fragment()");var light:=body.find("void light()",fragment)
	# The shared pigment baseline also reads smooth_slots directly. Voxel
	# triangles encode their palette differently; all fragment paths must use
	# the native control palette, not those disposable mesh attributes.
	var paint_fragment:=body.substr(fragment,light-fragment).replace("smooth_slots","vec3(painted_slots)")
	paint_fragment=paint_fragment.replace("EMBER_PALETTE_INDEX","float(painted_slots.x)")
	body=body.left(fragment)+paint_fragment+body.substr(light)
	light=body.find("void light()",fragment)
	var end:=body.rfind("}",light)
	body=body.left(end)+SURFACE_PAINT.replace("v_vertex","terrain_world_position")+body.substr(end)
	var shader:=Shader.new();shader.code=prefix+PALETTE_CODE+body
	return shader

static func overlay_shader(source:Shader)->Shader:
	# Godot's next_pass reuses the actual native clipmap geometry. Keep upstream
	# displacement/morph/hole logic, then run the existing overlay artwork.
	if source==null or source.resource_path not in [BATTLE_GRID,EDITOR_GRID]:return null
	var native:=FileAccess.get_file_as_string(MINIMUM)
	var start:=native.find("void vertex()");var fragment:=native.find("void fragment()")
	var prefix:=native.left(start)
	var modes:=RegEx.new();modes.compile("render_mode[^;]*;")
	prefix=modes.sub(prefix,"render_mode unshaded, depth_draw_never, cull_back, blend_mix, skip_vertex_transform;",false)
	var vertex:=native.substr(start,fragment-start)
	var assignments:="arena_xz=(world_to_arena*vec4(v_vertex,1.0)).xz;"
	if source.resource_path==EDITOR_GRID:
		assignments="terrain_position=(ember_overlay_world_to_source*vec4(v_vertex,1.0)).xyz;terrain_xz=terrain_position.xz;"
	var end:=vertex.rfind("}");vertex=vertex.left(end)+assignments+vertex.substr(end)
	var declarations:=_without_function(_without_function(source.code,"vertex"),"fragment")
	var lines:=PackedStringArray()
	for line in declarations.split("\n"):
		if line.begins_with("shader_type ") or line.begins_with("render_mode ") or line.strip_edges()=="varying vec3 terrain_normal;":continue
		lines.append(line)
	var body:=source.code.substr(source.code.find("void fragment()"))
	body=body.substr(body.find("{")+1);body=body.left(body.rfind("}"))
	var native_fragment:=native.substr(fragment)
	native_fragment=native_fragment.left(native_fragment.find("// Apply PBR"))
	# Combat artwork is unshaded and needs no terrain-normal texture lookups.
	# Its own first statements clip to the arena before sampling cell colours.
	var normal_code:=""
	if source.resource_path==BATTLE_GRID:native_fragment="void fragment() {\n"
	else:normal_code="vec3 terrain_normal=normalize(transpose(inverse(mat3(ember_overlay_world_to_source)))*w_normal);\n"
	var opening:=native_fragment.find("{")+1
	native_fragment=native_fragment.left(opening)+"\nif(CAMERA_VISIBLE_LAYERS==_mouse_layer || CAMERA_VISIBLE_LAYERS==(1u<<18u)){discard;}\n"+native_fragment.substr(opening)
	var shader:=Shader.new()
	shader.code=prefix+"\nuniform mat4 ember_overlay_world_to_source;\n"+"\n".join(lines)+vertex+native_fragment+normal_code+body+"\n}"
	return shader

static func _without_function(code:String,name:String)->String:
	var start:=code.find("void "+name+"(")
	if start<0:return code
	var cursor:=code.find("{",start);var depth:=1;cursor+=1
	while cursor<code.length() and depth>0:
		if code[cursor]=="{":depth+=1
		elif code[cursor]=="}":depth-=1
		cursor+=1
	return code.left(start)+code.substr(cursor)

static func shader_for(base:Shader)->Shader:
	var native:=FileAccess.get_file_as_string(MINIMUM)
	var body:=Materials._expand_terrain_feature_code(base.code)
	if native.is_empty() or body.is_empty():return null
	body=_without_function(body,"vertex")
	var lines:=PackedStringArray()
	for line in body.split("\n"):
		if line.strip_edges().begins_with("shader_type ") or line.strip_edges().begins_with("render_mode "):continue
		lines.append(line)
	body="\n".join(lines)
	body=body.replace("varying vec3 terrain_world_position;","").replace("terrain_world_position","v_vertex")
	body=body.replace("varying vec3 terrain_position;","").replace("terrain_position","((ember_world_to_source*vec4(v_vertex,1.0)).xyz)")
	body=body.replace("varying float palette_slot;","").replace("varying flat vec3 smooth_slots;","")
	var palette_name:=RegEx.new();palette_name.compile("\\bpalette_slot\\b")
	body=palette_name.sub(body,"0.0",true)
	var slots_pattern:=RegEx.new();slots_pattern.compile("ivec3 painted_slots\\s*=[^;]*;")
	var weights_pattern:=RegEx.new();weights_pattern.compile("vec3 painted_blend\\s*=[^;]*;")
	if slots_pattern.search(body)==null or weights_pattern.search(body)==null:return null
	body=slots_pattern.sub(body,"ivec3 painted_slots; vec3 painted_blend; ember_native_palette((ember_world_to_source*vec4(v_vertex,1.0)).xz,painted_slots,painted_blend);",false)
	body=weights_pattern.sub(body,"",false)
	var source_start:=body.find("void fragment()")
	var light_start:=body.find("void light()",source_start)
	if source_start<0 or light_start<0:return null
	var fragment_chunk:=body.substr(source_start,light_start-source_start)
	var source_open:=fragment_chunk.find("{")
	var source_fragment:=fragment_chunk.substr(source_open+1,fragment_chunk.rfind("}")-source_open-1)
	source_fragment=source_fragment.replace("smooth_slots","vec3(painted_slots)")
	# Preprocessor branches can have mutually exclusive braces. Entry-point
	# boundaries are stable; counting both branches would swallow light().
	body=body.left(source_start)+body.substr(light_start)
	var vertex_start:=native.find("void vertex()")
	var fragment_start:=native.find("void fragment()")
	var prefix:=native.left(vertex_start)
	# Terrain3D owns this array and updates it for paint, Undo and region reload.
	prefix=prefix.replace("//uniform highp sampler2DArray _color_maps", "uniform highp sampler2DArray _color_maps")
	var vertex:=native.substr(vertex_start,fragment_start-vertex_start)
	var end:=vertex.rfind("}")
	vertex=vertex.left(end)+"\n\n#if !defined(EMBER_TERRAIN_BANK_DEPTH) && !defined(EMBER_GRASS_COVER)\nsolid_form_local=vec3(0.);solid_edge_dist=vec3(0.);\n#endif\n"+vertex.substr(end)
	var fragment:=native.substr(fragment_start)
	fragment=fragment.replace("void fragment() {","void fragment() {\nif(ember_native_suppressed && CAMERA_VISIBLE_LAYERS!=_mouse_layer){discard;}\n")
	fragment=fragment.left(fragment.find("// Apply PBR"))+"terrain_world_normal=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);terrain_normal=normalize(transpose(inverse(mat3(ember_world_to_source)))*terrain_world_normal);{\n"+source_fragment+"\n}\n"+SURFACE_PAINT+"\n}"
	# Native debug injection also expects both recovered UV declarations.
	fragment=fragment.replace("//vec2 uv2 = UV2;","vec2 uv2 = UV2;")
	var shader:=Shader.new()
	shader.code=prefix+PALETTE_CODE+body+vertex+fragment
	return shader

const PALETTE_CODE="""
uniform mat4 ember_world_to_source;
uniform mat4 ember_source_to_world;
uniform bool ember_native_controls=false;
uniform bool ember_native_suppressed=false;
uniform vec2 ember_source_extent;
uniform int ember_palette_count=1;
uniform int ember_palette_ids[32];
uniform sampler2DArray ember_role_weights : filter_linear, repeat_disable;
vec4 ember_surface_paint(vec2 world){
 // Bilinear across region borders, including negative world coordinates.
 // Missing neighbours stay neutral instead of reading layer -1.
 vec2 grid=world*_vertex_density,origin=floor(grid),f=fract(grid);
 vec4 paint=vec4(0.0);
 for(int z=0;z<2;z++)for(int x=0;x<2;x++){
  ivec3 address=get_index_coord(origin+vec2(float(x),float(z)));
  vec4 value=vec4(1.0,1.0,1.0,0.5);
  if(address.z>=0)value=texelFetch(_color_maps,address,0);
  paint+=value*(x==0?1.0-f.x:f.x)*(z==0?1.0-f.y:f.y);
 }
 return paint;
}
void ember_control_palette(vec2 point,out ivec3 slots,out vec3 weights_out){
 vec2 world=(ember_source_to_world*vec4(point.x,0.0,point.y,1.0)).xz*_vertex_density;
 vec2 origin=floor(world),f=fract(world);float contributions[32];
 for(int i=0;i<32;i++)contributions[i]=0.0;
 for(int z=0;z<2;z++)for(int x=0;x<2;x++){
  ivec3 address=get_index_coord(origin+vec2(float(x),float(z)));if(address.z<0)continue;
  uint control=floatBitsToUint(texelFetch(_control_maps,address,0).r);
  int base=int((control>>27u)&31u),over=int((control>>22u)&31u);
  float blend=float((control>>14u)&255u)/255.0;
  float w=(x==0?1.0-f.x:f.x)*(z==0?1.0-f.y:f.y);
  contributions[base]+=w*(1.0-blend);contributions[over]+=w*blend;
 }
 slots=ivec3(ember_palette_ids[0]);weights_out=vec3(0.0);
 for(int i=0;i<32;i++){
  if(i>=ember_palette_count)break;float w=contributions[i];int id=ember_palette_ids[i];
  if(w>weights_out.x){weights_out=vec3(w,weights_out.xy);slots=ivec3(id,slots.xy);}
  else if(w>weights_out.y){weights_out.yz=vec2(w,weights_out.y);slots.yz=ivec2(id,slots.y);}
  else if(w>weights_out.z){weights_out.z=w;slots.z=id;}
 }
}
void ember_native_palette(vec2 point,out ivec3 slots,out vec3 weights_out){
 if(ember_native_controls){ember_control_palette(point,slots,weights_out);return;}
 vec2 uv=(point+vec2(0.5))/ember_source_extent;
 slots=ivec3(0);weights_out=vec3(-1.0);
 for(int layer=0;layer<8;layer++){
  if(layer*4>=ember_palette_count)break;
  vec4 w=texture(ember_role_weights,vec3(uv,float(layer)));
  for(int c=0;c<4;c++){
   int index=layer*4+c;if(index>=ember_palette_count)break;
   float value=w[c];int id=ember_palette_ids[index];
   if(value>weights_out.x){weights_out=vec3(value,weights_out.xy);slots=ivec3(id,slots.xy);}
   else if(value>weights_out.y){weights_out.yz=vec2(value,weights_out.y);slots.yz=ivec2(id,slots.y);}
   else if(value>weights_out.z){weights_out.z=value;slots.z=id;}
  }
 }
 weights_out=max(weights_out,vec3(0.0));
 if(dot(weights_out,vec3(1.0))<0.00001){slots=ivec3(ember_palette_ids[0]);weights_out=vec3(1.0,0.0,0.0);}
}
"""

const SURFACE_PAINT="""
if(ember_native_controls){
 vec4 paint=ember_surface_paint(v_vertex.xz);
 ALBEDO*=paint.rgb;
 // Native wetness is an additive roughness modifier, not an absolute value.
 // White / alpha .5 is neutral; negative UI percentages make the surface glossy.
 float wetness=1.0-2.0*paint.a;
 ROUGHNESS=clamp(ROUGHNESS-wetness,0.0,1.0);
 SPECULAR=clamp(SPECULAR+wetness,0.0,1.0);
}
"""

static func weights_for(source:EmberTerrainPilotResource,host:Node)->Dictionary:
	var ids:Array[int]=[]
	for key in source.tile_keys(64):
		var part=source.dense_window(Rect2i(key*64,Vector2i(64,64)).intersection(Rect2i(0,0,source.width,source.depth)))
		for slot:int in part.top_materials:
			if slot>0 and not ids.has(slot):ids.append(slot)
	ids.sort()
	if ids.is_empty():return {"error":"Terrain has no painted surface slots."}
	if ids.size()>MAX_SLOTS:return {"error":"Native material bridge supports 32 active palette slots."}
	var images:Array[Image]=[]
	for i in ceili(float(ids.size())/4):images.append(Image.create_empty(source.width,source.depth,false,Image.FORMAT_RGBA8))
	var cache:Dictionary={}
	for z in source.depth:
		if z%32==0:
			cache.clear()
			await host.get_tree().process_frame
		for x in source.width:
			var weights:Dictionary=Smooth.material_weights(source,Vector2i(x,z),cache)
			for layer in images.size():
				var color:=Color(0,0,0,0)
				for c in 4:
					var index:int=layer*4+c
					if index<ids.size():color[c]=float(weights.get(ids[index],0.0))
				images[layer].set_pixel(x,z,color)
	var texture:=Texture2DArray.new()
	if texture.create_from_images(images)!=OK:return {"error":"Cannot build palette weight texture."}
	return {"error":"","texture":texture,"ids":PackedInt32Array(ids)}

static func bind(terrain:Node3D,base:ShaderMaterial,frame:Transform3D,extent:Vector2i,weights:Dictionary)->bool:
	var shader:=shader_for(base.shader)
	if shader==null:return false
	terrain.material.shader_override=shader;terrain.material.shader_override_enabled=true
	for parameter:Dictionary in base.shader.get_shader_uniform_list():
		var name:StringName=parameter.name
		terrain.material.set_shader_param(name,base.get_shader_parameter(name))
	terrain.material.set_shader_param("ember_world_to_source",frame.affine_inverse())
	terrain.material.set_shader_param("ember_source_to_world",frame)
	terrain.material.set_shader_param("ember_source_extent",Vector2(extent))
	terrain.material.set_shader_param("ember_role_weights",weights.texture)
	terrain.material.set_shader_param("ember_palette_count",weights.ids.size())
	var ids:PackedInt32Array=weights.ids.duplicate();ids.resize(MAX_SLOTS)
	terrain.material.set_shader_param("ember_palette_ids",ids)
	return true
