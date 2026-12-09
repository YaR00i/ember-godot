// GodotSSRWater, Marcel B. (MIT). See LICENSE.md and water.gdshader.
shader_type spatial;

render_mode depth_draw_always, specular_disabled;

const float EPSILON = 1e-5;
const int SEA_REGION = 1;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_nearest;
uniform sampler2D DEPTH_TEXTURE : hint_depth_texture, filter_nearest;

uniform vec3 color_shallow : source_color = vec3(0.01, 0.2, 0.3);
uniform vec3 color_deep : source_color = vec3(0.3, 0.5, 0.6);

uniform float transparency : hint_range(0.0, 1.0, 0.01) = 0.6;
uniform float metallic : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float roughness : hint_range(0.0, 1.0, 0.01) = 0.25;

uniform float max_visible_depth : hint_range(0.1, 100.0, 0.1) = 20.0;
uniform float water_color_start_m = 0.0;
uniform float water_color_softness = 0.0;
uniform float water_density = 1.0;
uniform vec3 water_scatter_color : source_color = vec3(0.28, 0.78, 0.62);
uniform float water_scatter_strength = 0.22;
uniform float water_scatter_range_m = 2.4;
uniform float water_sky_reflection = 0.32;
uniform float water_cloud_reflection = 1.0;
uniform float water_reflection_softness = 0.0;
uniform float water_fresnel = 0.70;
uniform float water_foam_strength = 1.0;
uniform float water_foam_width = 1.0;
uniform float water_contact_foam = 1.0;
uniform float water_caustic_gain = 1.0;
uniform float water_light_unit = 1.0;
uniform bool water_cloud_active = false;
uniform bool ember_stylized_water_study = false;

uniform sampler2D wave_a;
uniform sampler2D wave_b;
uniform vec2 wave_move_direction_a = vec2(-1.0, 0.0);
uniform vec2 wave_move_direction_b = vec2(0.0, 1.0);
uniform float wave_noise_scale_a = 15.0;
uniform float wave_noise_scale_b = 15.0;
uniform float wave_time_scale_a = 0.15;
uniform float wave_time_scale_b = 0.15;
uniform float wave_height_scale = 1.0;

uniform sampler2D surface_normals_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D surface_normals_b : filter_linear_mipmap, repeat_enable;
uniform vec2 surface_normals_move_direction_a = vec2(-1.0, 0.2);
uniform vec2 surface_normals_move_direction_b = vec2(0.2, 1.0);
uniform float surface_texture_roughness : hint_range(0.0, 1.0, 0.01) = 0.15;
uniform float surface_texture_scale : hint_range(0.001, 2.0, 0.001) = 0.1;
uniform float surface_texture_time_scale : hint_range(0.001, 2.0, 0.001) = 0.06;

uniform float ssr_resolution   : hint_range(0.01, 10.0, 0.1)	= 1.0;
uniform float ssr_max_travel   : hint_range(0.0, 200.0, 0.1) 	= 30.0;
uniform float ssr_max_diff     : hint_range(0.1, 10.0, 0.1) 	= 4.0;
uniform float ssr_mix_strength : hint_range(0.0, 1.0, 0.01) 	= 0.7;
uniform float ssr_screen_border_fadeout: hint_range(0.0, 1.0, 0.1)	= 0.3;

uniform float refraction_intensity : hint_range(0.0, 1.0, 0.01) = 0.4;

uniform vec3  border_color : source_color = vec3(1.0);


// Ember supplies only geometry, region data and its existing bottom light.
uniform sampler2D ember_levels : filter_linear, repeat_disable;
uniform sampler2D ember_floor : filter_nearest, repeat_disable;
uniform sampler2D ember_flow : filter_linear, repeat_disable;
uniform sampler2D ember_river_optics_mask : filter_linear, repeat_disable;
uniform bool ember_river_demo_optics = false;
uniform bool ember_river_stable_flow = false;
uniform bool ember_river_wave_filter = false;
uniform bool ember_river_continuous_flow = false;
uniform bool ember_caustic_flow = false;
uniform int ember_river_wave_probe = 0;
uniform float ember_river_probe_time = -1.0;
uniform float ember_surface_time = -1.0;

// Capture-only modes shared with Ember Nature's island diagnostic runner.
uniform int ember_water_diagnostic = 0;
const int DIAGNOSTIC_STATIC_MESH = 1;
const int DIAGNOSTIC_FLAT_WAVE_NORMAL = 2;
const int DIAGNOSTIC_CONSTANT = 3;
const int DIAGNOSTIC_DEPTH_VISIBILITY = 4;
const int DIAGNOSTIC_SCREEN_DEPTH = 5;
uniform bool ember_drawn_sun_glints = false;
uniform float ember_glint_coverage : hint_range(0.0, 1.0) = 0.20;
uniform float ember_glint_crest_bias : hint_range(0.0, 1.0) = 1.0;
uniform float water_sky_visibility = 1.0;
uniform vec3 water_sky_fog_color : source_color = vec3(1.0);
uniform float water_glint_strength = 1.0;
uniform float water_glint_edge_softness = 0.5;
uniform vec3 water_glint_tint : source_color = vec3(1.0);
uniform float water_glint_shore_fade = 0.15;
uniform vec3 runoff_sky_horizon : source_color = vec3(0.87, 0.92, 0.86);
uniform vec3 runoff_sky_zenith : source_color = vec3(0.315, 0.56, 0.75);
uniform bool ember_lake_refraction = false;
uniform vec4 ember_lake_bounds = vec4(0.0);
uniform float ember_lake_level = 0.0;
uniform float ember_cell = 0.5;
uniform float ember_sea = 0.0;
uniform sampler2D shore_detail_ground : filter_linear, repeat_disable;
uniform bool shore_detail_enabled = false;
uniform bool runoff_caustics = false;
uniform vec3 runoff_sun : source_color = vec3(1.0, 0.94, 0.76);
uniform float runoff_sun_strength = 1.0;
uniform float runoff_optics_visibility = 3.6;
#include "res://world_look/ember_runoff_shore.gdshaderinc"
#include "res://world_look/ember_runoff_caustics.gdshaderinc"
#include "res://world_look/ember_shore_foam.gdshaderinc"
#include "res://shaders/ember_cloud_lighting.gdshaderinc"

