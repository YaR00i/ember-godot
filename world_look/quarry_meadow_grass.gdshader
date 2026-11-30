shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://world_look/plant_motion.gdshaderinc"

uniform vec4 grass_tint : source_color = vec4(0.3898, 0.5515, 0.251, 1.0);
uniform float tuft_width : hint_range(0.25, 2.0, 0.01) = 1.0;
uniform vec2 tuft_spread = vec2(1.2, 1.75);
uniform float tuft_height = 0.27;
uniform int grass_style : hint_enum("Текущий вид", "Ровный цвет", "Мягкий объём") = 0;
uniform bool _terrain_colors_bound = false;
uniform highp sampler2DArray _terrain_colors : source_color, filter_linear, repeat_disable;
uniform int _terrain_region_map[1024];
uniform float _terrain_region_size = 256.0;
uniform float _terrain_vertex_spacing = 1.0;

varying flat vec3 root_view;
varying flat vec3 root_tint;
varying vec3 tuft_normal_view;
varying float blade_height;

vec3 sample_root_tint(vec2 root, vec3 fallback) {
	if (!_terrain_colors_bound) {
		return fallback;
	}
	// Match the Terrain3D color-map UV, including the half-texel offset.
	vec2 region_uv = (root / _terrain_vertex_spacing + vec2(0.5)) / _terrain_region_size;
	ivec2 region = ivec2(floor(region_uv)) + ivec2(16);
	if (any(lessThan(region, ivec2(0))) || any(greaterThanEqual(region, ivec2(32)))) {
		return fallback;
	}
	int layer = _terrain_region_map[region.y * 32 + region.x] - 1;
	if (layer < 0) {
		return fallback;
	}
	return textureLod(_terrain_colors, vec3(fract(region_uv), float(layer)), 0.0).rgb;
}

void vertex() {
	vec2 root = MODEL_MATRIX[3].xz;
	float patch = sin(root.x * 0.44 + root.y * 0.27) * cos(root.y * 0.43);
	float width = mix(tuft_spread.x, tuft_spread.y, smoothstep(-0.45, 0.65, patch));
	VERTEX.xz *= tuft_width * width;

	vec2 wind_direction = vec2(0.92, 0.39);
	vec2 local_wind = vec2(
		dot(normalize(MODEL_MATRIX[0].xyz).xz, wind_direction),
		dot(normalize(MODEL_MATRIX[2].xyz).xz, wind_direction)
	);
	float wave = sin(dot(root, vec2(0.34, 0.21)) - TIME * 1.65);
	float tip = clamp(VERTEX.y / tuft_height, 0.0, 1.0);
	blade_height = tip;
	if (grass_style == 2) {
		// Tilt the light normal away from the tuft's center, as on a foliage crown.
		vec2 from_center = (mat3(MODEL_MATRIX) * vec3(VERTEX.x, 0.0, VERTEX.z)).xz;
		vec3 tuft_normal = normalize(vec3(from_center.x * 1.25, 1.0, from_center.y * 1.25));
		tuft_normal_view = mat3(VIEW_MATRIX) * tuft_normal;
	}
	VERTEX.xz += local_wind * (0.022 + 0.038 * wave) * tip * tip;
	VERTEX = ember_plant_bend(VERTEX, MODEL_MATRIX, tip);
	root_view = MODELVIEW_MATRIX[3].xyz;
	root_tint = sample_root_tint(root, COLOR.rgb);
}

void fragment() {
	vec3 pigment = root_tint;
	NORMAL = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	if (grass_style == 1) {
		pigment = vec3(0.92);
	} else if (grass_style == 2) {
		float lift = smoothstep(0.0, 1.0, blade_height);
		pigment *= mix(vec3(0.81, 0.87, 0.85), vec3(1.10, 1.12, 1.02), lift);
		NORMAL = normalize(tuft_normal_view);
	}
	ALBEDO = grass_tint.rgb * pigment * 1.19;
	ROUGHNESS = 1.0;
	LIGHT_VERTEX = root_view;
}

#include "res://world_look/grass_lighting.gdshaderinc"
