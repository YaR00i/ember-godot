// GodotSSRWater, Marcel B. (MIT). See LICENSE.md and water.gdshader.
shader_type spatial;

render_mode depth_draw_always, specular_disabled;

const float EPSILON = 1e-5;
const int SEA_REGION = 1;
const int RIVERS_REGION = 3;
const int LAKE_REGION = 4;

#include "res://world_look/ember_surface_wave_pattern.gdshaderinc"
#include "res://world_look/ember_wind_ripples.gdshaderinc"
#include "res://world_look/ember_swash.gdshaderinc"

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_nearest;
uniform sampler2D SCATTER_SCREEN_TEXTURE : hint_screen_texture, filter_linear;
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
uniform sampler2D ember_floor : filter_linear, repeat_disable;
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
#include "res://world_look/ember_water_contact_film.gdshaderinc"
#include "res://shaders/ember_water_object_distance.gdshaderinc"
uniform vec4 object_contact_bounds;
uniform sampler2D ember_wall_contacts : filter_linear, repeat_disable;
uniform vec4 ember_wall_frame;
#include "res://world_look/ember_step_ripples.gdshaderinc"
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
varying float swash_lift;
varying vec2 crest_glint;
varying vec3 water_diffuse_normal;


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

vec3 ember_bottom_light(vec2 world_xz, vec3 bed, float travel, vec2 moving_focus,
		vec2 flow, vec2 ray_slope, float ray_divergence, float clock) {
	if (!runoff_caustics || runoff_sun_strength <= 0.0 || ember_body_depth >= 2.8) return vec3(0.0);
	float depth_at_bed = ember_water_y - bed.y;
	float distance_to_bed = length(bed.xz - world_xz);
	if (depth_at_bed <= 0.001 || depth_at_bed >= 2.5 || distance_to_bed >= 5.0) return vec3(0.0);
	float caustic_light;
	if (ember_scatter_stock_optics) {
		vec2 still_ray = runoff_sun_ray_slope(vec3(0.0, 1.0, 0.0));
		vec2 bend = (ray_slope - still_ray) * 0.86 * min(depth_at_bed, 1.65);
		bend *= 0.23 / max(length(bend), 0.23);
		vec2 projected = bed.xz - still_ray * (min(depth_at_bed, 1.65) * 0.28) - bend;
		vec2 light = runoff_crossing_caustics(projected, flow, clock);
		float focusing = clamp(1.0 - ray_divergence * depth_at_bed * 0.17, 0.75, 1.30);
		caustic_light = (0.008 + 0.315 * light.x + 0.165 * light.y + 0.11 * min(light.x, light.y)) * focusing;
	} else {
		vec2 caustic_uv = runoff_caustic_uv(bed.xz);
		float projection_depth = max(0.0, textureLod(runoff_caustic_field, caustic_uv, 0.0).r - bed.y);
		float focus = runoff_caustic_map(bed, caustic_uv, projection_depth, moving_focus);
		caustic_light = 0.024 + focus * 0.061 + smoothstep(0.82, 0.99, focus) * 0.095;
	}
	float falloff = smoothstep(0.012, 0.12, depth_at_bed) * (1.0 - smoothstep(0.4, 2.5, depth_at_bed));
	float near_bottom = (1.0 - smoothstep(0.18, 2.5, depth_at_bed)) * (1.0 - smoothstep(3.0, 5.0, distance_to_bed));
	if (ember_scatter_stock_optics) {
		falloff = smoothstep(0.012, 0.11, depth_at_bed) * (1.0 - smoothstep(0.62, 2.5, depth_at_bed));
	}
	float optical_depth = travel / runoff_optics_visibility;
	vec3 transmission = exp(-vec3(3.4, 1.8, 1.15) * optical_depth);
	return runoff_sun * transmission * caustic_light * falloff * near_bottom * runoff_sun_strength;
}

varying vec2 vertex_uv;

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
		pattern = ember_scatter_stock_optics ? ember_ocean_wave(world_xz, wave_time, sea_motion).x : wave_pattern(world_xz, wave_time, sea_motion) * sea_motion.x;
	} else {
		vec4 motion = ember_region_motion[region * 4];
		if (ember_scatter_stock_optics && region == 4) {
			pattern = ember_calm_wave(world_xz, wave_time, motion).x;
		} else {
			pattern = wave_pattern(world_xz, wave_time, motion) * motion.x;
		}
		if (sea_blend > 0.0) {
			float sea_pattern = ember_scatter_stock_optics ? ember_ocean_wave(world_xz, wave_time, sea_motion).x : wave_pattern(world_xz, wave_time, sea_motion) * sea_motion.x;
			pattern = mix(pattern, sea_pattern, sea_blend);
		}
	}
	return level.x + pattern * wave_amplitude(level.w, level.z) * sea_mesh_fade;
}