// IDs are sampled from the authored watercourses. The only other regions
// are the source lake, inland water, and the ocean.
#include "res://world_look/ember_runoff_region_lookup.gdshaderinc"
uniform bool ember_region_optics_enabled = false;
uniform vec4 ember_region_motion[64];
const int LOOK_WATER_GLINT_STRENGTH = 0;
const int LOOK_EMBER_GLINT_COVERAGE = 1;
const int LOOK_WATER_GLINT_EDGE_SOFTNESS = 2;
const int LOOK_EMBER_GLINT_CREST_BIAS = 3;
const int LOOK_WATER_GLINT_TINT = 4;
const int LOOK_WATER_GLINT_SHORE_FADE = 5;
const int LOOK_COLOR_SHALLOW = 6;
const int LOOK_COLOR_DEEP = 7;
const int LOOK_WATER_COLOR_START_M = 8;
const int LOOK_MAX_VISIBLE_DEPTH = 9;
const int LOOK_WATER_COLOR_SOFTNESS = 10;
const int LOOK_TRANSPARENCY = 11;
const int LOOK_WATER_DENSITY = 12;
const int LOOK_REFRACTION_INTENSITY = 13;
const int LOOK_WATER_SCATTER_COLOR = 14;
const int LOOK_WATER_SCATTER_STRENGTH = 15;
const int LOOK_WATER_SCATTER_RANGE_M = 16;
const int LOOK_WATER_CAUSTIC_GAIN = 17;
const int LOOK_WATER_SKY_REFLECTION = 18;
const int LOOK_WATER_CLOUD_REFLECTION = 19;
const int LOOK_SSR_MIX_STRENGTH = 20;
const int LOOK_WATER_FRESNEL = 21;
const int LOOK_WATER_REFLECTION_SOFTNESS = 22;
const int LOOK_BORDER_COLOR = 23;
const int LOOK_WATER_FOAM_STRENGTH = 24;
const int LOOK_WATER_FOAM_WIDTH = 25;
const int LOOK_WATER_CONTACT_FOAM = 26;
uniform vec4 ember_region_optics[432];

vec4 region_optic(int region, int field) {
	return ember_region_optics[region * 27 + field];
}

float region_value(int region, int field, float common) {
	if (!ember_region_optics_enabled) return common;
	vec4 value = region_optic(region, field);
	return mix(common, value.x, value.w);
}

vec3 region_color(int region, int field, vec3 common) {
	if (!ember_region_optics_enabled) return common;
	vec4 value = region_optic(region, field);
	return mix(common, value.rgb, value.w);
}

vec2 rotate_direction(vec2 direction, float angle) {
	vec2 rotation = vec2(cos(angle), sin(angle));
	return vec2(dot(direction, vec2(rotation.x, -rotation.y)), dot(direction, rotation.yx));
}

varying float ember_water_y;
varying float ember_water_depth;
varying float ember_body_depth;
varying float ember_shore_support;
varying float ember_sea_weight;
varying float ember_wave_displacement;
varying vec2 ember_current;
varying float regional_glint_strength;
varying vec3 regional_glint_tint;

int water_region(vec2 field_uv, vec2 world_xz, float level, float marine) {
	return ember_runoff_region(field_uv, world_xz, level, marine, ember_sea, ember_lake_bounds, ember_lake_level);
}
varying vec3 reflected_view_ray;
varying vec2 glint_profile;
varying float glint_gain;


float ember_visible_depth(vec2 world_xz) {
	float depth = ember_water_depth;
	if (!shore_detail_enabled) return depth;
	float marine = 1.0 - smoothstep(0.32, 0.55, abs(ember_water_y - ember_sea));
	float influence = max(smoothstep(-0.55, -0.40, depth),
		marine * smoothstep(0.64, 0.98, ember_shore_support));
	if (influence <= 0.0) return depth;

	vec2 detail_size = vec2(textureSize(shore_detail_ground, 0));
	vec4 page = runoff_shore_address(world_xz, detail_size);
	if (page.z <= 0.0) return depth;
	float deck_height = texelFetch(shore_detail_ground, ivec2(page.xy * detail_size), 0).g;
	float contact_depth = ember_water_y - textureLod(shore_detail_ground, page.xy, 0.0).r;
	contact_depth = mix(depth + clamp(contact_depth - depth, -0.04, 0.04), contact_depth, marine);
	influence *= 1.0 - smoothstep(deck_height - 0.06, deck_height, ember_water_y);
	return mix(depth, contact_depth, influence);
}

float wave_clock() {
	if (ember_river_probe_time >= 0.0) return ember_river_probe_time;
	return ember_surface_time >= 0.0 ? ember_surface_time : TIME;
}

vec3 ember_bottom_light(vec2 world_xz, vec3 bed, float travel, vec2 moving_focus) {
	if (!runoff_caustics || runoff_sun_strength <= 0.0 || ember_body_depth >= 2.8) return vec3(0.0);
	float depth_at_bed = ember_water_y - bed.y;
	float distance_to_bed = length(bed.xz - world_xz);
	if (depth_at_bed <= 0.001 || depth_at_bed >= 2.5 || distance_to_bed >= 5.0) return vec3(0.0);
	vec2 caustic_uv = runoff_caustic_uv(bed.xz);
	float projection_depth = max(0.0, textureLod(runoff_caustic_field, caustic_uv, 0.0).r - bed.y);
	float focus = runoff_caustic_map(bed, caustic_uv, projection_depth, moving_focus);
	float caustic_light = 0.024 + focus * 0.061 + smoothstep(0.82, 0.99, focus) * 0.095;
	float falloff = smoothstep(0.012, 0.12, depth_at_bed) * (1.0 - smoothstep(0.4, 2.5, depth_at_bed));
	float near_bottom = (1.0 - smoothstep(0.18, 2.5, depth_at_bed)) * (1.0 - smoothstep(3.0, 5.0, distance_to_bed));
	float optical_depth = travel / runoff_optics_visibility;
	vec3 transmission = exp(-vec3(3.4, 1.8, 1.15) * optical_depth);
	return runoff_sun * transmission * caustic_light * falloff * near_bottom * runoff_sun_strength;
}

varying vec2 vertex_uv;

float get_wave_height(vec2 uv_a, vec2 uv_b)
{
	float height1 = texture(wave_a, uv_a).y;
	float height2 = texture(wave_b, uv_b).y;
	return (height1 + height2) / 2.0;
}

