shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

#include "res://world_look/plant_motion.gdshaderinc"

varying float stem_height;
varying flat float gust_light;

void vertex() {
	vec2 root = MODEL_MATRIX[3].xz;
	float wave = sin(dot(root, vec2(0.52, 0.25)) - TIME * 1.35);
	float gust = 0.5 + 0.5 * sin(dot(root, vec2(0.25, 0.17)) - TIME * 0.73 + 0.8 * wave);
	stem_height = clamp(VERTEX.y / 1.15, 0.0, 1.0);
	vec2 direction = vec2(0.92, 0.39);
	vec2 local_direction = vec2(dot(normalize(MODEL_MATRIX[0].xyz).xz, direction),
		dot(normalize(MODEL_MATRIX[2].xyz).xz, direction));
	VERTEX.xz += local_direction * (0.025 + 0.15 * gust * gust + 0.04 * wave) * stem_height * stem_height;
	VERTEX = ember_plant_bend(VERTEX, MODEL_MATRIX, stem_height);
	gust_light = mix(0.92, 1.065, smoothstep(0.28, 0.9, gust));
}

void fragment() {
	vec3 pigment = pow(COLOR.rgb, vec3(1.8));
	float tip = smoothstep(0.22, 0.90, stem_height);
	ALBEDO = pigment * mix(0.76, 1.10, tip) * gust_light;
	ROUGHNESS = 1.0;
	// Wider clusters keep a soft crown facing the light while the stems sit in shade.
	NORMAL = normalize(mix(NORMAL, mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0), 0.29));
}
