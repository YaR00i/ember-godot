shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;

#include "res://world_look/plant_motion.gdshaderinc"
#include "res://world_look/meadow/meadow_breeze.gdshaderinc"

uniform float meadow_breeze_strength : hint_range(0.0, 0.6) = 0.0;

uniform vec4 plant_tint : source_color = vec4(1.0);
uniform bool leaf_palette = false;
uniform bool use_vertex_color = true;
uniform bool vertex_color_srgb = true;
uniform float plant_height : hint_range(0.05, 3.0, 0.01) = 0.42;
uniform float plant_roughness : hint_range(0.0, 1.0) = 1.0;
uniform vec3 plant_backlight : source_color = vec3(0.0);

varying vec3 leaf_position;

void vertex() {
	leaf_position = VERTEX;
	float tip = clamp(VERTEX.y / plant_height, 0.0, 1.0);
	if (meadow_breeze_strength > 0.0) {
		VERTEX.xz += meadow_local_breeze(MODEL_MATRIX, tip) * meadow_breeze_strength;
	}
	VERTEX = ember_plant_bend(VERTEX, MODEL_MATRIX, tip);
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
		float value = clamp(dot(pigment, vec3(0.2126, 0.7152, 0.0722)) / 0.18, 0.36, 1.72);
		pigment = vec3(value);
		float grain = dot(leaf_position.xz, vec2(116.0, 83.0)) + 0.8 * sin(leaf_position.z * 68.0);
		float pigment_fade = 1.0 - smoothstep(0.35, 1.35, fwidth(grain));
		pigment *= 1.0 + 0.09 * sin(grain) * pigment_fade;
	}
	ALBEDO = plant_tint.rgb * pigment;
	SPECULAR = leaf_palette ? 0.04 : 0.16;
	ROUGHNESS = plant_roughness;
	BACKLIGHT = plant_backlight;
}