vec4 ember_level_at(vec2 uv, vec2 field_size, out float shore_support) {
	vec2 grid = uv * field_size - 0.5;
	vec2 outside = max(-grid, grid - (field_size - 1.0));
	float sea_blend = smoothstep(0.0, 14.0, max(outside.x, outside.y) * ember_cell);
	vec4 level = textureLod(ember_levels, uv, 0.0);
	float backed = step(1.5, level.w);
	shore_support = backed * (1.0 - sea_blend);
	level.w = clamp(level.w - 2.0 * backed, 0.0, 1.0);
	return mix(level, vec4(ember_sea, 7.0, 7.0, 1.0), sea_blend);
}

float wave_pattern(vec2 world_xz, float wave_time, vec4 motion) {
	// Keep the two upstream wave fields fixed in world space. A local change of
	// wavelength multiplied by absolute coordinates used to tear the wavefront.
	vec2 uv_a = world_xz / (wave_noise_scale_a * motion.y)
		+ rotate_direction(wave_move_direction_a, motion.z) * wave_time * wave_time_scale_a * motion.w;
	vec2 uv_b = world_xz / (wave_noise_scale_b * motion.y)
		+ rotate_direction(wave_move_direction_b, motion.z) * wave_time * wave_time_scale_b * motion.w;
	return get_wave_height(uv_a, uv_b) - 0.5;
}

float wave_amplitude(float marine, float depth) {
	return wave_height_scale * mix(0.14, 0.87, marine) * smoothstep(0.11, 0.95, depth);
}

float surface_height(vec4 level, vec2 world_xz, vec2 camera_xz, int region) {
	float wave_time = wave_clock();
	float camera_distance = length(camera_xz - world_xz);
	float sea_mesh_fade = 1.0 - smoothstep(23.0, 53.0, camera_distance) * level.w;
	// An authored course can continue under the open sea. Blend the evaluated
	// waves with the continuous sea weight, keeping each phase in world space.
	// The CPU flotation query uses the same transition.
	float sea_blend = smoothstep(0.55, 0.98, level.w);
	vec4 sea_motion = ember_region_motion[SEA_REGION * 4];
	float pattern;
	if (region == SEA_REGION || sea_blend >= 1.0) {
		pattern = wave_pattern(world_xz, wave_time, sea_motion) * sea_motion.x;
	} else {
		vec4 motion = ember_region_motion[region * 4];
		pattern = wave_pattern(world_xz, wave_time, motion) * motion.x;
		if (sea_blend > 0.0) {
			float sea_pattern = wave_pattern(world_xz, wave_time, sea_motion) * sea_motion.x;
			pattern = mix(pattern, sea_pattern, sea_blend);
		}
	}
	return level.x + pattern * wave_amplitude(level.w, level.z) * sea_mesh_fade;
}

float water_slope(vec2 uv, vec2 world_xz, vec2 axis, vec2 field_size, vec4 center, float center_y, vec2 camera_xz, float river, int region) {
	vec2 step_uv = axis / field_size;
	float unused_support;
	vec4 left = ember_level_at(uv - step_uv, field_size, unused_support);
	vec4 right = ember_level_at(uv + step_uv, field_size, unused_support);
	vec2 step_world = axis * ember_cell;
	float left_wet = float(left.y > 0.035 && abs(left.x - center.x) < 0.35);
	float right_wet = float(right.y > 0.035 && abs(right.x - center.x) < 0.35);
	float samples = max(left_wet + right_wet, 1.0) * ember_cell;
	float left_level = mix(center.x, left.x, left_wet);
	float right_level = mix(center.x, right.x, right_wet);
	float a = left_level;
	float b = right_level;
	// In the open sea the fragment samples the undisplaced field. Only local
	// level slopes are needed at these vertices, including on the coarse mesh.
	if (center.w < 0.99) {
		a = left_wet > 0.0 ? surface_height(left, world_xz - step_world, camera_xz, region) : center_y;
		b = right_wet > 0.0 ? surface_height(right, world_xz + step_world, camera_xz, region) : center_y;
	}
	float slope = (b - a) / samples;
	if (river > 0.0 && (ember_river_wave_probe == 1 || ember_river_wave_filter)) {
		float local_slope = (right_level - left_level) / samples;
		float target = 0.0;
		if (ember_river_wave_probe != 1) {
			// Widen the derivative of the simulated level. Keep the upstream
			// wave detail and the actual displaced silhouette intact.
			vec4 before = ember_level_at(uv - step_uv * 2.0, field_size, unused_support);
			vec4 after = ember_level_at(uv + step_uv * 2.0, field_size, unused_support);
			float before_wet = left_wet * float(before.y > 0.035 && abs(before.x - left.x) < 0.35);
			float after_wet = right_wet * float(after.y > 0.035 && abs(after.x - right.x) < 0.35);
			float extent = (left_wet + right_wet + before_wet + after_wet) * ember_cell;
			float broad_left = mix(left_level, before.x, before_wet);
			float broad_right = mix(right_level, after.x, after_wet);
			float wide_slope = (broad_right - broad_left) / max(extent, ember_cell);
			target = wide_slope * mix(0.55, 1.0, (before_wet + after_wet) * 0.5);
		}
		slope += (target - local_slope) * river;
	}
	return slope;
}

void vertex() {
	vec2 field_size = vec2(textureSize(ember_levels, 0));
	float shore_support;
	vec4 level = ember_level_at(UV, field_size, shore_support);
	ember_shore_support = shore_support;
	ember_water_y = level.x;
	ember_water_depth = level.y;
	ember_body_depth = level.z;
	ember_sea_weight = level.w;
	ember_current = vec2(0.0);
	if (level.y > 0.0 && level.w < 0.99 && textureLod(ember_floor, UV, 0.0).b <= 0.0) {
		ember_current = textureLod(ember_flow, UV, 0.0).gb;
	}
	vertex_uv = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	vec2 camera_xz = CAMERA_POSITION_WORLD.xz;
	float river = 0.0;
	if (ember_river_wave_filter || ember_river_wave_probe == 1) {
		river = textureLod(ember_river_optics_mask, UV, 0.0).r;
	}
	int region = water_region(UV, vertex_uv, level.x, level.w);
	float height = surface_height(level, vertex_uv, camera_xz, region);
	ember_wave_displacement = height - level.x;
	VERTEX.y = ember_water_diagnostic == DIAGNOSTIC_STATIC_MESH ? level.x : height;
	vec2 slope = vec2(
		water_slope(UV, vertex_uv, vec2(1.0, 0.0), field_size, level, height, camera_xz, river, region),
		water_slope(UV, vertex_uv, vec2(0.0, 1.0), field_size, level, height, camera_xz, river, region));
	NORMAL = normalize(vec3(-slope.x, 1.0, -slope.y));
}

