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
uniform int grass_style : hint_enum("РўРµРєСѓС‰РёР№ РІРёРґ", "Р РѕРІРЅС‹Р№ С†РІРµС‚", "РњСЏРіРєРёР№ РѕР±СЉС‘Рј") = 0;
uniform bool _terrain_colors_bound = false;
uniform highp sampler2DArray _terrain_colors : source_color, filter_linear, repeat_disable;
uniform int _terrain_region_map[1024];
uniform float _terrain_region_size = 256.0;
uniform float _terrain_vertex_spacing = 1.0;

uniform float meadow_pigment_variation : hint_range(0.0, 1.0) = 0.0;
varying flat float meadow_pigment;
varying flat vec2 tuft_root_world;
varying flat float sample_paint_in_fragment;
uniform float meadow_blade_detail : hint_range(0.0, 1.0, 0.01) = 0.0;
varying flat float grain_distance_weight;
// Optional distance thinning per tuft, independent of Terrain3D's chunk-level LOD changes.
uniform vec2 meadow_thinning_range = vec2(0.0);
uniform bool meadow_shared_lod_light = false;
uniform vec2 meadow_tuft_transition = vec2(0.0);
// Keep this edge length in sync with the meadow's far-only index buffer.
const float MEADOW_FAR_EDGE = 0.078;

float meadow_pigment_noise(vec2 point) {
	vec2 tile = floor(point);
	vec2 f = fract(point);
	f = f * f * (3.0 - 2.0 * f);
	vec4 dots = vec4(dot(tile, vec2(127.1,311.7))) + vec4(0.0,127.1,311.7,438.8);
	vec4 values = fract(sin(dots) * 43758.54);
	return mix(mix(values.x, values.y, f.x), mix(values.z, values.w, f.x), f.y);
}

varying flat vec3 root_view;
varying flat vec3 root_tint;
varying vec3 tuft_normal_view;
varying float blade_height;
varying flat float wind_sweep;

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

float sample_meadow_pigment(vec2 root) {
	return 0.77 * meadow_pigment_noise(root * 0.46)
		+ 0.23 * meadow_pigment_noise(root * 0.91 + vec2(18.2,29.3));
}

void vertex() {
	vec2 root = MODEL_MATRIX[3].xz;
	float eye_distance = distance(MODEL_MATRIX[3].xyz, INV_VIEW_MATRIX[3].xyz);
	tuft_root_world = root;
	// Distant grass sheds many small triangles before rasterization.
	sample_paint_in_fragment = eye_distance >= 16.0 ? 1.0 : 0.0;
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
	if (meadow_blade_detail > 0.0) {
		grain_distance_weight = 1.0 - smoothstep(4.0, 17.0, eye_distance);
	}
	if (grass_style == 2 && !meadow_shared_lod_light) {
		// Tilt the light normal away from the tuft's center, as on a foliage crown.
		vec2 from_center = (mat3(MODEL_MATRIX) * vec3(VERTEX.x, 0.0, VERTEX.z)).xz;
		vec3 tuft_normal = normalize(vec3(from_center.x * 1.25, 1.0, from_center.y * 1.25));
		tuft_normal_view = mat3(VIEW_MATRIX) * tuft_normal;
	}
	if (!ember_nature_preview) VERTEX.xz += local_wind * (0.016 + 0.107 * gust * gust + 0.024 * wave) * tip * tip;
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
	if (meadow_thinning_range.y > 0.0 || meadow_tuft_transition.y > 0.0) {
		float seed = fract(sin(dot(root, vec2(127.1, 311.7))) * 43758.5453);
		if (meadow_tuft_transition.y > 0.0) {
			float distance_mix = smoothstep(meadow_tuft_transition.x, meadow_tuft_transition.y, eye_distance);
			// Complete both silhouettes before Godot removes the collapsed detail triangles.
			float edge_px = MEADOW_FAR_EDGE * 0.5 * VIEWPORT_SIZE.y
				* abs(PROJECTION_MATRIX[1][1]) / max(eye_distance, 0.01);
			float projected_mix = 1.0 - smoothstep(1.40, 1.95, edge_px);
			float progress = max(distance_mix, projected_mix);
			float tuft_mix = smoothstep(seed * 0.64, seed * 0.64 + 0.36, progress);
			float near_size = 1.0 - smoothstep(0.38, 1.0, tuft_mix);
			float far_size = 1.08 * smoothstep(0.0, 0.62, tuft_mix);
			// Far geometry grows before the near geometry folds into the root.
			VERTEX *= mix(near_size, far_size, UV2.x);
		}
		if (meadow_thinning_range.y > 0.0) {
			float thinning = smoothstep(meadow_thinning_range.x, meadow_thinning_range.y, eye_distance);
			VERTEX *= 1.0 - smoothstep(seed * 0.90, seed * 0.90 + 0.10, thinning);
		}
	}
	// Both mesh LODs sample shadows at canopy height instead of inside the ground.
	float canopy_height = tuft_height * length(MODEL_MATRIX[1].xyz) * 0.65;
	root_view = MODELVIEW_MATRIX[3].xyz + mat3(VIEW_MATRIX) * vec3(0.0, canopy_height, 0.0);
	root_tint = COLOR.rgb;
	meadow_pigment = 0.5;
	if (sample_paint_in_fragment == 0.0) {
		root_tint = sample_root_tint(root, root_tint);
		meadow_pigment = sample_meadow_pigment(root);
	}
}

