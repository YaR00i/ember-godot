shader_type spatial;
render_mode cull_disabled, specular_disabled;

#define EMBER_VEGETATION_CUSTOM_LIGHT
#include "res://world_look/grass_lighting.gdshaderinc"

uniform sampler2D leaf_mask : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 leaf_tint : source_color = vec4(0.3718, 0.5875, 0.1561, 1.0);
uniform vec3 shadow_tint : source_color = vec3(0.56, 0.72, 0.58);
uniform float shadow_fill : hint_range(0.0, 0.5) = 0.16;
uniform float alpha_cutoff : hint_range(0.1, 0.9) = 0.4;
varying vec3 crown_normal;
varying vec3 crown_colour;

void vertex() {
	crown_normal = MODELVIEW_NORMAL_MATRIX * CUSTOM1.xyz;
	crown_colour = COLOR.rgb;
}

void fragment() {
	ALPHA = texture(leaf_mask, UV).a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	ALBEDO = leaf_tint.rgb * crown_colour;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize(crown_normal);
}

void light() {
	float diffuse = ember_vegetation_diffuse(dot(NORMAL, LIGHT), ATTENUATION);
	vec3 shade = mix(shadow_tint * shadow_fill, vec3(1.0), diffuse);
	DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, LIGHT_COLOR * shade / PI);
}