bool is_within_screen_boundaries(vec2 position)
{
	return position.x > 0.0 && position.x < 1.0 && position.y > 0.0 && position.y < 1.0;
}

vec2 get_uv_from_view_position(vec3 position_view_space, mat4 proj_m)
{
	vec4 position_clip_space = proj_m * vec4(position_view_space.xyz, 1.0);
	vec2 position_ndc = position_clip_space.xy / position_clip_space.w;
	return position_ndc.xy * 0.5 + 0.5;
}

vec3 get_view_position_from_uv(vec2 uv, float depth, mat4 inv_proj_m)
{
	vec4 position_ndc = vec4((uv * 2.0) - 1.0, depth, 1.0);
	vec4 view_position = inv_proj_m * position_ndc;
	return view_position.xyz /= view_position.w;
}

bool is_zero(float value)
{
    return abs(value) < EPSILON;
}

float get_screen_border_alpha(vec2 screen_position)
{
    vec2 shifted_screen_position = 4.0 * screen_position * (1.0 - screen_position);
	float mask = shifted_screen_position.x * shifted_screen_position.y; // ranging from 0.0 at the edges to 1.0 in the center

	// An offset in the [0.0, 0.5] range for ssr_screen_border_fadeout values > 0.75
	// which is subtracted from the result of smoothstep.
	// This ensure alpha smoothly transitions to zero when ssr_screen_border_fadeout is approaching 1.0.
	float offset = mix(0.0, 0.5, (clamp(ssr_screen_border_fadeout, 0.75, 1.0)-0.75) / 0.25);
	float alpha = clamp(smoothstep(0.0, 2.0 * ssr_screen_border_fadeout, mask) - offset, 0.0, 1.0);

	return is_zero(ssr_screen_border_fadeout) ? 1.0 : alpha;
}

vec4 get_ssr_color(vec3 view_position, vec3 normal_view, vec3 ray, mat4 proj_m, mat4 inv_proj_m) {
	if (ssr_max_travel <= EPSILON || ssr_mix_strength <= EPSILON) return vec4(-1.0);
	vec3 position = view_position + normal_view * 0.055;
	vec2 previous_uv = get_uv_from_view_position(position, proj_m);
	float previous_gap = -1.0;
	float previous_scene_z = 0.0;
	bool previous_valid = false;
	for (float travel = ssr_resolution; travel <= ssr_max_travel; travel += ssr_resolution) {
		position += ray * ssr_resolution;
		if (position.z >= -0.02) break;
		vec2 uv = get_uv_from_view_position(position, proj_m);
		if (!is_within_screen_boundaries(uv)) break;
		float encoded_depth = texture(DEPTH_TEXTURE, uv).x;
		if (encoded_depth <= EPSILON) {
			previous_valid = false;
			continue;
		}
		float scene_z = get_view_position_from_uv(uv, encoded_depth, inv_proj_m).z;
		float gap = scene_z - position.z;
		if (gap >= 0.0 && gap < ssr_max_diff && previous_valid && previous_gap < 0.0) {
			// A foreground silhouette must not become a reflection just because
			// the depth buffer jumped as the ray passed its outline.
			if (abs(scene_z - previous_scene_z) < 2.0 * ssr_resolution + ssr_max_diff) {
				float hit = clamp(-previous_gap / max(gap - previous_gap, EPSILON), 0.0, 1.0);
				vec2 hit_uv = mix(previous_uv, uv, hit);
				float fade = get_screen_border_alpha(hit_uv)
					* (1.0 - smoothstep(ssr_max_travel * 0.55, ssr_max_travel, travel));
				vec3 reflected = texture(SCREEN_TEXTURE, hit_uv).rgb;
				if (water_reflection_softness > 0.0) {
					vec2 spread = water_reflection_softness * 4.0 / vec2(textureSize(SCREEN_TEXTURE, 0));
					reflected = (reflected * 2.0
						+ texture(SCREEN_TEXTURE, hit_uv + spread).rgb
						+ texture(SCREEN_TEXTURE, hit_uv - spread).rgb
						+ texture(SCREEN_TEXTURE, hit_uv + vec2(spread.x, -spread.y)).rgb
						+ texture(SCREEN_TEXTURE, hit_uv + vec2(-spread.x, spread.y)).rgb) / 6.0;
				}
				return vec4(reflected, fade);
			}
		}
		previous_uv = uv;
		previous_gap = gap;
		previous_scene_z = scene_z;
		previous_valid = true;
	}
	return vec4(-1.0);
}

vec2 get_refracted_uv(vec2 raw_screen_uv, vec3 raw_bottom, vec3 view, vec3 normal, mat4 proj_m)
{
		float screen_center_distance = clamp(abs(length(raw_screen_uv - vec2(0.5, 0.5))) * 2.0, 0.0, 1.0);
		float refraction_intensity_deglitched = mix(1.0 - refraction_intensity, 1.0, screen_center_distance);
		vec3 refraction_position_view_space = raw_bottom + normalize(refract(view, -normal, refraction_intensity_deglitched));
		vec2 refraction_uv = get_uv_from_view_position(refraction_position_view_space, proj_m);
		return refraction_uv;
}

vec3 river_ripple_sample(sampler2D pattern, vec2 base_uv, vec2 drift, vec2 flow, vec2 along, float stream, float river) {
	vec2 drift_uv = base_uv + drift;
	vec2 flow_uv = base_uv + flow;
	vec2 old_uv = base_uv + mix(drift, flow, stream);
	vec2 base_dx = dFdx(base_uv);
	vec2 base_dy = dFdy(base_uv);
	if (stream <= 0.0) return textureGrad(pattern, drift_uv, base_dx, base_dy).xyz;
	vec2 flow_dx = dFdx(flow_uv);
	vec2 flow_dy = dFdy(flow_uv);
	vec2 old_dx = dFdx(old_uv);
	vec2 old_dy = dFdy(old_uv);
	if (river > 0.0 && stream > 0.0) {
		// Blend the two normals after sampling. Mixing their coordinates lets
		// an ever-growing drift amplify tiny velocity differences into folds.
		vec3 following = (textureGrad(pattern, flow_uv - along, flow_dx, flow_dy).xyz
			+ textureGrad(pattern, flow_uv + along, flow_dx, flow_dy).xyz) * 0.5;
		if (river >= 1.0 && stream >= 0.99) return following;
		vec3 drifting = textureGrad(pattern, drift_uv, base_dx, base_dy).xyz;
		vec3 stable = mix(drifting, following, stream);
		if (river >= 1.0) return stable;
		return mix(textureGrad(pattern, old_uv, old_dx, old_dy).xyz, stable, river);
	}
	return textureGrad(pattern, old_uv, old_dx, old_dy).xyz;
}

