shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;

#include "res://world_look/plant_motion.gdshaderinc"

uniform vec4 plant_tint : source_color = vec4(1.0);
uniform bool leaf_palette = false;
uniform bool use_vertex_color = true;
uniform bool vertex_color_srgb = true;
uniform float plant_height : hint_range(0.05, 3.0, 0.01) = 0.42;
uniform float plant_roughness : hint_range(0.0, 1.0) = 1.0;
uniform vec3 plant_backlight : source_color = vec3(0.0);

void vertex() {
	VERTEX = ember_plant_bend(VERTEX, MODEL_MATRIX, clamp(VERTEX.y / plant_height, 0.0, 1.0));
}

void fragment() {
	vec3 pigment = use_vertex_color ? COLOR.rgb : vec3(1.0);
	if (vertex_color_srgb && !OUTPUT_IS_SRGB) {
		vec3 linear = pigment / 12.92;
		vec3 curved = pow((pigment + 0.055) / 1.055, vec3(2.4));
		pigment = mix(curved, linear, lessThanEqual(pigment, vec3(0.04045)));
	}
	if (leaf_palette) {
		// Keep the hand-painted value pattern while the material supplies the hue.
		float value = clamp(dot(pigment, vec3(0.2126, 0.7152, 0.0722)) / 0.18, 0.30, 1.95);
		pigment = vec3(value);
	}
	ALBEDO = plant_tint.rgb * pigment;
	ROUGHNESS = plant_roughness;
	BACKLIGHT = plant_backlight;
}
