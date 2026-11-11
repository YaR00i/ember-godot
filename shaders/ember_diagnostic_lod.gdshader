shader_type spatial;
render_mode unshaded, cull_disabled;
uniform bool world_detail_fade_enabled=false;
uniform vec3 world_detail_anchor=vec3(0.0);
uniform vec2 world_detail_fade_range=vec2(256.0,384.0);
uniform bool solid_colour=false;
uniform bool diagnostic_shape_shading=false;
uniform vec4 diagnostic_colour:source_color=vec4(0.48,0.53,0.58,1.0);
uniform bool diagnostic_zones=false;
uniform vec3 diagnostic_anchor=vec3(0.0);
uniform vec4 diagnostic_radii=vec4(0.0);
varying vec3 diagnostic_world;
void vertex(){
	if(world_detail_fade_enabled){
		vec3 root=(MODEL_MATRIX*vec4(0.0,0.0,0.0,1.0)).xyz;
		VERTEX*=1.0-smoothstep(world_detail_fade_range.x,world_detail_fade_range.y,distance(root.xz,world_detail_anchor.xz));
	}
	diagnostic_world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment(){
	ALBEDO=solid_colour?diagnostic_colour.rgb:COLOR.rgb;
	if(diagnostic_shape_shading)ALBEDO*=0.55+0.45*max(0.0,dot(normalize(NORMAL),normalize(vec3(0.4,0.7,0.6))));
	if(diagnostic_zones){
		float d=distance(diagnostic_world.xz,diagnostic_anchor.xz);
		float width=max(fwidth(d)*1.5,0.08);
		if(abs(d-diagnostic_radii.x)<width)ALBEDO=vec3(1.0);
		else if(abs(d-diagnostic_radii.y)<width)ALBEDO=vec3(0.15,0.7,0.95);
		else if(abs(d-diagnostic_radii.z)<width)ALBEDO=vec3(0.15,0.25,0.8);
		else if(abs(d-diagnostic_radii.w)<width)ALBEDO=vec3(0.7);
	}
}