vec4 watercourse_wave(vec4 level, vec2 world_xz, vec2 camera_xz, vec4 field, int region) {
	if (!ember_scatter_stock_optics || !ember_runoff_is_watercourse(region) || level.w >= 0.98 || level.z <= 0.10) {
		return vec4(0.0);
	}
	float coverage = length(field.ba);
	if (coverage <= 0.015) return vec4(0.0);
	float station = field.g / coverage;
	float clock = wave_clock();
	vec3 current_wave = ember_watercourse_swell(world_xz, station, field.ba / coverage, clock,
		ember_region_motion[RIVERS_REGION * 4], ember_region_motion[region * 4].x, ember_region_motion[RIVERS_REGION * 4 + 1].w);
	float lake_mix = ember_course_lake_mix(world_xz, station, ember_lake_bounds);
	float inland = 1.0 - smoothstep(0.55, 0.98, level.w);
	float depth = smoothstep(0.10, 0.70, level.z);
	float sea_mesh_fade = 1.0 - smoothstep(23.0, 53.0, length(camera_xz - world_xz)) * level.w;
	vec3 wave = current_wave * wave_amplitude(level.w, 1.0) * depth * smoothstep(0.015, 0.26, coverage);
	if (lake_mix > 0.0) {
		vec3 lake = ember_calm_wave(world_xz, clock, ember_region_motion[LAKE_REGION * 4]);
		wave = mix(wave, lake * wave_amplitude(level.w, level.z), lake_mix);
	}
	return vec4(wave * inland * sea_mesh_fade, lake_mix * inland);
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
	ivec2 floor_cell = ivec2(clamp(floor(UV * field_size), vec2(0.0), field_size - vec2(1.0)));
	if (level.y > 0.0 && level.w < 0.99 && texelFetch(ember_floor, floor_cell, 0).b <= 0.0) {
		ember_current = textureLod(ember_flow, UV, 0.0).gb;
	}
	vertex_uv = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	vec2 camera_xz = CAMERA_POSITION_WORLD.xz;
	int region = water_region(UV, vertex_uv, level.x, level.w);
	bool filter_river = ember_river_wave_filter || ember_river_wave_probe == 1;
	vec4 course = (filter_river || (ember_scatter_stock_optics && ember_runoff_is_watercourse(region)))
		? textureLod(ember_river_optics_mask, UV, 0.0) : vec4(0.0);
	float river = filter_river ? course.r : 0.0;
	float height = surface_height(level, vertex_uv, camera_xz, region);
	vec4 course_wave = watercourse_wave(level, vertex_uv, camera_xz, course, region);
	float crest = mix(height, level.x, course_wave.w) + course_wave.x;
	ember_wave_displacement = crest - level.x;
	swash_lift = 0.0;
	if (ember_scatter_stock_optics && ember_water_diagnostic == 0) {
		bool lake = region == 4;
		float datum = lake ? ember_lake_level : ember_sea;
		float backing = lake ? smoothstep(-0.29, -0.03, level.y) : shore_support;
		if ((region == SEA_REGION || lake) && backing > 0.0 && abs(level.x - datum) < 0.44 && level.y < 1.05) {
			float reference_depth = datum - textureLod(ember_floor, UV, 0.0).r;
			float exposure = backing * (1.0 - smoothstep(0.28, 0.86, abs(reference_depth)));
			vec2 rise = ember_swash_rise(ember_floor, UV, 1.0 / field_size);
			exposure *= 1.0 - smoothstep(0.24, 0.68, length(rise));
			float excursion = ember_swash(vertex_uv, wave_clock(), reference_depth,
				ember_region_motion[region * 4], lake, rise, ember_cell).x;
			// Limit the sharp tips where a dry triangle meets a backed
			// seawater cell. The fine shore map clips the continuous sheet.
			float supported = smoothstep(-0.25, -0.02, level.y);
			swash_lift = excursion * exposure * mix(0.65, 1.0, supported);
		}
	}
	VERTEX.y = ember_water_diagnostic == DIAGNOSTIC_STATIC_MESH ? level.x : crest + swash_lift;
	// Use the derivative of the same roll that displaces the mesh. The flow
	// texture and the finite differences below supply the remaining detail.
	vec2 slope = vec2(
		water_slope(UV, vertex_uv, vec2(1.0, 0.0), field_size, level, height, camera_xz, river, region),
		water_slope(UV, vertex_uv, vec2(0.0, 1.0), field_size, level, height, camera_xz, river, region)) + course_wave.yz;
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

vec4 trace_ssr(vec3 view_position, vec3 normal_view, vec3 ray, mat4 proj_m, mat4 inv_proj_m,
		float softness, mat4 inv_view_m, float water_y, bool reject_submerged_hits) {
	if (ssr_max_travel <= EPSILON) return vec4(-1.0);
	vec3 position = view_position + normal_view * 0.055;
	vec2 previous_uv = get_uv_from_view_position(position, proj_m);
	float previous_gap = -1.0;
	float previous_scene_z = 0.0;
	bool previous_valid = false;
	float stride = reject_submerged_hits ? max(ssr_resolution, 0.75) : ssr_resolution;
	float ray_limit = reject_submerged_hits ? min(ssr_max_travel, 16.0) : ssr_max_travel;
	for (float travel = stride; travel <= ray_limit; travel += stride) {
		position += ray * stride;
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
					* (1.0 - smoothstep(ray_limit * 0.48, ray_limit, travel));
				if (reject_submerged_hits) {
					float hit_depth = texture(DEPTH_TEXTURE, hit_uv).x;
					if (hit_depth <= EPSILON) return vec4(-1.0);
					vec3 hit_view = get_view_position_from_uv(hit_uv, hit_depth, inv_proj_m);
					float hit_y = (inv_view_m * vec4(hit_view, 1.0)).y;
					float continuity = 1.0 - smoothstep(stride * 1.22, stride * 2.4, abs(scene_z - previous_scene_z));
					fade *= smoothstep(0.035, 0.34, hit_y - water_y) * continuity;
				}
				vec3 reflected = texture(SCREEN_TEXTURE, hit_uv).rgb;
				if (softness > 0.0) {
					vec2 spread = softness * 4.0 / vec2(textureSize(SCREEN_TEXTURE, 0));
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

vec4 get_ssr_color(vec3 view_position, vec3 normal_view, vec3 ray, mat4 proj_m, mat4 inv_proj_m) {
	if (ember_scatter_stock_optics || ssr_mix_strength <= EPSILON) return vec4(-1.0);
	return trace_ssr(view_position, normal_view, ray, proj_m, inv_proj_m,
		water_reflection_softness, mat4(1.0), 0.0, false);
}

vec2 get_refracted_uv(vec2 raw_screen_uv, vec3 raw_bottom, vec3 view, vec3 normal, mat4 proj_m, float strength)
{
		float screen_center_distance = clamp(abs(length(raw_screen_uv - vec2(0.5, 0.5))) * 2.0, 0.0, 1.0);
		float refraction_intensity_deglitched = mix(1.0 - strength, 1.0, screen_center_distance);
		vec3 refraction_position_view_space = raw_bottom + normalize(refract(view, -normal, refraction_intensity_deglitched));
		vec2 refraction_uv = get_uv_from_view_position(refraction_position_view_space, proj_m);
		return refraction_uv;
}

// Bend relative to a flat interface, so a change of viewing angle does not
// scroll the whole scene behind the water. Use a horizontal bed-plane offset.
vec2 scatter_refracted_uv(vec2 at, vec3 bed, vec3 viewer, vec3 up, vec3 surface_normal,
		float depth, float strength, mat4 projection) {
	vec3 incident = -viewer;
	vec3 normal = normalize(mix(up, surface_normal, 0.79));
	vec3 flat_ray = refract(incident, up, 0.75);
	vec3 wave_ray = refract(incident, normal, 0.75);
	vec3 slide = wave_ray / max(0.25, -dot(wave_ray, up)) - flat_ray / max(0.25, -dot(flat_ray, up));
	float clarity = smoothstep(0.025, 0.20, depth) * smoothstep(0.07, 0.38, dot(viewer, up));
	float path = min(depth, 2.4) * clamp(strength / 0.16, 0.0, 3.8) * 1.64 * clarity;
	vec2 offset = get_uv_from_view_position(bed + slide * path, projection) - at;
	float limit = mix(0.006, 0.018, smoothstep(0.12, 0.85, depth));
	float edge = min(min(at.x, 1.0 - at.x), min(at.y, 1.0 - at.y));
	return at + offset * min(1.0, limit / max(length(offset), 0.00001)) * smoothstep(0.003, 0.040, edge);
}

float scatter_refraction_support(vec3 surface, vec3 original_bed, vec3 candidate, vec3 up, float depth) {
	vec3 across = candidate - original_bed;
	float land_clearance = smoothstep(0.025, 0.095, dot(surface - candidate, up));
	float view_clearance = smoothstep(0.028, 0.09, surface.z - candidate.z);
	float comparable_height = 1.0 - smoothstep(0.11, 0.24 + depth * 0.20, abs(dot(across, up)));
	float step_limit = 0.22 + min(depth, 2.4) * 0.38;
	float comparable_view_depth = 1.0 - smoothstep(step_limit, step_limit * 2.3, abs(across.z));
	return land_clearance * view_clearance * comparable_height * comparable_view_depth;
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

vec2 ember_surface_gradient(vec2 dx, vec2 dy, vec2 rates) {
	float determinant = dx.x * dy.y - dx.y * dy.x;
	if (abs(determinant) < 0.00000001) return vec2(0.0);
	return vec2(dy.y * rates.x - dx.y * rates.y,
		dx.x * rates.y - dy.x * rates.x) / determinant;
}

float ember_wall_clearance(vec2 world, float water_height, float channel) {
	if (channel < 0.03 || ember_wall_frame.z <= 0.0) return 1000.0;
	vec2 address = (world - ember_wall_frame.xy) * ember_wall_frame.zw;
	if (any(lessThan(address, vec2(0.0))) || any(greaterThan(address, vec2(1.0)))) return 1000.0;
	vec2 wall = textureLod(ember_wall_contacts, address, 0.0).ba;
	if (wall.y < -10.0) {
		// Near the ends of the wall, do not mix the empty cells into a
		// valid shoreline sample.
		ivec2 size = textureSize(ember_wall_contacts, 0);
		ivec2 pixel = min(ivec2(address * vec2(size)), size - ivec2(1));
		wall = texelFetch(ember_wall_contacts, pixel, 0).ba;
	}
	if (wall.y <= water_height + 0.004 || wall.x < -0.065) return 1000.0;
	return max(wall.x, 0.0);
}

float ember_opaque_contact(vec3 delta, vec3 hit, float width, float local_depth) {
	if (delta.y > 0.018 || -delta.y > width * 1.7 || length(delta.xz) > width * 2.8) return 1000.0;
	// The separate bed field distinguishes a submerged ground surface
	// from an opaque wall or a prop that intersects the water surface.
	float solid = smoothstep(0.06, 0.22, local_depth);
	if (shore_detail_enabled) {
		vec2 size = vec2(textureSize(shore_detail_ground, 0));
		vec4 page = runoff_shore_address(hit.xz, size);
		if (page.z > 0.0) {
			float ground = textureLod(shore_detail_ground, page.xy, 0.0).r;
			solid = smoothstep(0.024, 0.125, hit.y - ground);
		}
	}
	float clearance = max(length(delta.xz), -delta.y * 1.43);
	return mix(1000.0, clearance, step(0.51, solid));
}

void fragment() {
	float wet_depth = ember_visible_depth(vertex_uv) + swash_lift;
	vec2 swash_slope = vec2(0.0);
	float bank_grade = 0.0;
	float pixel_span = 0.0;
	float ripple_pixel = 0.0;
	if (ember_scatter_stock_optics) {
		vec2 dx = dFdx(vertex_uv);
		vec2 dy = dFdy(vertex_uv);
		pixel_span = min(0.075, (length(dx) + length(dy)) * 0.35);
		ripple_pixel = max(length(dx), length(dy));
		swash_slope = ember_surface_gradient(dx, dy, vec2(dFdx(swash_lift), dFdy(swash_lift)));
		swash_slope *= min(1.0, 0.28 / max(length(swash_slope), 0.001));
		bank_grade = length(ember_surface_gradient(dx, dy, vec2(dFdx(wet_depth), dFdy(wet_depth))));
	}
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
	float marine = ember_scatter_marine(ember_sea_weight, coast);
	float coast_depth = smoothstep(0.015, 0.60, wet_depth);
	int region = water_region(UV, vertex_uv, ember_water_y, ember_sea_weight);
	float course_surface = ember_runoff_is_watercourse(region) ? 1.0 - smoothstep(0.35, 0.85, marine) : 0.0;
	regional_glint_strength = region_value(region, LOOK_WATER_GLINT_STRENGTH, water_glint_strength);
	regional_glint_tint = region_color(region, LOOK_WATER_GLINT_TINT, water_glint_tint);
	vec4 detail = ember_region_motion[region * 4 + 1];
	vec4 motion_var = ember_region_motion[region * 4 + 2];
	if (marine > 0.0) {
		vec4 sea_motion = ember_region_motion[SEA_REGION * 4];
		float amplitude = wave_amplitude(ember_sea_weight, mix(ember_body_depth, wet_depth, coast));
		vec3 wave;
		if (ember_scatter_stock_optics) {
			wave = ember_ocean_wave(vertex_uv, wave_time, sea_motion);
		} else {
			float swell = wave_pattern(vertex_uv, wave_time, sea_motion);
			const float sample_distance = 0.45;
			vec2 ahead = vec2(wave_pattern(vertex_uv + vec2(sample_distance, 0.0), wave_time, sea_motion),
				wave_pattern(vertex_uv + vec2(0.0, sample_distance), wave_time, sea_motion));
			wave = vec3(swell, (ahead - swell) / sample_distance) * sea_motion.x;
		}
		float far_swell = ember_scatter_stock_optics ? 1.0 - 0.58 * smoothstep(44.0, 121.0, -raw_surface.z) : 1.0;
		vec2 slope = wave.yz * (amplitude * far_swell);
		vec3 swell_normal = mat3(VIEW_MATRIX) * normalize(vec3(-slope.x, 1.0, -slope.y));
		wave_normal_view = normalize(mix(wave_normal_view, swell_normal, marine));
		crest_height = mix(crest_height, wave.x * amplitude, marine);
	} else if (ember_scatter_stock_optics && region == 4) {
		vec3 wave = ember_calm_wave(vertex_uv, wave_time, ember_region_motion[region * 4]);
		float amplitude = wave_amplitude(0.0, ember_body_depth);
		vec2 tilt = wave.yz * amplitude;
		wave_normal_view = mat3(VIEW_MATRIX) * normalize(vec3(-tilt.x, 1.0, -tilt.y));
		crest_height = wave.x * amplitude;
	}
	if (ember_scatter_stock_optics) {
		vec3 shore_tilt = mat3(VIEW_MATRIX) * vec3(-swash_slope.x, 0.0, -swash_slope.y);
		float roll = smoothstep(0.025, 0.12, length(swash_slope)) * (1.0 - smoothstep(0.22, 1.15, wet_depth));
		wave_normal_view = normalize(mix(wave_normal_view, world_up_view, roll * 0.68) + shore_tilt);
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
	vec3 texture_normal = vec3(0.0, 0.0, 1.0);
	if (!ember_scatter_stock_optics) {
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
		texture_normal = normalize(mix(normal_a, normal_b, phase_blend) * 2.0 - 1.0);
	}
	vec2 scatter_flow = vec2(0.0);
	float scatter_channel = 0.0;
	vec3 wind_ripple = vec3(0.0);
	float wind_mask = 0.0;
	if (ember_scatter_water_look) {
		scatter_channel = ember_scatter_channel(river, ember_sea_weight, marine);
		vec2 wind = ember_scatter_rotate(wave_move_direction_a, ember_region_motion[region * 4].z);
		scatter_flow = ember_scatter_flow(ember_current, heading, wind, marine, scatter_channel, detail.w);
		scatter_flow = ember_scatter_rotate(scatter_flow, motion_var.x);
		if (ember_scatter_stock_optics) {
			float speed = length(scatter_flow);
			float flow_influence = scatter_channel * smoothstep(0.03, 0.34, speed);
			wind_mask = 1.0 - smoothstep(0.10, 0.86, flow_influence);
			float ripple_range = 1.0 - smoothstep(22.0, 65.0, -raw_surface.z);
			if (wind_mask * ripple_range > 0.001 && motion_var.y > 0.0) {
				float time = wave_time * detail.y * detail.z;
				vec2 breeze = normalize(wind + vec2(0.0001, 0.0));
				wind_ripple = ember_wind_ripples(vertex_uv, breeze, time, ripple_pixel) * (motion_var.y * ripple_range);
			}
			if (wind_mask < 0.999) {
				float clock = wave_time * detail.y * detail.z;
				texture_normal = ember_scatter_current_normal(vertex_uv, scatter_flow, clock,
					smoothstep(0.65, 2.6, speed));
			}
			if (wind_mask > 0.0) {
				vec3 standing_ripple = normalize(vec3(-wind_ripple.yz * 1.16, 1.0));
				texture_normal = normalize(mix(texture_normal, standing_ripple, wind_mask));
			}
		} else {
			const float period = 2.35;
			float phase = fract(wave_time / period);
			float other = fract(phase + 0.5);
			vec2 sample_a = (vertex_uv - scatter_flow * phase * period) * 0.24;
			vec2 sample_b = (vertex_uv - scatter_flow * other * period) * 0.24;
			vec3 low = texture(surface_normals_a, sample_a).xyz;
			vec3 low_b = texture(surface_normals_a, sample_b).xyz;
			vec3 high = texture(surface_normals_b, sample_a * 2.7 + vec2(0.63, 0.17)).xyz;
			vec3 high_b = texture(surface_normals_b, sample_b * 2.7 + vec2(0.63, 0.17)).xyz;
			float weight = abs(2.0 * phase - 1.0);
			vec3 moving = mix(mix(low, high, 0.35), mix(low_b, high_b, 0.35), weight);
			texture_normal = normalize(mix(texture_normal, moving * 2.0 - 1.0, mix(0.38, 0.74, scatter_channel)));
		}
	}
	float ripple_weight = mix(surface_texture_roughness, 0.32, float(ember_drawn_sun_glints));
	ripple_weight *= smoothstep(0.035, 0.24, wet_depth) * (1.0 - 0.4 * max(stable_flow, river_profile));
	ripple_weight *= mix(1.0, coast_depth, coast) * detail.x;
	if (ember_scatter_stock_optics) {
		float moving_strength = mix(0.55, 0.73, scatter_channel);
		moving_strength *= 1.0 - 0.31 * course_surface;
		moving_strength *= detail.x * smoothstep(0.028, 0.23, wet_depth);
		moving_strength *= 1.0 - 0.68 * smoothstep(0.10, 0.58, ripple_pixel);
		ripple_weight = clamp(moving_strength, 0.0, 0.93);
	} else if (ember_scatter_water_look) {
		ripple_weight = mix(ripple_weight,
			max(ripple_weight, 0.32 * smoothstep(0.04, 0.24, wet_depth)), scatter_channel);
	}
	if (ember_river_wave_probe == 2) ripple_weight = 0.0;
	vec3 surface_normal = normalize(mix(wave_normal_view, ripple_to_view * texture_normal, ripple_weight));
	vec4 step_ripple = vec4(0.0);
	if (ember_scatter_stock_optics && wet_depth > 0.012 && ember_water_diagnostic == 0) {
		step_ripple = ember_step_wave(vertex_uv, ember_surface_time);
		float wet_support = smoothstep(0.012, 0.09, wet_depth);
		float scatter_wave = smoothstep(0.02, 0.29, length(step_ripple.xy)) * wet_support;
		surface_normal = normalize(mix(surface_normal, wave_normal_view, scatter_wave * 0.62)
			+ mat3(VIEW_MATRIX) * vec3(-step_ripple.x, 0.0, -step_ripple.y) * wet_support);
		step_ripple.z *= wet_support;
	}
	vec2 refraction_uv = SCREEN_UV;
	vec3 bottom_view = raw_bottom;
	float refraction_strength = region_value(region, LOOK_REFRACTION_INTENSITY, refraction_intensity);
	if (ember_scatter_stock_optics) refraction_strength *= mix(1.0, 1.32, scatter_channel);
	if (ember_river_wave_probe != 3 && refraction_strength > 0.0 && screen_depth_raw > EPSILON) {
		if (ember_scatter_stock_optics) {
			float column = min(wet_depth, dot(raw_surface - raw_bottom, world_up_view));
			float reach = mix(13.0, 23.0, scatter_channel);
			if (column > 0.025 && raw_travel < reach) {
				float range_fade = 1.0 - smoothstep(mix(7.0, 12.0, scatter_channel), reach, raw_travel);
				vec2 bent_uv = scatter_refracted_uv(SCREEN_UV, raw_bottom, VIEW, world_up_view,
					surface_normal, column, refraction_strength * range_fade, PROJECTION_MATRIX);
				if (is_within_screen_boundaries(bent_uv)) {
					float encoded = texture(DEPTH_TEXTURE, bent_uv).x;
					if (encoded > EPSILON) {
						vec3 candidate = get_view_position_from_uv(bent_uv, encoded, INV_PROJECTION_MATRIX);
						float support = scatter_refraction_support(raw_surface, raw_bottom, candidate, world_up_view, column);
						if (support > 0.99) {
							refraction_uv = bent_uv;
							bottom_view = candidate;
						} else {
							// The longer bend reaches a nearby silhouette. Test the reduced
							// displacement before reusing its color or depth.
							vec2 reduced_uv = mix(SCREEN_UV, bent_uv, mix(0.27, 0.95, support));
							float reduced_depth = texture(DEPTH_TEXTURE, reduced_uv).x;
							if (reduced_depth > EPSILON) {
								vec3 reduced_bed = get_view_position_from_uv(reduced_uv, reduced_depth, INV_PROJECTION_MATRIX);
								if (scatter_refraction_support(raw_surface, raw_bottom, reduced_bed, world_up_view, column) > 0.85) {
									refraction_uv = reduced_uv;
									bottom_view = reduced_bed;
								}
							}
						}
					}
				}
			}
		} else {
			float river_optics = ember_river_demo_optics ? max(river_mask, river_profile) : 0.0;
			float stable_river = river_optics * (1.0 - smoothstep(0.01, 0.28, length(step_ripple.xy)));
			vec3 refraction_normal = normalize(mix(world_up_view, mix(surface_normal, wave_normal_view, stable_river), 0.67));
			float lake_style = ember_lake_refraction ? lake_style_weight(vertex_uv, river_mask) : 0.0;
			vec2 bent_uv = get_refracted_uv(SCREEN_UV, raw_bottom, VIEW, refraction_normal, PROJECTION_MATRIX, refraction_strength);
			bent_uv = SCREEN_UV + clamp(bent_uv - SCREEN_UV, vec2(-0.012), vec2(0.012));
			if (lake_style > 0.0 && ember_river_wave_probe != 7) {
				// Compare the bent ray to a calm surface. Ripples displace the
				// picture below the water without shifting the entire lake.
				vec3 delta_ray = refract(-VIEW, surface_normal, 0.75) - refract(-VIEW, world_up_view, 0.75);
				float travel_to_bed = min(raw_travel, 2.2);
				float bend_strength = 2.4 * clamp(refraction_strength / 0.16, 0.0, 3.0);
				vec2 shifted_uv = get_uv_from_view_position(raw_bottom + delta_ray * travel_to_bed * bend_strength, PROJECTION_MATRIX);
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
	}

	float travel = length(raw_surface - bottom_view);
	float distance_m = travel / water_light_unit;
	float depth_blend = clamp((distance_m - region_value(region, LOOK_WATER_COLOR_START_M, water_color_start_m))
		/ max(region_value(region, LOOK_MAX_VISIBLE_DEPTH, max_visible_depth) - region_value(region, LOOK_WATER_COLOR_START_M, water_color_start_m), 0.01), 0.0, 1.0);
	float clarity = 1.0 - mix(depth_blend, smoothstep(0.0, 1.0, depth_blend), region_value(region, LOOK_WATER_COLOR_SOFTNESS, water_color_softness));
	float transmission = region_value(region, LOOK_WATER_DENSITY, water_density) <= 0.0 ? 1.0 : pow(clarity, region_value(region, LOOK_WATER_DENSITY, water_density));
	vec3 screen_color = ember_scatter_stock_optics ? texture(SCATTER_SCREEN_TEXTURE, refraction_uv).rgb
		: texture(SCREEN_TEXTURE, refraction_uv).rgb;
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
	vec3 scatter_light = vec3(0.0);
	float course_join = 0.0;
	float scatter_distance = distance_m;
	vec3 bed = (INV_VIEW_MATRIX * vec4(bottom_view, 1.0)).xyz;
	float caustic_gain = region_value(region, LOOK_WATER_CAUSTIC_GAIN, water_caustic_gain);
	vec3 bottom_light = vec3(0.0);
	if (ember_scatter_stock_optics && runoff_caustics && ember_river_wave_probe != 4
			&& caustic_gain > 0.0 && runoff_sun_strength > 0.0 && ember_body_depth < 2.8) {
		vec3 real_normal = mat3(INV_VIEW_MATRIX) * surface_normal;
		vec2 sun_ray = runoff_sun_ray_slope(real_normal);
		vec2 dx = dFdx(vertex_uv);
		vec2 dy = dFdy(vertex_uv);
		vec2 ray_dx = dFdx(sun_ray);
		vec2 ray_dy = dFdy(sun_ray);
		float convergence = ember_surface_gradient(dx, dy, vec2(ray_dx.x, ray_dy.x)).x
			+ ember_surface_gradient(dx, dy, vec2(ray_dx.y, ray_dy.y)).y;
		vec2 caustic_current = ember_caustic_flow ? scatter_flow : vec2(0.0);
		bottom_light = ember_bottom_light(vertex_uv, bed, travel, vec2(0.0),
			caustic_current, sun_ray, convergence, wave_time) * caustic_gain;
	}
	if (ember_scatter_stock_optics) {
		float density = max(0.0, region_value(region, LOOK_WATER_DENSITY, water_density));
		float optical_depth = wet_depth;
		if (scatter_channel > 0.10 && wet_depth > 0.18 && marine < 0.75) {
			// Average the tone along the reach across changes in bed depth.
			// The actual surface and accepted refracted bed still use the solver.
			vec2 along = heading * (2.5 / ember_cell) / vec2(textureSize(ember_levels, 0));
			float upstream_depth = textureLod(ember_levels, UV - along, 0.0).y;
			float downstream_depth = textureLod(ember_levels, UV + along, 0.0).y;
			float wet_join = smoothstep(0.21, 0.58, min(upstream_depth, downstream_depth));
			float transition = smoothstep(0.12, 0.59, abs(upstream_depth - downstream_depth));
			float mean_depth = 0.5 * (upstream_depth + downstream_depth);
			course_join = wet_join * transition;
			optical_depth = mix(wet_depth, mean_depth, course_join * 0.90);
			float view_length = 1.0 / max(0.53, dot(world_up_view, VIEW));
			float steady_path = optical_depth * view_length / water_light_unit;
			scatter_distance = mix(distance_m, steady_path, course_join * 0.88);
		}
		float optical_path = max(scatter_distance, optical_depth * 1.42 / water_light_unit);
		vec3 through = ember_scatter_stock_transmission(optical_path, density, scatter_channel, marine);
		float depth_mix = smoothstep(0.03, mix(1.7, 3.8, marine), optical_depth);
		vec3 authored_tint = mix(region_color(region, LOOK_COLOR_SHALLOW, color_shallow),
			region_color(region, LOOK_COLOR_DEEP, color_deep), depth_mix);
		// Broad pigments keep a clean turquoise shelf and a deep blue body.
		// In the first shelf the real bed still supplies the local colors.
		float tint_start = region_value(region, LOOK_WATER_COLOR_START_M, water_color_start_m);
		float tint_span = region_value(region, LOOK_MAX_VISIBLE_DEPTH, max_visible_depth) - tint_start;
		float ramp_end = mix(1.65, 2.7, marine) * clamp(tint_span / 20.0, 0.10, 2.3);
		float pigment_depth = clamp((optical_depth - (0.09 + tint_start)) / max(ramp_end - 0.09, 0.04), 0.0, 1.0);
		float softness = region_value(region, LOOK_WATER_COLOR_SOFTNESS, water_color_softness);
		float shelf = mix(smoothstep(0.0, 1.0, pigment_depth), pigment_depth, softness * 0.45);
		vec3 teal = mix(vec3(0.005, 0.49, 0.39), vec3(0.004, 0.55, 0.51), marine);
		vec3 blue = mix(vec3(0.003, 0.088, 0.31), vec3(0.002, 0.071, 0.31), marine);
		float chroma = max(authored_tint.r, max(authored_tint.g, authored_tint.b))
			- min(authored_tint.r, min(authored_tint.g, authored_tint.b));
		float author_mix = 0.08 + 0.66 * smoothstep(0.095, 0.42, chroma);
		vec3 pigment = mix(mix(teal, blue, shelf), authored_tint, author_mix);
		vec2 layer_point = (INV_VIEW_MATRIX * vec4(bottom_view, 1.0)).xz;
		// A quiet pigment variation belongs to the underlying ground.
		// Moving light and refraction supply the underwater detail.
		float grain = texture(ember_scatter_foam_noise, layer_point * 0.22).r;
		float shading = mix(0.88, 1.09, smoothstep(0.27, 0.72, grain));
		pigment *= mix(shading, 1.0, smoothstep(1.35, 3.8, wet_depth));
		float light_pow = clamp(runoff_sun_strength * 0.45 + 0.50, 0.25, 1.0);
		float bottom_support = (1.0 - smoothstep(0.72, mix(2.45, 4.7, marine), optical_depth))
			* mix(0.40, 0.92, clarity_setting);
		vec3 bottom = screen_color * mix(vec3(0.31, 1.0, 0.94), vec3(0.10, 0.63, 1.0), shelf);
		// Retain the refracted bed detail while softening the jump from soil to masonry.
		const vec3 luminance = vec3(0.2126, 0.7152, 0.0722);
		vec3 join_bottom = pigment * clamp(dot(bottom, luminance) / max(0.03, dot(pigment, luminance)), 0.18, 1.8);
		bottom = mix(bottom, join_bottom, course_join * 0.62);
		float color_strength = mix(0.62, 1.0, shelf);
		water_color = pigment * color_strength * (0.62 + 0.38 * (1.0 - through));
		scatter_light = mix(pigment * color_strength * 0.34, bottom * mix(vec3(1.0), through, 0.47), bottom_support) * light_pow;
		scatter_light += bottom_light * mix(0.52, 1.0, bottom_support);
		// Use the same height as the surface for a modest light variation
		// when the bottom is out of sight and direct glints are off-axis.
		float lift_weight = 1.0 - smoothstep(0.11, 0.75, scatter_channel);
		lift_weight = max(lift_weight, 0.87 * course_surface);
		float lift_light = clamp(crest_height * mix(3.35, 0.64, marine), -0.19, 0.19);
		float visible_lift = 1.0 - 0.80 * marine * smoothstep(25.0, 93.0, -raw_surface.z);
		float body_light = 1.0 + lift_light * lift_weight * visible_lift;
		water_color *= body_light;
		scatter_light *= body_light;
	} else if (ember_scatter_water_look) {
		float optical_path = max(distance_m, wet_depth * 1.62);
		vec3 color = ember_scatter_water_color(screen_color, optical_path, scatter_channel, marine);
		water_color = mix(water_color, color, mix(mix(0.70, 0.97, scatter_channel), 0.66, marine));
	}
	if (region_value(region, LOOK_WATER_SCATTER_STRENGTH, water_scatter_strength) > 0.0) {
		vec3 light_dir = mat3(VIEW_MATRIX) * runoff_sun_direction;
		float towards_light = clamp(dot(-VIEW, light_dir), 0.0, 1.0);
		float scatter = 1.0 - exp(-scatter_distance / region_value(region, LOOK_WATER_SCATTER_RANGE_M, water_scatter_range_m));
		scatter *= mix(0.32, 1.0, towards_light) * smoothstep(0.01, 0.22, wet_depth);
		vec3 suspended = region_color(region, LOOK_WATER_SCATTER_COLOR, water_scatter_color);
		if (ember_scatter_stock_optics) {
			// Suspended light sees the same selective absorption as the
			// rest of the water, even when the light tint is neutral.
			suspended *= vec3(0.22, 0.83, 1.0);
		}
		water_color += suspended * runoff_sun * scatter * region_value(region, LOOK_WATER_SCATTER_STRENGTH, water_scatter_strength)
			* mix(0.12, 1.0, clamp(runoff_sun_strength, 0.0, 1.0)) * 0.38;
	}
	vec3 ray = reflect(-VIEW, surface_normal);
	reflected_view_ray = ray;
	vec4 reflection = get_ssr_color(raw_surface, surface_normal, ray, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
	float reflected_objects = region_value(region, LOOK_SSR_MIX_STRENGTH, ssr_mix_strength);
	float reflection_softness = region_value(region, LOOK_WATER_REFLECTION_SOFTNESS, water_reflection_softness);
	float object_support = (1.0 - marine) * (1.0 - smoothstep(15.0, 29.0, -raw_surface.z))
		* smoothstep(0.055, 0.25, wet_depth);
	if (ember_scatter_stock_optics && reflected_objects * object_support > 0.025 && ember_river_wave_probe != 5) {
		float bend = mix(0.42, 0.19, reflection_softness);
		vec3 stable_normal = normalize(mix(wave_normal_view, surface_normal, bend));
		vec3 stable_ray = reflect(-VIEW, stable_normal);
		reflection = trace_ssr(raw_surface, stable_normal, stable_ray, PROJECTION_MATRIX, INV_PROJECTION_MATRIX,
			max(0.38, reflection_softness), INV_VIEW_MATRIX, ember_water_y, true);
		reflection.a *= object_support;
	}
	float hit = ember_river_wave_probe == 5 ? 0.0 : max(reflection.a, 0.0);
	float grazing = 1.0 - clamp(dot(surface_normal, VIEW), 0.0, 1.0);
	float distant_water = marine * smoothstep(23.0, 68.0, -raw_surface.z);
	vec3 sky_reflected = ray;
	if (ember_scatter_stock_optics) {
		// Sky irradiance follows the average surface. Small facets still
		// bend nearby reflections, and their full tilt catches sunlight.
		float swell_response = mix(0.48, mix(0.18, 0.07, distant_water), marine);
		swell_response = mix(swell_response, 0.69, course_surface);
		float ripple_response = mix(0.23, mix(0.16, 0.04, distant_water), marine);
		vec3 sky_normal = normalize(world_up_view + (wave_normal_view - world_up_view) * swell_response
			+ (surface_normal - wave_normal_view) * ripple_response);
		sky_reflected = reflect(-VIEW, sky_normal);
	}
	vec3 sky_ray = mat3(INV_VIEW_MATRIX) * sky_reflected;
	float sky_elevation = clamp(sky_ray.y, 0.0, 1.0);
	float warm_horizon = smoothstep(0.10, 0.56, runoff_sky_horizon.r - runoff_sky_horizon.b);
	float sky_gradient = mix(sqrt(sky_elevation), smoothstep(0.04, 0.80, sky_elevation), warm_horizon);
	vec3 sky_color = mix(runoff_sky_horizon, runoff_sky_zenith, sky_gradient);
	float crest = smoothstep(-0.02, 0.08, crest_height);
	float glint_size_setting = region_value(region, LOOK_EMBER_GLINT_COVERAGE, ember_glint_coverage);
	float glint_crest_bias = region_value(region, LOOK_EMBER_GLINT_CREST_BIAS, ember_glint_crest_bias);
	float coverage = max(0.0, glint_size_setting - (1.0 - crest) * glint_crest_bias * 0.24);
	if (water_cloud_active && region_value(region, LOOK_WATER_CLOUD_REFLECTION, water_cloud_reflection) > 0.0 && hit < 0.99 && region_value(region, LOOK_WATER_SKY_REFLECTION, water_sky_reflection) > 0.0) {
		vec3 point = (vec3(vertex_uv.x, ember_water_y, vertex_uv.y) - cloud_origin) / cloud_unit;
		vec4 clouds = ember_cloud_sample(point, sky_ray, 2);
		float cloud_detail = region_value(region, LOOK_WATER_CLOUD_REFLECTION, water_cloud_reflection) * mix(1.0, 0.35, region_value(region, LOOK_WATER_REFLECTION_SOFTNESS, water_reflection_softness));
		float cloud_shape = ember_scatter_stock_optics ? smoothstep(0.08, 0.95, clouds.a) : clouds.a;
		if (ember_scatter_stock_optics) cloud_detail *= mix(0.84, 0.53, marine);
		sky_color = mix(sky_color, clouds.rgb, cloud_shape * cloud_detail);
	}
	sky_color = mix(water_sky_fog_color, sky_color, water_sky_visibility);
	float sky_amount = region_value(region, LOOK_WATER_SKY_REFLECTION, water_sky_reflection)
		+ warm_horizon * 0.72 * region_value(region, LOOK_WATER_SKY_REFLECTION, water_sky_reflection) * (1.0 - region_value(region, LOOK_WATER_SKY_REFLECTION, water_sky_reflection));
	float sky_weight = sky_amount * mix(1.0, mix(0.22, 1.0, grazing), region_value(region, LOOK_WATER_FRESNEL, water_fresnel));
	float shore_finish = mix(1.0, mix(0.18, 1.0, coast_depth), coast);
	sky_weight *= shore_finish;
	float object_weight = reflected_objects * mix(1.0, mix(0.35, 1.0, grazing), region_value(region, LOOK_WATER_FRESNEL, water_fresnel));
	if (ember_scatter_water_look && !ember_scatter_stock_optics) {
		// The same SSR hit, sky and cloud fallback as Ember. Near the bank
		// keep enough transmission to see through the foam and shallows.
		float reflection_rise = smoothstep(0.06, 0.87, grazing);
		sky_weight *= mix(0.43, 0.88, reflection_rise) * mix(1.0, 0.72, scatter_channel);
		object_weight = min(1.0, object_weight * mix(1.25, 1.64, reflection_rise));
	}
	if (ember_scatter_stock_optics) {
		float wide_angle = 1.0 - clamp(dot(world_up_view, VIEW), 0.0, 1.0);
		float sky_grazing = mix(grazing, wide_angle, mix(0.44, 0.84, marine));
		float fresnel = 0.025 + 0.975 * pow(sky_grazing, 4.5);
		float local_reflection = hit * object_weight * mix(0.64, 0.96, grazing) * (1.0 - 0.28 * course_join);
		float angular = region_value(region, LOOK_WATER_FRESNEL, water_fresnel);
		float sky_reflection = min(0.72, sky_amount * mix(0.56, 0.18 + 1.12 * fresnel, angular) * shore_finish);
		float reflectance = sky_reflection + (1.0 - sky_reflection) * local_reflection;
		water_color *= 1.0 - reflectance;
		scatter_light = mix(scatter_light, sky_color * mix(0.91, 1.12, marine) * mix(1.0, 0.74, distant_water), sky_reflection);
		scatter_light = mix(scatter_light, reflection.rgb * 0.88, local_reflection);
	} else {
		water_color += (sky_color - water_color) * (1.0 - hit) * sky_weight
			+ (reflection.rgb - water_color) * hit * object_weight;
	}
	if (!ember_scatter_stock_optics && ember_river_wave_probe != 4) {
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
		water_color += ember_bottom_light(vertex_uv, bed, raw_travel, moving_focus, vec2(0.0), vec2(0.0), 0.0, wave_time) * caustic_gain;
	}

	// The original SSR water marks intersections using unrefracted view
	// depth. One narrow threshold outlines the terrain and opaque objects.
	float gap = raw_surface.z - raw_bottom.z;
	float line_width = max(0.005, 0.10 * region_value(region, LOOK_WATER_FOAM_WIDTH, water_foam_width));
	float foam_strength = region_value(region, LOOK_WATER_FOAM_STRENGTH, water_foam_strength);
	vec4 foam_edge = ember_foam_profile(region, FOAM_EDGE);
	vec2 edge_birth = ember_foam_profile(region, FOAM_EDGE_AND_BIRTH).xy;
	float surf = 0.0;
	float river_edge = 0.0;
	if (ember_live_foam && foam_strength > 0.0) {
		// Channel strength controls drifting foam. The wet lip still follows the banks.
		float channel_fade = 1.0 - smoothstep(0.28, 0.88, channel);
		vec4 foam_look = ember_foam_profile(region, FOAM_VISIBILITY);
		float channel_amount = ember_foam_profile(region, FOAM_SOURCES).w;
		float transported = ember_transported_foam(vertex_uv, foam_look);
		river_edge = channel * (1.0 - smoothstep(0.10, 0.60, river_mask)) * foam_edge.x;
		line_width *= 1.0 + min(river_edge, 0.70);
		float lip = 0.0;
		float edge_join = 1.0 + 0.30 * edge_birth.y * transported;
		if (!ember_scatter_stock_optics && foam_edge.x > 0.0 && wet_depth < foam_edge.y * (1.0 + foam_edge.w) * edge_join) {
			float span = ember_foam_edge_depth(vertex_uv, ember_current, foam_edge);
			float motion = max(transported, smoothstep(0.12, 0.42, length(ember_current)) * 0.55);
			span *= edge_join;
			lip = foam_edge.x * ember_foam_edge_band(wet_depth, span, foam_edge.z);
			lip *= mix(1.0, 0.48 + 0.52 * motion, edge_birth.x);
		}
		float drift = ember_scatter_water_look ? transported : transported * mix(channel_fade, 1.0, channel_amount);
		if (ember_scatter_stock_optics) drift *= mix(1.0, 0.56, smoothstep(0.12, 0.75, river_mask));
		surf = drift + (1.0 - drift) * lip;
		if (ember_scatter_stock_optics && region == 4
				&& wet_depth < 1.28 && wet_depth > 0.002 && foam_edge.x > 0.0) {
			vec4 web = ember_foam_profile(region, FOAM_PATTERN);
			vec4 surf_profile = ember_region_motion[region * 4 + 3];
			float extent = ember_foam_profile(region, FOAM_BREAKER).w * surf_profile.y / 0.46;
			float reference_depth = ember_lake_level - textureLod(ember_floor, UV, 0.0).r;
			vec4 shore_motion = ember_region_motion[region * 4];
			vec2 grade = ember_swash_rise(ember_floor, UV, 1.0 / vec2(textureSize(ember_floor, 0)));
			vec3 phase = ember_swash(vertex_uv, wave_time, reference_depth, shore_motion, true, grade, ember_cell);
			float front = phase.y * (1.0 - smoothstep(0.10, 0.71, wet_depth));
			float joins = 1.0 - smoothstep(foam_edge.y * 0.45, foam_edge.y + 0.097, wet_depth);
			float scattering = (1.0 - smoothstep(extent * 0.92, extent * 5.1, wet_depth))
				* (1.0 - smoothstep(1.04, 1.28, wet_depth));
			float energy = ember_swash_foam_energy(front);
			float film = ember_swash_film(vertex_uv, web, surf_profile, motion_var.w, energy);
			float attached = mix(film, 0.94, joins * min(1.0, edge_birth.y));
			float fresh = attached * energy * scattering * edge_birth.y * 1.04 * surf_profile.x;
			// Old patches already contain their shape. Rerunning the stationary
			// pattern here splinters the film just as the backwash carries it away.
			surf = max(drift * min(1.0, surf_profile.x / 0.66), fresh);
		}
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
	// Capture derivatives outside of the regional and contact branches.
	float antialias = clamp(fwidth(gap) * 0.5 * motion_var.z, 0.001, min(0.018, line_width * 0.4));
	float contact = 0.0;
	if (ember_scatter_stock_optics && foam_strength > 0.0) {
		float width_setting = region_value(region, LOOK_WATER_FOAM_WIDTH, water_foam_width);
		float object_gain = region_value(region, LOOK_WATER_CONTACT_FOAM, water_contact_foam);
		float width = clamp(0.185 * width_setting * sqrt(max(foam_edge.y, 0.012) / 0.058), 0.058, 0.45);
		float shore_distance = wet_depth / clamp(bank_grade, 0.11, 1.8);
		float slope_weight = smoothstep(0.028, 0.12, bank_grade);
		float bank_growth = mix(1.0, 0.86 + 0.23 * smoothstep(-0.02, 0.11, swash_lift), edge_birth.x);
		if (foam_edge.x > 0.0) {
			float wall_distance = ember_wall_clearance(vertex_uv, ember_water_y, scatter_channel);
			float wall_support = 1.0 - smoothstep(width * 2.5, width * 3.2, wall_distance);
			bool sea_bank = region == SEA_REGION;
			float bank_support = max(slope_weight * (sea_bank ? 0.84 : 1.0), wall_support);
			bool swash_bank = region == SEA_REGION || region == 4;
			float stream_bank = swash_bank ? 0.0 : smoothstep(0.12, 0.64, scatter_channel) * (1.0 - wall_support);
			float bank_width = width * mix(1.0, 0.59, stream_bank) * (sea_bank ? 0.80 : 1.0);
			if (sea_bank) shore_distance = wet_depth / mix(0.21, clamp(bank_grade, 0.12, 0.67), 0.45);
			float secondary_arc = edge_birth.y * (swash_bank ? 0.0 : mix(1.0, 0.28, stream_bank));
			contact = ember_contact_film(min(shore_distance, wall_distance), bank_width, pixel_span, foam_edge.z, foam_edge.w,
				vertex_uv, wave_time, scatter_flow, swash_lift, secondary_arc)
				* min(foam_edge.x * mix(1.36, 1.04, stream_bank) * bank_support * bank_growth, 1.0);
		}
		if (object_gain > 0.0) {
			float solid_width = max(0.068, 0.162 * width_setting);
			float solid = 1000.0;
			bool near_object = object_shape_count > 0
				&& all(greaterThanEqual(vertex_uv, object_contact_bounds.xy))
				&& all(lessThanEqual(vertex_uv, object_contact_bounds.zw));
			if (near_object) {
				// Signed contact geometry is also visible behind a prop.
				// Just inside the section gets a small overlap so mesh sampling
				// and the rendered silhouette do not leave a dry-looking gap.
				float section = ember_water_object_distance(vertex_uv, 1.0, solid_width * 3.2);
				if (section >= -0.07) solid = max(0.0, section);
			}
			if (screen_depth_raw > EPSILON && gap >= 0.0 && gap <= solid_width * 2.8 && solid > solid_width) {
				vec3 delta = mat3(INV_VIEW_MATRIX) * (raw_bottom - raw_surface);
				vec3 opaque_hit = (INV_VIEW_MATRIX * vec4(raw_bottom, 1.0)).xyz;
				solid = min(solid, ember_opaque_contact(delta, opaque_hit, solid_width, wet_depth));
			}
			float outline = ember_contact_film(solid, solid_width, pixel_span, foam_edge.z, foam_edge.w,
				vertex_uv, wave_time, scatter_flow, ember_wave_displacement * 0.32, edge_birth.y);
			contact = max(contact, outline * object_gain * (1.0 - step_ripple.w));
		}
		float wake_foam = step_ripple.z * ember_foam_profile(region, FOAM_SOURCES).z * object_gain;
		surf = max(surf, wake_foam);
	} else if (!ember_scatter_stock_optics) {
		contact = float(screen_depth_raw > EPSILON && gap >= 0.0)
			* (1.0 - smoothstep(line_width - antialias, line_width + antialias, gap));
		float off_bank = smoothstep(0.11, 0.24, wet_depth);
		if (ember_live_foam && contact > 0.001) {
			// Test the opaque hit against the bed under that hit. At a grazing
			// angle the sand below the ray may be higher than the bed under the wave.
			float object_contact = off_bank;
			if (shore_detail_enabled) {
				vec3 hit_world = (INV_VIEW_MATRIX * vec4(raw_bottom, 1.0)).xyz;
				vec4 bed_page = runoff_shore_address(hit_world.xz, vec2(textureSize(shore_detail_ground, 0)));
				if (bed_page.z > 0.0) {
					float hit_bed = textureLod(shore_detail_ground, bed_page.xy, 0.0).r;
					float above_bed = hit_world.y - hit_bed;
					object_contact = smoothstep(0.025, 0.11, above_bed);
					float natural_bank = smoothstep(0.10, 0.65, river_mask) * (1.0 - smoothstep(0.12, 0.5, wet_depth));
					object_contact = mix(object_contact, smoothstep(0.20, 0.39, above_bed), natural_bank);
				}
			}
			contact *= object_contact;
		}
		float contact_gain = mix(1.0, region_value(region, LOOK_WATER_CONTACT_FOAM, water_contact_foam), off_bank);
		// At a steep wall the wet depth does not pass through a shallow lip.
		// Use the same bank strength on the opaque intersection there.
		contact = max(contact * contact_gain, contact * min(2.6 * river_edge, 1.4));
	}
	if (ember_scatter_water_look && !ember_scatter_stock_optics
			&& marine > 0.65 && foam_strength > 0.0 && crest_height > 0.06) {
		// The open-sea extension lies beyond the local history. Its crests
		// use the same material and the height of the actual rendered wave.
		float beyond_history = ember_live_foam
			? smoothstep(0.39, 0.51, length(vertex_uv - ember_foam_focus) / ember_foam_frame.z) : 1.0;
		float source = ember_foam_profile(region, FOAM_SOURCES).x;
		float breaker = smoothstep(0.06, 0.22, crest_height)
			* smoothstep(0.035, 0.24, length(wave_normal_view - world_up_view));
		float cover = clamp(beyond_history * breaker * source * 0.78, 0.0, 1.0);
		if (cover > 0.06) {
			vec4 pattern = ember_foam_profile(region, FOAM_PATTERN);
			float threads = ember_scatter_foam(vertex_uv, scatter_flow, wave_time, 0.0, cover, pattern);
			surf = max(surf, threads * smoothstep(0.06, 0.18, cover));
		}
	}
	float foam_opacity = clamp(max(contact, surf) * foam_strength, 0.0, 1.0);
	vec3 foam_color = region_color(region, LOOK_BORDER_COLOR, border_color);
	if (ember_scatter_stock_optics) {
		foam_color *= mix(vec3(0.70, 0.93, 1.0), vec3(0.97, 1.0, 1.0), smoothstep(0.23, 0.78, foam_opacity));
	}

	if (ember_water_diagnostic == DIAGNOSTIC_CONSTANT) {
		ALBEDO = vec3(0.65, 0.06, 0.84);
	} else if (ember_water_diagnostic == DIAGNOSTIC_DEPTH_VISIBILITY) {
		ALBEDO = vec3(transmission);
	} else if (ember_water_diagnostic == DIAGNOSTIC_SCREEN_DEPTH) {
		ALBEDO = vec3(clamp((raw_surface.z - raw_bottom.z) / 22.0, 0.0, 1.0));
	} else {
		ALBEDO = mix(water_color, foam_color, foam_opacity);
		if (ember_scatter_stock_optics) {
			// White bubbles scatter some sky light even under a nearby wall.
			float sky_brightness = (0.08 + 0.19 * clamp(runoff_sun_strength, 0.0, 1.0)) * water_sky_visibility;
			vec3 foam_sky = mix(runoff_sky_zenith, vec3(0.48), 0.43) * foam_color * sky_brightness;
			EMISSION = mix(scatter_light, foam_sky, foam_opacity);
		}
	}
	METALLIC = metallic;
	ROUGHNESS = mix(roughness, max(roughness, 0.82), foam_opacity);
	SPECULAR = 0.26 * shore_finish * (1.0 - 0.7 * foam_opacity);
	NORMAL = normalize(mix(surface_normal, wave_normal_view, foam_opacity));
	water_diffuse_normal = NORMAL;
	if (ember_scatter_stock_optics) {
		water_diffuse_normal = normalize(mix(NORMAL, world_up_view, mix(0.27, 0.54, marine)));
	}
	// Keep the sky contribution in the shared reflection above.
	RADIANCE = vec4(0.0, 0.0, 0.0, 1.0);
	float glint_size = ember_drawn_sun_glints ? mix(0.0015, 0.013, coverage) : mix(0.045, 0.19, coverage);
	float cutoff = (1.0 - glint_size) * (1.0 - glint_size);
	float edge = glint_size * mix(0.07, 0.93, region_value(region, LOOK_WATER_GLINT_EDGE_SOFTNESS, water_glint_edge_softness));
	glint_profile = vec2(cutoff, edge);
	crest_glint = vec2(0.0);
	if (ember_scatter_stock_optics) {
		float wind_crest = smoothstep(0.025, 0.13, wind_ripple.x);
		float slope = length(surface_normal - wave_normal_view);
		float ripple_crest = smoothstep(0.035, 0.26, slope);
		float crest_mask = max(max(wind_crest, ripple_crest) * (0.50 + 0.50 * crest), step_ripple.z);
		crest_mask = max(crest_mask, 0.64 * course_surface * smoothstep(0.014, 0.075, crest_height));
		crest_glint = vec2(mix(1.0, 0.32 + 0.68 * crest_mask, glint_crest_bias),
			clamp(length(fwidth(surface_normal)) * 0.29, 0.002, 0.058));
		glint_profile = vec2(mix(0.0065, 0.022, glint_size_setting),
			region_value(region, LOOK_WATER_GLINT_EDGE_SOFTNESS, water_glint_edge_softness));
	}
	glint_gain = mix(1.0, shore_finish, region_value(region, LOOK_WATER_GLINT_SHORE_FADE, water_glint_shore_fade))
		* (ember_drawn_sun_glints ? 1.0 : 0.16);
	glint_gain *= water_sky_visibility * (1.0 - foam_opacity);
	if (water_cloud_active && region_value(region, LOOK_WATER_GLINT_STRENGTH, water_glint_strength) > 0.0
		&& dot(sky_ray, cloud_sun_direction) > (ember_scatter_stock_optics ? 0.72 : cutoff - edge)) {
		vec3 point = (vec3(vertex_uv.x, ember_water_y, vertex_uv.y) - cloud_origin) / cloud_unit;
		glint_gain *= 1.0 - cloud_daylight * cloud_sun_occlusion(point);
	}
	if (ember_river_wave_probe == 6) glint_gain = 0.0;
}

void light() {
	vec3 incoming = LIGHT_COLOR * ATTENUATION;
	DIFFUSE_LIGHT += incoming * max(dot(water_diffuse_normal, LIGHT), 0.0) * (1.0 - METALLIC) / PI;
	if (LIGHT_IS_DIRECTIONAL && regional_glint_strength > 0.0 && glint_gain > 0.0) {
		float cosine = clamp(dot(reflected_view_ray, LIGHT), 0.0, 1.0);
		float cutoff = glint_profile.x;
		float edge = glint_profile.y;
		if (ember_scatter_stock_optics) {
			float width = cutoff * mix(0.70, 1.55, edge);
			float resolved_width = width + crest_glint.y * 0.24;
			float direct = exp2(-2.2 * (1.0 - cosine) / max(0.004, resolved_width));
			float softer = exp2(-1.5 * (1.0 - cosine) / max(0.012, width * 4.2));
			float sparkle = direct * crest_glint.x;
			float sun_fresnel = 0.39 + 0.61 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
			float lit = smoothstep(0.02, 0.26, dot(NORMAL, LIGHT));
			float reflected = (0.048 * softer + 0.61 * sparkle) * sun_fresnel;
			SPECULAR_LIGHT += incoming * regional_glint_tint * reflected * lit
				* (glint_gain * regional_glint_strength / PI);
		} else {
			float highlight = smoothstep(cutoff - edge, cutoff + edge, cosine);
			DIFFUSE_LIGHT += incoming * regional_glint_tint * cutoff * highlight * glint_gain * regional_glint_strength;
		}
	}
}
