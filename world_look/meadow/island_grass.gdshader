shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://world_look/plant_motion.gdshaderinc"
#include "res://world_look/ember_nature_wind.gdshaderinc"

#ifdef EMBER_GRASS_CARD_COMPARISON
uniform sampler2D ember_grass_card : filter_linear_mipmap, repeat_disable;
#endif

uniform vec4 grass_tint : source_color = vec4(0.3898, 0.5515, 0.251, 1.0);
uniform float tuft_width : hint_range(0.25, 2.0, 0.01) = 1.0;
uniform vec2 tuft_spread = vec2(1.2, 1.75);
uniform float tuft_height = 0.27;
uniform int grass_style : hint_enum("Текущий вид", "Ровный цвет", "Мягкий объём") = 0;
uniform float grass_detail : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float grass_sun_sheen : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform bool _terrain_colors_bound = false;
uniform highp sampler2DArray _terrain_colors : source_color, filter_linear, repeat_disable;
uniform int _terrain_region_map[1024];
uniform float _terrain_region_size = 256.0;
uniform float _terrain_vertex_spacing = 1.0;

varying flat vec3 root_view;
varying flat vec3 root_tint;
varying vec3 tuft_normal_view;
varying float blade_height;
varying flat float wind_sweep;
varying vec3 sheen_normal_view;
varying float blade_grain;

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
	float wave = sin(dot(root, vec2(0.52, 0.25)) - TIME * 1.35);
	float gust = 0.5 + 0.5 * sin(dot(root, vec2(0.25, 0.17)) - TIME * 0.73 + 0.8 * wave);
	wind_sweep = mix(0.975, 1.052, smoothstep(0.34, 0.91, gust));
	float tip = clamp(VERTEX.y / tuft_height, 0.0, 1.0);
	blade_height = tip;
	if (grass_style == 2) {
		// Tilt the light normal away from the tuft's center, as on a foliage crown.
		vec2 from_center = (mat3(MODEL_MATRIX) * vec3(VERTEX.x, 0.0, VERTEX.z)).xz;
		vec3 tuft_normal = normalize(vec3(from_center.x * 1.25, 1.0, from_center.y * 1.25));
		tuft_normal_view = mat3(VIEW_MATRIX) * tuft_normal;
	}
	float bend = 0.016 + 0.107 * gust * gust + 0.024 * wave;
	if (grass_detail > 0.0) {
		blade_grain = dot(VERTEX.xz, vec2(0.83, 0.56)) * 205.0 + tip * 2.0;
	}
	if (grass_sun_sheen > 0.0) {
		// Follow the wind deformation so each blade catches the sun at a different time.
		vec3 blade_normal = NORMAL;
		blade_normal.xz /= tuft_width * width;
		blade_normal.y -= dot(blade_normal.xz, local_wind) * (2.0 * bend * tip / tuft_height);
		sheen_normal_view = MODELVIEW_NORMAL_MATRIX * blade_normal;
	}
	if (!ember_nature_preview) VERTEX.xz += local_wind * bend * tip * tip;
	if (ember_nature_preview) {
		float time = ember_nature_phase(TIME);
		vec2 breeze = ember_nature_breeze(root, time);
		vec2 local_breeze = vec2(dot(normalize(MODEL_MATRIX[0].xyz).xz, breeze),
			dot(normalize(MODEL_MATRIX[2].xyz).xz, breeze));
		float seed = fract(sin(dot(root, vec2(12.137, 21.319))) * 43758.55);
		float flutter = sin(time * 4.1 + seed * TAU + tip * 1.4) * 0.012;
		VERTEX.xz += (local_breeze * (0.10 + 0.045 * seed) + vec2(-local_breeze.y, local_breeze.x) * flutter) * tip * tip;
		VERTEX.y *= mix(0.92, 1.08, seed);
		wind_sweep = mix(0.99, 1.03, ember_nature_gust(root, time));
	}
	VERTEX = ember_plant_bend(VERTEX, MODEL_MATRIX, tip);
	// Both mesh LODs sample shadows at canopy height instead of inside the ground.
	float canopy_height = tuft_height * length(MODEL_MATRIX[1].xyz) * 0.65;
	root_view = MODELVIEW_MATRIX[3].xyz + mat3(VIEW_MATRIX) * vec3(0.0, canopy_height, 0.0);
	root_tint = sample_root_tint(root, COLOR.rgb);
}

void fragment() {
	#ifdef EMBER_GRASS_CARD_COMPARISON
	ALPHA = texture(ember_grass_card, vec2(UV.x, 1.0 - UV.y)).r;
	ALPHA_SCISSOR_THRESHOLD = 0.47;
	#endif
	vec3 pigment = root_tint;
	NORMAL = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	if (grass_style == 1) {
		pigment = vec3(0.92);
	} else if (grass_style == 2) {
		NORMAL = normalize(mix(NORMAL, tuft_normal_view, 0.55));
	}
	if (ember_nature_preview) {
		NORMAL = normalize(mix(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0), NORMAL, 0.56));
	}
	float lift = smoothstep(0.08, 0.92, blade_height);
	vec3 depth = mix(vec3(0.82, 0.87, 0.85), vec3(1.06, 1.08, 1.025), lift);
	ALBEDO = grass_tint.rgb * pigment * depth * (1.19 * wind_sweep);
	if (grass_detail > 0.0) {
		float grain_fade = 1.0 - smoothstep(0.32, 1.45, fwidth(blade_grain));
		float line = (0.5 + 0.5 * sin(blade_grain));
		ALBEDO *= 1.0 + grass_detail * grain_fade * (line * line - 0.25);
		ALBEDO *= mix(vec3(0.91, 0.96, 0.90), vec3(1.12, 1.055, 0.97), lift);
	}
	ROUGHNESS = 1.0;
	LIGHT_VERTEX = root_view;
}

#define EMBER_VEGETATION_CUSTOM_LIGHT
#include "res://world_look/grass_lighting.gdshaderinc"

void light() {
	float diffuse = ember_vegetation_diffuse(dot(NORMAL, LIGHT), ATTENUATION);
	vec3 light_amount = vec3(diffuse);
	if (grass_sun_sheen > 0.0 && LIGHT_IS_DIRECTIONAL) {
		vec3 blade = normalize(sheen_normal_view);
		vec3 halfway = normalize(LIGHT + VIEW);
		vec3 up = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
		// Two faces of the same blade share a soft, tilted reflection lobe.
		float flank = abs(dot(blade, halfway));
		float crown = max(dot(up, halfway), 0.0);
		float reflection = pow(clamp(0.62 * flank + 0.55 * crown, 0.0, 1.0), 9.0);
		float upper_blade = smoothstep(0.24, 0.90, blade_height);
		float shimmer = reflection * upper_blade * grass_sun_sheen * ATTENUATION;
		light_amount += vec3(1.0, 0.94, 0.49) * shimmer;
		SPECULAR_LIGHT += LIGHT_COLOR * (vec3(1.0, 0.94, 0.68) * shimmer * 0.045);
	}
	DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, LIGHT_COLOR * light_amount / PI);
}