void fragment() {
	#ifdef EMBER_GRASS_CARD_COMPARISON
	ALPHA = texture(ember_grass_card, vec2(UV.x, 1.0 - UV.y)).r;
	ALPHA_SCISSOR_THRESHOLD = 0.47;
	#endif
	vec3 pigment = root_tint;
	float pigment_variation = meadow_pigment;
	if (sample_paint_in_fragment > 0.0) {
		pigment = sample_root_tint(tuft_root_world, root_tint);
		pigment_variation = sample_meadow_pigment(tuft_root_world);
	}
	NORMAL = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	if (grass_style == 1) {
		pigment = vec3(0.92);
	} else if (grass_style == 2 && !meadow_shared_lod_light) {
		NORMAL = normalize(mix(NORMAL, tuft_normal_view, 0.55));
	}
	if (ember_nature_preview) {
		NORMAL = normalize(mix(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0), NORMAL, 0.56));
	}
	float lift = smoothstep(0.08, 0.92, blade_height);
	vec3 depth = mix(vec3(0.82, 0.87, 0.85), vec3(1.06, 1.08, 1.025), lift);
	vec3 field_tone = mix(vec3(0.81,0.94,1.22), vec3(1.17,1.06,0.73), smoothstep(0.10,0.88,pigment_variation));
	ALBEDO = grass_tint.rgb * pigment * depth * (1.19 * wind_sweep) * mix(vec3(1.0), field_tone, meadow_pigment_variation);
	if (meadow_blade_detail > 0.0) {
		float texel_width = fwidth(UV.x);
		if (grain_distance_weight > 0.0 && texel_width < 0.60) {
			// UV.x crosses each blade. Keep the vein soft and remove it once it is subpixel.
			float resolved = 1.0 - smoothstep(0.10, 0.60, texel_width);
			float vein = 1.0 - smoothstep(0.035, 0.17, abs(UV.x - 0.5));
			float side = smoothstep(0.12, 0.88, UV.x) - 0.5;
			float grain = meadow_blade_detail * grain_distance_weight * resolved;
			ALBEDO *= 1.0 + grain * (0.52 * vein + 0.26 * side - 0.065);
			ALBEDO *= mix(vec3(1.0), mix(vec3(0.91, 0.96, 1.04), vec3(1.20, 1.09, 0.90), lift), grain);
		}
	}
	ROUGHNESS = 1.0;
	LIGHT_VERTEX = root_view;
}

#include "res://world_look/grass_lighting.gdshaderinc"