float lake_style_weight(vec2 world_xz, float river) {
	vec2 inside = min(world_xz - ember_lake_bounds.xy, ember_lake_bounds.zw - world_xz);
	float boundary = smoothstep(0.0, 0.65, min(inside.x, inside.y));
	float same_level = 1.0 - smoothstep(0.16, 0.52, abs(ember_water_y - ember_lake_level));
	return boundary * same_level * (1.0 - river);
}

void fragment() {
	float wet_depth = ember_visible_depth(vertex_uv);
	if (wet_depth <= 0.0) discard;

	float screen_depth_raw = texture(DEPTH_TEXTURE, SCREEN_UV).x;
	vec3 raw_surface = get_view_position_from_uv(SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX);
	vec3 raw_bottom = get_view_position_from_uv(SCREEN_UV, screen_depth_raw, INV_PROJECTION_MATRIX);
	float raw_travel = length(raw_surface - raw_bottom);
	vec3 world_up_view = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0));

	float wave_time = wave_clock();
	vec3 wave_normal_view = normalize(NORMAL);
	float crest_height = ember_wave_displacement;
	vec4 river = (ember_river_continuous_flow || ember_caustic_flow || ember_river_demo_optics || ember_river_stable_flow || ember_lake_refraction)
		? texture(ember_river_optics_mask, UV) : vec4(0.0);
	float river_mask = river.r;
	float river_width = length(river.ba);
	// The sea weight fades as the bed gets shallow. Backed shore cells at
	// sea level still belong to the same optical surface as the open sea.
	float channel = clamp(river_width, 0.0, 1.0);
	float coast = smoothstep(0.45, 0.96, ember_shore_support)
		* (1.0 - smoothstep(0.18, 0.38, abs(ember_water_y - ember_sea))) * (1.0 - channel);
	float marine = max(smoothstep(0.78, 0.99, ember_sea_weight), coast);
	float coast_depth = smoothstep(0.015, 0.60, wet_depth);
	int region = water_region(UV, vertex_uv, ember_water_y, ember_sea_weight);
	regional_glint_strength = region_value(region, LOOK_WATER_GLINT_STRENGTH, water_glint_strength);
	regional_glint_tint = region_color(region, LOOK_WATER_GLINT_TINT, water_glint_tint);
	vec4 detail = ember_region_motion[region * 4 + 1];
	vec4 motion_var = ember_region_motion[region * 4 + 2];
	if (marine > 0.0) {
		vec4 sea_motion = ember_region_motion[SEA_REGION * 4];
		float swell = wave_pattern(vertex_uv, wave_time, sea_motion);
		float amplitude = wave_amplitude(ember_sea_weight, mix(ember_body_depth, wet_depth, coast)) * sea_motion.x;
		const float sample_distance = 0.45;
		// A fixed world-space footprint avoids a distance-dependent slope
		// and averages the texel quantization visible in pixel derivatives.
		vec2 ahead = vec2(wave_pattern(vertex_uv + vec2(sample_distance, 0.0), wave_time, sea_motion),
			wave_pattern(vertex_uv + vec2(0.0, sample_distance), wave_time, sea_motion));
		vec2 slope = (ahead - swell) * (amplitude / sample_distance);
		vec3 swell_normal = mat3(VIEW_MATRIX) * normalize(vec3(-slope.x, 1.0, -slope.y));
		wave_normal_view = normalize(mix(wave_normal_view, swell_normal, marine));
		crest_height = mix(crest_height, swell * amplitude, marine);
	}
	// Bypass both vertex slopes and the independent sea derivative.
	if (ember_water_diagnostic == DIAGNOSTIC_FLAT_WAVE_NORMAL) wave_normal_view = world_up_view;
	vec3 world_right_view = mat3(VIEW_MATRIX) * vec3(1.0, 0.0, 0.0);
	vec3 tangent_view = normalize(world_right_view - dot(world_right_view, wave_normal_view) * wave_normal_view);
	vec3 bitangent_view = cross(tangent_view, wave_normal_view);
	mat3 ripple_to_view = mat3(tangent_view, bitangent_view, wave_normal_view);

	// Use the original two normal textures as overlapping phases of the river
	// scroll. Only the phase at zero weight wraps, even when velocity varies.
	float stream = smoothstep(0.05, 0.68, length(ember_current)) * (1.0 - max(ember_sea_weight, coast));
	vec2 flow_scroll = -ember_current / max(length(ember_current), 0.05);
	float phase_a = fract(wave_time * surface_texture_time_scale * 3.0 * detail.y);
	float phase_b = fract(phase_a + 0.5);
	float phase_blend = abs(2.0 * phase_a - 1.0);
	vec2 drift_a = wave_time * surface_normals_move_direction_a * surface_texture_time_scale * detail.z * detail.y * motion_var.y;
	vec2 drift_b = wave_time * surface_normals_move_direction_b * surface_texture_time_scale * detail.z * detail.y * motion_var.y;
	vec2 normal_uv = vertex_uv * surface_texture_scale;
	float flow_coverage = channel * (1.0 - ember_sea_weight);
	float river_profile = ember_river_continuous_flow ? flow_coverage : 0.0;
	vec2 heading = river.ba / max(river_width, EPSILON);
	float speed = clamp(dot(ember_current, heading), 0.0, 1.0);
	float stable_flow = ember_river_stable_flow ? river_mask : 0.0;
	vec3 normal_a;
	vec3 normal_b;
	if (river_profile > 0.0) {
		vec2 flow = -rotate_direction(heading * (0.17 + speed * 0.09) + ember_current * 0.025, motion_var.x);
		float flow_phase = wave_time * surface_texture_time_scale * 3.0 * detail.w * detail.z;
		phase_blend = abs(2.0 * fract(flow_phase) - 1.0);
		normal_a = texture(surface_normals_a, normal_uv + drift_a * 0.18 + flow * fract(flow_phase)).xyz;
		normal_b = texture(surface_normals_b, normal_uv + drift_b * 0.18 + flow * fract(flow_phase + 0.5)).xyz;
		if (river_profile < 0.999) {
			// Crossfade complete normals at confluences. The water outside the
			// channel never interpolates a time-growing UV offset with a flow UV.
			normal_a = mix(texture(surface_normals_a, normal_uv + drift_a).xyz, normal_a, river_profile);
			normal_b = mix(texture(surface_normals_b, normal_uv + drift_b).xyz, normal_b, river_profile);
		}
	} else {
		vec2 along = flow_scroll * smoothstep(0.02, 0.38, length(ember_current)) * 0.045;
		normal_a = river_ripple_sample(surface_normals_a, normal_uv, drift_a, flow_scroll * phase_a * 0.16, along, stream, max(stable_flow, coast));
		normal_b = river_ripple_sample(surface_normals_b, normal_uv, drift_b, flow_scroll * phase_b * 0.16, along, stream, max(stable_flow, coast));
	}
	vec3 texture_normal = normalize(mix(normal_a, normal_b, phase_blend) * 2.0 - 1.0);
	float ripple_weight = mix(surface_texture_roughness, 0.32, float(ember_drawn_sun_glints));
	ripple_weight *= smoothstep(0.035, 0.24, wet_depth) * (1.0 - 0.4 * max(stable_flow, river_profile));
	ripple_weight *= mix(1.0, coast_depth, coast) * detail.x;
	if (ember_river_wave_probe == 2) ripple_weight = 0.0;
	vec3 surface_normal = normalize(mix(wave_normal_view, ripple_to_view * texture_normal, ripple_weight));
	float river_optics = ember_river_demo_optics ? max(river_mask, river_profile) : 0.0;
	vec3 refraction_normal = normalize(mix(world_up_view, mix(surface_normal, wave_normal_view, river_optics), 0.67));
	float lake_style = ember_lake_refraction ? lake_style_weight(vertex_uv, river_mask) : 0.0;

	vec2 refraction_uv = SCREEN_UV;
	vec3 bottom_view = raw_bottom;
	if (ember_river_wave_probe != 3 && region_value(region, LOOK_REFRACTION_INTENSITY, refraction_intensity) > 0.0 && screen_depth_raw > EPSILON) {
		vec2 bent_uv = get_refracted_uv(SCREEN_UV, raw_bottom, VIEW, refraction_normal, PROJECTION_MATRIX);
		bent_uv = SCREEN_UV + clamp(bent_uv - SCREEN_UV, vec2(-0.012), vec2(0.012));
		if (lake_style > 0.0 && ember_river_wave_probe != 7) {
			// Compare the bent ray to a calm surface. Ripples displace the
			// picture below the water without shifting the entire lake.
			vec3 delta_ray = refract(-VIEW, surface_normal, 0.75) - refract(-VIEW, world_up_view, 0.75);
			float travel_to_bed = min(raw_travel, 2.2);
			vec2 shifted_uv = get_uv_from_view_position(raw_bottom + delta_ray * travel_to_bed * 2.4, PROJECTION_MATRIX);
			vec2 lake_uv = SCREEN_UV + clamp(shifted_uv - SCREEN_UV, vec2(-0.024), vec2(0.024));
			bent_uv = mix(bent_uv, lake_uv, lake_style * smoothstep(0.08, 0.40, wet_depth));
		}
		bent_uv = mix(bent_uv, SCREEN_UV, coast * (1.0 - coast_depth));
		if (is_within_screen_boundaries(bent_uv)) {
			float candidate_depth = texture(DEPTH_TEXTURE, bent_uv).x;
			vec3 candidate = get_view_position_from_uv(bent_uv, candidate_depth, INV_PROJECTION_MATRIX);
			float same_bed = abs(candidate.z - raw_bottom.z);
			if (candidate_depth > EPSILON && raw_surface.z - candidate.z > 0.035
				&& (lake_style == 0.0 || same_bed < 0.65 + raw_travel * 0.24)) {
				refraction_uv = bent_uv;
				bottom_view = candidate;
			}
		}
	}

	float travel = length(raw_surface - bottom_view);
	float distance_m = travel / water_light_unit;
	float depth_blend = clamp((distance_m - region_value(region, LOOK_WATER_COLOR_START_M, water_color_start_m))
		/ max(region_value(region, LOOK_MAX_VISIBLE_DEPTH, max_visible_depth) - region_value(region, LOOK_WATER_COLOR_START_M, water_color_start_m), 0.01), 0.0, 1.0);
	float clarity = 1.0 - mix(depth_blend, smoothstep(0.0, 1.0, depth_blend), region_value(region, LOOK_WATER_COLOR_SOFTNESS, water_color_softness));
	float transmission = region_value(region, LOOK_WATER_DENSITY, water_density) <= 0.0 ? 1.0 : pow(clarity, region_value(region, LOOK_WATER_DENSITY, water_density));
	vec3 screen_color = texture(SCREEN_TEXTURE, refraction_uv).rgb;
	if (ember_live_foam && raw_travel > 0.0 && screen_depth_raw > EPSILON) {
		vec3 submerged_bed = (INV_VIEW_MATRIX * vec4(bottom_view, 1.0)).xyz;
		float depth_under = ember_water_y - submerged_bed.y;
		vec4 foam_look = ember_foam_profile(region, FOAM_VISIBILITY);
		if (depth_under > 0.012 && depth_under < foam_look.w && foam_look.z > 0.0) {
			vec2 shift = runoff_sun_direction.xz / max(runoff_sun_direction.y, 0.36) * depth_under * 0.58;
			float shade = ember_transported_foam(submerged_bed.xz + shift, foam_look)
				* exp(-3.28 * depth_under / foam_look.w) * (1.0 - smoothstep(0.84 * foam_look.w, foam_look.w, depth_under));
			float strength = region_value(region, LOOK_WATER_FOAM_STRENGTH, water_foam_strength);
			screen_color *= 1.0 - clamp(shade * foam_look.z * strength * runoff_sun_strength, 0.0, 0.85)
				* smoothstep(0.04, 0.22, runoff_sun_direction.y);
		}
	}
	vec3 water_color = mix(region_color(region, LOOK_COLOR_DEEP, color_deep), region_color(region, LOOK_COLOR_SHALLOW, color_shallow), clarity);
	float clarity_setting = region_value(region, LOOK_TRANSPARENCY, transparency);
	if (ember_stylized_water_study) {
		vec3 spectral = exp(-vec3(3.1, 1.8, 1.05) * depth_blend * region_value(region, LOOK_WATER_DENSITY, water_density));
		water_color = mix(water_color, screen_color, spectral * clarity_setting * (1.0 - depth_blend));
	} else {
		water_color = mix(water_color, screen_color, transmission * clarity_setting);
	}
	if (region_value(region, LOOK_WATER_SCATTER_STRENGTH, water_scatter_strength) > 0.0) {
		vec3 light_dir = mat3(VIEW_MATRIX) * runoff_sun_direction;
		float towards_light = clamp(dot(-VIEW, light_dir), 0.0, 1.0);
		float scatter = 1.0 - exp(-distance_m / region_value(region, LOOK_WATER_SCATTER_RANGE_M, water_scatter_range_m));
		scatter *= mix(0.32, 1.0, towards_light) * smoothstep(0.01, 0.22, wet_depth);
		water_color += region_color(region, LOOK_WATER_SCATTER_COLOR, water_scatter_color) * runoff_sun * scatter * region_value(region, LOOK_WATER_SCATTER_STRENGTH, water_scatter_strength)
			* mix(0.12, 1.0, clamp(runoff_sun_strength, 0.0, 1.0)) * 0.38;
	}
	vec3 ray = reflect(-VIEW, surface_normal);
	reflected_view_ray = ray;
	vec4 reflection = get_ssr_color(raw_surface, surface_normal, ray, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
	float hit = ember_river_wave_probe == 5 ? 0.0 : max(reflection.a, 0.0);
	float grazing = 1.0 - clamp(dot(surface_normal, VIEW), 0.0, 1.0);
	vec3 sky_ray = mat3(INV_VIEW_MATRIX) * ray;
	float sky_elevation = clamp(sky_ray.y, 0.0, 1.0);
	float warm_horizon = smoothstep(0.10, 0.56, runoff_sky_horizon.r - runoff_sky_horizon.b);
	float sky_gradient = mix(sqrt(sky_elevation), smoothstep(0.04, 0.80, sky_elevation), warm_horizon);
	vec3 sky_color = mix(runoff_sky_horizon, runoff_sky_zenith, sky_gradient);
	float crest = smoothstep(-0.02, 0.08, crest_height);
	float coverage = max(0.0, region_value(region, LOOK_EMBER_GLINT_COVERAGE, ember_glint_coverage) - (1.0 - crest) * region_value(region, LOOK_EMBER_GLINT_CREST_BIAS, ember_glint_crest_bias) * 0.24);
	if (water_cloud_active && region_value(region, LOOK_WATER_CLOUD_REFLECTION, water_cloud_reflection) > 0.0 && hit < 0.99 && region_value(region, LOOK_WATER_SKY_REFLECTION, water_sky_reflection) > 0.0) {
		vec3 point = (vec3(vertex_uv.x, ember_water_y, vertex_uv.y) - cloud_origin) / cloud_unit;
		vec4 clouds = ember_cloud_sample(point, sky_ray, 2);
		float cloud_detail = region_value(region, LOOK_WATER_CLOUD_REFLECTION, water_cloud_reflection) * mix(1.0, 0.35, region_value(region, LOOK_WATER_REFLECTION_SOFTNESS, water_reflection_softness));
		sky_color = mix(sky_color, clouds.rgb, clouds.a * cloud_detail);
	}
	sky_color = mix(water_sky_fog_color, sky_color, water_sky_visibility);
	float sky_amount = region_value(region, LOOK_WATER_SKY_REFLECTION, water_sky_reflection)
		+ warm_horizon * 0.72 * region_value(region, LOOK_WATER_SKY_REFLECTION, water_sky_reflection) * (1.0 - region_value(region, LOOK_WATER_SKY_REFLECTION, water_sky_reflection));
	float sky_weight = sky_amount * mix(1.0, mix(0.22, 1.0, grazing), region_value(region, LOOK_WATER_FRESNEL, water_fresnel));
	float shore_finish = mix(1.0, mix(0.18, 1.0, coast_depth), coast);
	sky_weight *= shore_finish;
	float object_weight = region_value(region, LOOK_SSR_MIX_STRENGTH, ssr_mix_strength) * mix(1.0, mix(0.35, 1.0, grazing), region_value(region, LOOK_WATER_FRESNEL, water_fresnel));
	water_color += (sky_color - water_color) * (1.0 - hit) * sky_weight
		+ (reflection.rgb - water_color) * hit * object_weight;
	vec3 bed = (INV_VIEW_MATRIX * vec4(bottom_view, 1.0)).xyz;
	if (ember_river_wave_probe != 4) {
		vec2 moving_focus = vec2(0.0);
		if (ember_caustic_flow && flow_coverage > 0.0) {
			// A disturbance of the projection travels down the authored path.
			// A single caustic sample keeps the original pattern legible.
			float station = river.g / max(river_width, EPSILON);
			float phase = wave_time * 2.45 - station * 2.0;
			float amplitude = mix(0.055, 0.135, smoothstep(0.0, 0.55, speed)) * flow_coverage;
			vec2 across = vec2(-heading.y, heading.x);
			moving_focus = (heading * sin(phase) + across * (0.22 * cos(phase))) * amplitude;
		}
		water_color += ember_bottom_light(vertex_uv, bed, raw_travel, moving_focus) * region_value(region, LOOK_WATER_CAUSTIC_GAIN, water_caustic_gain);
	}

	// The original SSR water marks intersections using unrefracted view
	// depth. One narrow threshold outlines the terrain and opaque objects.
	float gap = raw_surface.z - raw_bottom.z;
	float line_width = max(0.005, 0.10 * region_value(region, LOOK_WATER_FOAM_WIDTH, water_foam_width));
	float foam_strength = region_value(region, LOOK_WATER_FOAM_STRENGTH, water_foam_strength);
	float surf = 0.0;
	if (ember_live_foam && foam_strength > 0.0) {
		// In the authored channels the surface remains calm between local contacts.
		float channel_fade = 1.0 - smoothstep(0.28, 0.88, channel);
		vec4 foam_look = ember_foam_profile(region, FOAM_VISIBILITY);
		float channel_amount = ember_foam_profile(region, FOAM_SOURCES).w;
		float transported = ember_transported_foam(vertex_uv, foam_look);
		vec4 edge = ember_foam_profile(region, FOAM_EDGE);
		float lip = 0.0;
		if (edge.x > 0.0 && wet_depth > 0.0 && wet_depth < 1.85 * edge.y) {
			float span = ember_foam_edge_depth(vertex_uv, ember_current, edge);
			float activity = ember_foam_profile(region, FOAM_EDGE_AND_BIRTH).x;
			float motion = max(transported, smoothstep(0.12, 0.42, length(ember_current)) * 0.55);
			lip = edge.x * ember_foam_edge_band(wet_depth, span, edge.z);
			lip *= mix(1.0, 0.48 + 0.52 * motion, activity);
			lip *= smoothstep(0.0, 0.007, wet_depth);
		}
		surf = max(transported, lip) * mix(channel_fade, 1.0, channel_amount);
	} else if (ember_stylized_water_study && foam_strength > 0.0) {
		vec4 profile = ember_region_motion[region * 4 + 3];
		float reach = max(0.08, profile.y);
		float band = (1.0 - smoothstep(0.17, 0.37, abs(ember_water_y - ember_sea)))
			* (1.0 - smoothstep(0.30, 0.94, channel))
			* (1.0 - smoothstep(reach * 0.28, reach, wet_depth));
		float time = wave_time * profile.w;
		float wobble = 0.65 * sin(dot(vertex_uv, vec2(3.9, -2.35)) + time * 0.81)
			+ 0.35 * sin(dot(vertex_uv, vec2(6.7, 3.2)) - time * 0.47);
		line_width *= 1.0 + wobble * motion_var.w * band;
		float cell_size = max(0.16, profile.z);
		float pixel_size = length(fwidth(vertex_uv)) / cell_size;
		if (profile.x > 0.0 && band > 0.001 && pixel_size < 0.33) {
			vec2 wave_tilt = (mat3(INV_VIEW_MATRIX) * wave_normal_view).xz;
			vec2 drift = -rotate_direction(wave_move_direction_a, ember_region_motion[SEA_REGION * 4].z) * 0.055;
			surf = ember_surf_pattern(vertex_uv, wave_tilt, drift, time, cell_size, pixel_size) * band * profile.x;
		}
	}
	float antialias = clamp(fwidth(gap) * 0.5 * motion_var.z, 0.001, min(0.018, line_width * 0.4));
	float contact = float(screen_depth_raw > EPSILON && gap >= 0.0)
		* (1.0 - smoothstep(line_width - antialias, line_width + antialias, gap));
	float off_bank = smoothstep(0.11, 0.24, wet_depth);
	if (ember_live_foam) {
		// The moving foam owns the sand line. Elevated intersections still
		// outline objects even when they are standing in a shallow film.
		vec3 opaque_point = (INV_VIEW_MATRIX * vec4(raw_bottom, 1.0)).xyz;
		float obstruction = opaque_point.y - (ember_water_y - wet_depth);
		contact *= max(off_bank, smoothstep(0.055, 0.14, obstruction));
	}
	float contact_gain = mix(1.0, region_value(region, LOOK_WATER_CONTACT_FOAM, water_contact_foam), off_bank);
	float foam_opacity = clamp(max(contact * contact_gain, surf) * foam_strength, 0.0, 1.0);
	vec3 foam_color = region_color(region, LOOK_BORDER_COLOR, border_color);

	if (ember_water_diagnostic == DIAGNOSTIC_CONSTANT) {
		ALBEDO = vec3(0.65, 0.06, 0.84);
	} else if (ember_water_diagnostic == DIAGNOSTIC_DEPTH_VISIBILITY) {
		ALBEDO = vec3(transmission);
	} else if (ember_water_diagnostic == DIAGNOSTIC_SCREEN_DEPTH) {
		ALBEDO = vec3(clamp((raw_surface.z - raw_bottom.z) / 22.0, 0.0, 1.0));
	} else {
		ALBEDO = mix(water_color, foam_color, foam_opacity);
	}
	METALLIC = metallic;
	ROUGHNESS = roughness;
	SPECULAR = 0.26 * shore_finish;
	NORMAL = surface_normal;
	// Keep the sky contribution in the shared reflection above.
	RADIANCE = vec4(0.0, 0.0, 0.0, 1.0);
	float glint_size = ember_drawn_sun_glints ? mix(0.0015, 0.013, coverage) : mix(0.045, 0.19, coverage);
	float cutoff = (1.0 - glint_size) * (1.0 - glint_size);
	float edge = glint_size * mix(0.07, 0.93, region_value(region, LOOK_WATER_GLINT_EDGE_SOFTNESS, water_glint_edge_softness));
	glint_profile = vec2(cutoff, edge);
	glint_gain = mix(1.0, shore_finish, region_value(region, LOOK_WATER_GLINT_SHORE_FADE, water_glint_shore_fade))
		* (ember_drawn_sun_glints ? 1.0 : 0.16);
	glint_gain *= water_sky_visibility * (1.0 - foam_opacity);
	if (water_cloud_active && region_value(region, LOOK_WATER_GLINT_STRENGTH, water_glint_strength) > 0.0
		&& dot(sky_ray, cloud_sun_direction) > cutoff - edge) {
		vec3 point = (vec3(vertex_uv.x, ember_water_y, vertex_uv.y) - cloud_origin) / cloud_unit;
		glint_gain *= 1.0 - cloud_daylight * cloud_sun_occlusion(point);
	}
	if (ember_river_wave_probe == 6) glint_gain = 0.0;
}

void light() {
	vec3 incoming = LIGHT_COLOR * ATTENUATION;
	DIFFUSE_LIGHT += incoming * max(dot(NORMAL, LIGHT), 0.0) * (1.0 - METALLIC) / PI;
	if (LIGHT_IS_DIRECTIONAL && regional_glint_strength > 0.0 && glint_gain > 0.0) {
		// The same reflected ray serves objects, clouds and the directional light.
		float cutoff = glint_profile.x;
		float edge = glint_profile.y;
		float highlight = smoothstep(cutoff - edge, cutoff + edge, dot(reflected_view_ray, LIGHT));
		DIFFUSE_LIGHT += incoming * regional_glint_tint * cutoff * highlight * glint_gain * regional_glint_strength;
	}
}
