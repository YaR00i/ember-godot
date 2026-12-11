shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D levels : filter_linear, repeat_disable;
uniform bool show_grid = false;
uniform bool show_crests = false;
uniform float sea_level = 0.0;
uniform float lattice_spacing = 0.5;
uniform float sea_blend_distance = 14.0;
uniform sampler2D shore_detail_ground : filter_linear, repeat_disable;
uniform bool shore_detail_enabled = false;
uniform vec3 runoff_normal_settings = vec3(1.0, 1.0, 1.0);
uniform vec2 runoff_ripple_wind = vec2(-1.0, 0.0);
uniform sampler2D runoff_floor_field : filter_nearest, repeat_disable;
uniform sampler2D runoff_surface_state : filter_nearest, repeat_disable;
uniform float runoff_sea_approach = 64.0;
uniform float runoff_wave_period = 6.0;
uniform float runoff_wave_amplitudes[6];
uniform float runoff_surface_time = 0.0;
uniform vec4 runoff_ripple_motion = vec4(0.0, 1.0, 0.0, 1.0);
uniform vec2 runoff_ripple_wave_motion[9];
uniform int runoff_ripple_pattern = 0;
uniform vec2 runoff_ripple_mix_sign = vec2(0.0, 1.0);
uniform vec4 runoff_ripple_cell_shape = vec4(1.0, 0.45, 1.0, 1.0);
uniform sampler2D runoff_ripple_slope_field : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float runoff_ripple_map_time = 0.0;
uniform vec3 runoff_normal_sun = vec3(-0.4, 0.67, 0.63);
uniform int normal_view = 0;
uniform bool runoff_thickness_view = false;
uniform bool runoff_show_fresnel = false;
uniform bool runoff_reflection_enabled = false;
uniform vec2 runoff_reflection_strength = vec2(0.82, 0.85);
uniform float runoff_reflection_roughness = 0.12;
uniform vec3 runoff_sky_horizon : source_color = vec3(0.74, 0.83, 0.92);
uniform vec3 runoff_sky_zenith : source_color = vec3(0.44, 0.65, 0.88);
uniform vec3 runoff_reflection_sun : source_color = vec3(1.0, 0.94, 0.76);
uniform float runoff_reflection_sun_energy = 1.0;
uniform bool runoff_aeration_enabled = false;
uniform bool runoff_show_aeration = false;
uniform float runoff_aeration_strength = 0.75;
#include "res://world_look/ember_runoff_shore.gdshaderinc"
#include "res://world_look/ember_runoff_wind.gdshaderinc"
#include "res://world_look/ember_nature_water.gdshaderinc"
#include "res://world_look/ember_runoff_cells.gdshaderinc"
#ifdef RUNOFF_SCREEN
uniform sampler2D bottom_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D bottom_color : hint_screen_texture, repeat_disable, filter_linear;
uniform bool runoff_optics = false;
uniform float runoff_optics_visibility = 3.6;
uniform float runoff_optics_refraction = 0.85;
uniform bool runoff_caustics = false;
uniform vec3 runoff_sun : source_color = vec3(1.0, 0.94, 0.76);
uniform float runoff_sun_strength = 1.0;
uniform float runoff_caustic_strength = 1.0;
#include "res://world_look/ember_runoff_caustics.gdshaderinc"
#endif

varying vec2 grid_point;
varying float depth;
varying float color_depth;
varying float sea_height;
varying float sea_weight;
varying float shore_support;
varying vec2 water_xz;
varying vec2 swell_slope;
varying vec2 river_flow;
varying float lake_weight;
varying float bubble_density;

#ifdef RUNOFF_SCREEN
vec3 runoff_bottom_view(vec2 uv, float raw_depth, mat4 inv_projection) {
	vec4 position = inv_projection * vec4(uv * 2.0 - 1.0, raw_depth, 1.0);
	return position.xyz / position.w;
}

vec2 runoff_refracted_uv(vec2 uv, vec3 surface, vec3 normal, vec3 flat_normal, vec3 incident,
		float eye_depth, float wet_depth, mat4 projection) {
	vec3 bent = refract(incident, normal, 0.7502);
	vec3 flat_ray = refract(incident, flat_normal, 0.7502);
	if (bent.z >= -0.05 || flat_ray.z >= -0.05) return uv;
	vec2 shift = (bent.xy / -bent.z - flat_ray.xy / -flat_ray.z) * eye_depth;
	shift *= runoff_optics_refraction * smoothstep(0.015, 0.20, wet_depth);
	vec4 clip_shift = projection * vec4(clamp(shift, vec2(-0.42), vec2(0.42)), 0.0, 0.0);
	vec4 target = projection * vec4(surface.xy, surface.z - eye_depth, 1.0);
	return uv + clamp(0.5 * clip_shift.xy / target.w, vec2(-0.018), vec2(0.018));
}
#endif

bool has_water_level(vec4 level) {
	return level.y > 0.0 || level.w >= 1.5;
}

float swell_derivative(vec2 uv, vec2 step_uv, float height) {
	vec4 before = textureLod(levels, uv - step_uv, 0.0);
	vec4 after = textureLod(levels, uv + step_uv, 0.0);
	// On a bank use the wet side only. A dry sample encodes the ground height.
	float use_before = float(has_water_level(before) && all(greaterThanEqual(uv - step_uv, vec2(0.0))));
	float use_after = float(has_water_level(after) && all(lessThanEqual(uv + step_uv, vec2(1.0))));
	float rise = use_before * (height - before.x) + use_after * (after.x - height);
	return rise / (max(use_before + use_after, 1.0) * lattice_spacing);
}

vec3 offshore_wave(vec2 point, vec2 last_cell, vec2 wind, float distance_from_edge, float sea_depth) {
	// Continue the incoming boundary spectrum over the open sea skirt.
	bool along_x = abs(wind.x) > 0.5;
	float side = along_x ? point.y : point.x;
	float span = along_x ? last_cell.y : last_cell.x;
	float lateral = (side - span * 0.5) * lattice_spacing;
	vec2 across = along_x ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
	float taper = smoothstep(0.0, 12.0, min(side, span - side) * lattice_spacing)
		* (1.0 - smoothstep(runoff_sea_approach * 0.62, runoff_sea_approach, distance_from_edge))
		* smoothstep(0.0, 4.0, runoff_surface_time) * smoothstep(0.10, 0.5, sea_depth);
	vec3 wave = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		vec3 mode = runoff_wind_mode(i, runoff_surface_time, lateral, distance_from_edge, runoff_wave_period, sea_depth);
		wave += runoff_wave_amplitudes[i] * vec3(mode.x, wind * mode.y + across * mode.z);
	}
	return wave * taper;
}

vec3 wind_ripple_relief(vec2 point, float pixel_footprint) {
	const float cells_per_unit = 2.35;
	float detail = 1.0 - smoothstep(0.16, 0.52, pixel_footprint * cells_per_unit);
	if (detail <= 0.0) return vec3(0.0);
	vec2 wave = point.yx * vec2(2.27, 2.83) + vec2(0.5, 1.6);
	const vec2 curvature = vec2(0.27, 0.25);
	vec2 bend = curvature * sin(wave);
	vec2 warped = point * cells_per_unit + bend;
	vec2 tile = floor(warped);
	vec2 local = fract(warped);
	// Squared distance and its offset for each of the three nearest sites.
	vec3 first = vec3(4.0, 0.0, 0.0);
	vec3 second = first;
	vec3 third = first;
	vec3 seed = vec3(0.0);
	for (int z = -1; z <= 1; ++z) {
		for (int x = -1; x <= 1; ++x) {
			vec2 offset = vec2(float(x), float(z));
			vec3 site = runoff_cell_site(tile + offset);
			vec2 delta = local - (offset + 0.5 + (site.xy - 0.5) * (0.64 * runoff_ripple_cell_shape.z));
			vec3 candidate = vec3(dot(delta, delta), delta);
			if (candidate.x < first.x) {
				third = second;
				second = first;
				first = candidate;
				seed = site;
			} else if (candidate.x < second.x) {
				third = second;
				second = candidate;
			} else if (candidate.x < third.x) {
				third = candidate;
			}
		}
	}
	// Soften the runner-up where two sides of the same cell meet.
	float corner = (0.28 / 0.45) * runoff_ripple_cell_shape.y;
	float blend = clamp((corner - (third.x - second.x)) / max(2.0 * corner, 0.0001), 0.0, 0.5);
	float edge = max(second.x - first.x - corner * blend * blend, 0.0);
	float pulse = dot(vec4(seed.xy, seed.zy) - 0.5, runoff_ripple_motion);
	float amplitude = mix(0.0125, mix(0.006, 0.019, seed.z), runoff_ripple_cell_shape.w) * (1.0 + 0.67 * pulse);
	// A rounded profile retains a slope inside the cell with no flat step.
	float width = max(runoff_ripple_cell_shape.x, 0.5);
	float falloff = 4.16 / (width * width);
	float ridge = exp(-falloff * edge * edge);
	float height = amplitude * (ridge - 1.0);
	vec2 derivative = 2.0 * (mix(second.yz, third.yz, blend) - first.yz);
	vec2 bend_slope = curvature * vec2(2.27, 2.83) * cos(wave);
	vec2 gradient = derivative * cells_per_unit + derivative.yx * bend_slope.yx;
	vec2 slope = -amplitude * (2.0 * falloff * edge) * ridge * gradient;
	return vec3(slope, height) * detail;
}

vec3 standing_ripple_packets(vec2 point) {
	vec2 patch = vec2(dot(point, vec2(0.52, 0.24)), dot(point, vec2(-0.31, 0.46)));
	vec2 tile = floor(patch);
	vec2 blend = fract(patch);
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(mix(runoff_cell_site(tile), runoff_cell_site(tile + vec2(1.0, 0.0)), blend.x),
		mix(runoff_cell_site(tile + vec2(0.0, 1.0)), runoff_cell_site(tile + vec2(1.0, 1.0)), blend.x), blend.y);
}

vec2 runoff_map_ripple_slope(vec2 point, vec2 flow, float current) {
	const float density = 2.35;
	const float period = 3.2;
	const float second_scale = 0.73;
	float time = runoff_ripple_map_time;
	vec2 phase = vec2(dot(point, vec2(0.61, 0.37)), dot(point, vec2(-0.29, 0.73)));
	// On still water the texture gently changes shape at fixed world positions.
	vec2 a = point * density + 0.31 * sin(phase + time * vec2(0.24, -0.21) * (1.0 - current));
	vec2 b = vec2(-a.y, a.x) * second_scale + vec2(4.7, 2.3);
	float blend = 0.36;
	if (current > 0.0) {
		float cycle_a = fract(time / period + dot(point, vec2(0.061, -0.043)));
		float cycle_b = fract(cycle_a + 0.5);
		float weight_b = smoothstep(0.0, 1.0, abs(cycle_a * 2.0 - 1.0));
		vec2 travel = flow * (density * period * current);
		// Both offsets go back to zero at their wrap, including in the mouth
		// where some stationary sea ripples are still mixed into the flow.
		a -= travel * (cycle_a - 0.5) * smoothstep(0.0, 0.12, 1.0 - weight_b);
		b -= vec2(-travel.y, travel.x) * (second_scale * (cycle_b - 0.5)) * smoothstep(0.0, 0.12, weight_b);
		blend = mix(blend, weight_b, current);
	}
	vec2 primary = texture(runoff_ripple_slope_field, a / 12.0).rg;
	vec2 secondary = texture(runoff_ripple_slope_field, b / 12.0).rg;
	return mix(primary, vec2(secondary.y, -secondary.x), blend) * mix(0.15, 0.28, current);
}

vec3 wind_ripple_wave_relief(vec2 point, float pixel_footprint, float sea) {
	const vec4 waves[9] = vec4[9](
		vec4(0.99,  0.14,  5.1, 0.029), vec4(0.94, -0.34,  6.3, 0.036),
		vec4(0.79,  0.61,  7.4, 0.028), vec4(0.89,  0.46,  8.9, 0.025),
		vec4(0.66, -0.75, 10.3, 0.032), vec4(0.98, -0.20, 11.6, 0.027),
		vec4(0.85,  0.53, 13.8, 0.024), vec4(0.83, -0.56, 16.2, 0.021),
		vec4(0.58,  0.81, 18.4, 0.017)
	);
	// Three interleaved groups with a small angular spread. The lake uses
	// one wave from each group, and the sea adds the two finer triplets.
	const vec2 standing_directions[9] = vec2[9](
		vec2(0.996195, -0.087156), vec2(0.529919, -0.848048), vec2(0.422618, 0.906308),
		vec2(0.998630,  0.052336), vec2(0.406737, -0.913545), vec2(0.292372, 0.956305),
		vec2(0.981627, -0.190809), vec2(0.615661, -0.788011), vec2(0.515038, 0.857167)
	);
	bool standing = runoff_ripple_pattern == 2;
	bool bent = runoff_ripple_pattern == 1;
	bool traveling = runoff_ripple_pattern == 3;
	vec3 packets = vec3(0.0);
	if (standing) packets = standing_ripple_packets(point);
	vec2 warped = point;
	vec2 warp_slope = vec2(0.0);
	const vec2 warp_x = vec2(0.91, 1.47);
	const vec2 warp_z = vec2(-1.31, 0.72);
	if (bent) {
		vec2 phase = vec2(dot(point, warp_x), dot(point, warp_z)) + vec2(0.4, 2.7);
		warped += vec2(0.29, 0.22) * sin(phase);
		warp_slope = vec2(0.29, 0.22) * cos(phase);
	}
	vec3 relief = vec3(0.0);
	int count = sea > 0.0 ? 9 : 3;
	for (int i = 0; i < count; ++i) {
		vec4 wave = waves[i];
		vec2 direction = standing ? standing_directions[i] : wave.xy;
		vec2 across = vec2(-direction.y, direction.x);
		float offset = float(i) * 2.4;
		float station = dot(direction, warped) * wave.z + offset;
		vec2 carrier = vec2(cos(station), sin(station));
		vec2 motion = runoff_ripple_wave_motion[i];
		vec2 gradient = direction + direction.x * warp_slope.x * warp_x + direction.y * warp_slope.y * warp_z;
		float detail = (1.0 - smoothstep(0.95, 2.6, pixel_footprint * wave.z * length(gradient))) * (i < 3 ? 1.0 : sea);
		if (traveling) {
			carrier = vec2(dot(carrier, motion.yx), dot(carrier.yx, vec2(motion.y, -motion.x)));
		} else if (bent) {
			float neighborhood = sin(dot(warped, across) * 1.54 + dot(point, direction) * 0.49 + offset);
			float height = 0.22 + 0.78 * smoothstep(-0.63, 0.76, neighborhood);
			carrier *= mix(motion.x, motion.y, neighborhood * 0.5 + 0.5) * height * 1.55;
		} else {
			// Vary each direction group's strength and timing along the crests.
			float timing_mix = smoothstep(0.20, 0.80, packets[i % 3]);
			float strength = mix(0.43, 1.52, smoothstep(0.14, 0.86, packets[(i + 1) % 3]));
			carrier *= mix(motion.x, motion.y, timing_mix) * strength;
		}
		relief += vec3(gradient * carrier.x, carrier.y / wave.z) * wave.w * detail;
	}
	return relief;
}

vec2 current_ripple_slope(vec2 point, vec2 direction, float pixel_footprint, float scale) {
	// The local velocity selects the traveling directions. Fixed phase speeds
	// keep neighboring cells coherent even as the flow turns or speeds up.
	const vec4 waves[4] = vec4[4](
		vec4(1.0, 0.0, 5.8, 0.070), vec4(0.707107, 0.707107, 8.3, 0.083),
		vec4(0.0, 1.0, 6.9, 0.076), vec4(-0.707107, 0.707107, 11.2, 0.072)
	);
	float travel = runoff_surface_time * 0.62 / scale;
	vec2 slope = vec2(0.0);
	for (int i = 0; i < 4; i++) {
		vec4 wave = waves[i];
		float alignment = dot(direction, wave.xy);
		float weight = alignment * alignment;
		float directional_strength = max(weight * weight - 0.0025, 0.0);
		// The added variation has shorter wavelengths than the carrier crest.
		float detail = 1.0 - smoothstep(0.65, 1.7, pixel_footprint * (wave.z + 3.0));
		float strength = directional_strength * detail;
		if (strength <= 0.0) continue;
		vec2 across = vec2(-wave.y, wave.x);
		float station = dot(point, wave.xy) - sign(alignment) * travel;
		float lateral = dot(point, across);
		float offset = float(i) * 1.9;
		// Phase and crest strength vary across the wave in the same moving frame.
		float bend = sin(lateral * 4.2 + station * 0.72 + offset);
		float packet = cos(lateral * 2.5 - station * 1.7 + offset * 0.73);
		float phase = station * wave.z + offset + bend * 1.25 + packet * 0.65;
		float crest_strength = mix(0.24, 1.0, smoothstep(-0.65, 0.84, packet));
		vec2 crest_direction = wave.xy + across * (0.32 * bend);
		slope += crest_direction * (cos(phase) * crest_strength * strength * wave.w);
	}
	return slope;
}

void vertex() {
	vec2 field_size = vec2(textureSize(levels, 0));
	vec4 level = textureLod(levels, UV, 0.0);
	bool has_level = has_water_level(level);
	// Decode at lattice vertices before interpolation across the triangle.
	shore_support = step(1.5, level.w);
	level.w = clamp(level.w - 2.0 * shore_support, 0.0, 1.0);
	grid_point = UV * field_size - 0.5;
	vec2 last_cell = field_size - 1.0;
	vec2 outside = max(-grid_point, grid_point - last_cell);
	float distance_out = max(outside.x, outside.y) * lattice_spacing;
	float sea_blend = smoothstep(0.0, sea_blend_distance, distance_out);
	swell_slope = vec2(0.0);
	if (runoff_normal_settings.x > 0.0 && has_level && sea_blend < 1.0 && distance_out <= 0.001) {
		swell_slope = vec2(swell_derivative(UV, vec2(1.0 / field_size.x, 0.0), level.x),
			swell_derivative(UV, vec2(0.0, 1.0 / field_size.y), level.x));
		swell_slope = clamp(swell_slope, vec2(-0.5), vec2(0.5));
	}
	river_flow = vec2(0.0);
	lake_weight = 0.0;
	bubble_density = 0.0;
	if (has_level && distance_out <= 0.001) {
		vec4 floor_sample = textureLod(runoff_floor_field, UV, 0.0);
		lake_weight = float(floor_sample.b > 0.0);
		bool has_current = lake_weight == 0.0 && level.w < 0.99;
		if (has_current || runoff_aeration_enabled || runoff_show_aeration) {
			vec4 state = textureLod(runoff_surface_state, UV, 0.0);
			if (has_current) river_flow = state.gb;
			bubble_density = state.a;
		}
	}
	shore_support *= 1.0 - sea_blend;
	level = mix(level, vec4(sea_level, 7.0, 7.0, 1.0), sea_blend);
	float approach = dot(clamp(grid_point, vec2(0.0), last_cell) - grid_point, runoff_ripple_wind) * lattice_spacing;
	if (approach > 0.001 && approach < runoff_sea_approach && runoff_wave_amplitudes[2] > 0.0) {
		vec4 boundary = textureLod(runoff_floor_field, UV, 0.0);
		if (boundary.a > 1.5) {
			vec3 wave = offshore_wave(grid_point, last_cell, runoff_ripple_wind, approach, boundary.g);
			level.x += wave.x * sea_blend;
			swell_slope = wave.yz;
		}
	}
	depth = level.y;
	color_depth = level.z;
	sea_height = level.x - sea_level;
	sea_weight = level.w;
	VERTEX.y = level.x;
	water_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float water_fresnel(float cosine) {
	float grazing = 1.0 - clamp(cosine, 0.0, 1.0);
	float squared = grazing * grazing;
	const float water_f0 = 0.0204;
	return water_f0 + (1.0 - water_f0) * squared * squared * grazing;
}

float water_sun_glint(vec3 normal, vec3 view, vec3 light, float alpha_squared) {
	float no_l = max(dot(normal, light), 0.0);
	float no_v = max(dot(normal, view), 0.0);
	if (no_l <= 0.0 || no_v <= 0.0) return 0.0;
	vec3 halfway = normalize(view + light);
	float no_h = clamp(dot(normal, halfway), 0.0, 1.0);
	float slope_term = (1.0 - no_h * no_h) + no_h * no_h * alpha_squared;
	float distribution = alpha_squared / (PI * slope_term * slope_term);
	float view_mask = no_l * sqrt(no_v * no_v * (1.0 - alpha_squared) + alpha_squared);
	float light_mask = no_v * sqrt(no_l * no_l * (1.0 - alpha_squared) + alpha_squared);
	float visibility = 0.5 / max(view_mask + light_mask, 0.001);
	return distribution * visibility * water_fresnel(dot(view, halfway)) * no_l;
}

void fragment() {
	float pixel_footprint = max(length(dFdx(water_xz)), length(dFdy(water_xz)));
	float visible_depth = depth;
	float body_depth = color_depth;
	if (shore_detail_enabled) {
		float marine = 1.0 - smoothstep(0.32, 0.55, abs(sea_height));
		float influence = max(smoothstep(-0.55, -0.40, depth), marine * smoothstep(0.64, 0.98, shore_support));
		vec2 detail_size = vec2(textureSize(shore_detail_ground, 0));
		vec4 page = runoff_shore_address(water_xz, detail_size);
		if (influence > 0.0 && page.z > 0.0) {
			// The continuous sand controls the thin film. Opaque masonry
			// occludes the surface at its wall instead of widening its footprint.
			float deck_height = texelFetch(shore_detail_ground, ivec2(page.xy * detail_size), 0).g;
			float surface = sea_height + sea_level;
			float contact_depth = surface - textureLod(shore_detail_ground, page.xy, 0.0).r;
			contact_depth = mix(depth + clamp(contact_depth - depth, -0.04, 0.04), contact_depth, marine);
			// A visual extension below the deck must not invent a puddle on top.
			influence *= 1.0 - smoothstep(deck_height - 0.06, deck_height, surface);
			visible_depth = mix(depth, contact_depth, influence);
			body_depth = mix(color_depth, max(0.0, contact_depth), influence);
		}
	}
	if (visible_depth <= 0.0) discard;
	float band = 1.0 - exp(-body_depth * 0.78);
	vec3 shallow = vec3(0.21, 0.67, 0.82);
	vec3 deep = vec3(0.38, 0.25, 0.66);
	float surface_light = 1.0;
	float river_ripple_light = 0.0;
	ALBEDO = mix(shallow, deep, band);
	if (!show_grid && !show_crests) {
		vec2 slope = vec2(0.0);
		float ripple_height = 0.0;
		float cell_blend = runoff_ripple_pattern == 0 ? 1.0 : runoff_ripple_mix_sign.x;
		bool texture_ripples = runoff_ripple_pattern == 4;
		if (normal_view == 0 || normal_view == 2 || normal_view == 4)
			slope += swell_slope * runoff_normal_settings.x;
		if (runoff_normal_settings.y > 0.0 && (normal_view == 0 || normal_view >= 3)) {
			float sea = smoothstep(0.02, 0.92, sea_weight);
			bool has_wind = dot(runoff_ripple_wind, runoff_ripple_wind) > 0.0;
			float wind_strength = has_wind ? mix(lake_weight * 0.26, 1.0, sea) : 0.0;
			float current_speed = length(river_flow);
			float current_strength = smoothstep(0.008, 0.105, current_speed) * (1.0 - sea) * (1.0 - lake_weight);
			float scale = runoff_normal_settings.z;
			vec2 point = water_xz / scale;
			float footprint = pixel_footprint / scale;
			if (texture_ripples) {
				if (wind_strength + current_strength > 0.0) {
					float advection = smoothstep(0.004, 0.027, current_speed) * (1.0 - sea) * (1.0 - lake_weight);
					vec2 mapped = runoff_map_ripple_slope(point, river_flow / scale, advection);
					mapped *= runoff_ripple_mix_sign.y * runoff_normal_settings.y;
					slope += mapped * ((ember_nature_preview ? wind_strength * 0.58 : wind_strength) + current_strength);
					river_ripple_light = -dot(mapped, runoff_normal_sun.xz) * current_strength * 2.2;
				}
			} else if (wind_strength > 0.0) {
				vec3 relief = vec3(0.0);
				if (cell_blend > 0.0) relief += cell_blend * wind_ripple_relief(point, footprint);
				if (cell_blend < 1.0 && footprint * 5.1 < 2.6)
					relief += (1.0 - cell_blend) * wind_ripple_wave_relief(point, footprint, sea);
				relief *= runoff_ripple_mix_sign.y;
				slope += relief.xy * wind_strength * runoff_normal_settings.y;
				ripple_height = relief.z;
			}
			if (ember_nature_preview && wind_strength > 0.0) {
				slope += ember_nature_ripple(water_xz, ember_nature_phase(TIME), pixel_footprint)
					* (0.22 + 0.78 * wind_strength) * runoff_normal_settings.y;
			}
			if (!texture_ripples && current_strength > 0.0 && normal_view != 5 && footprint * 5.1 < 2.6) {
				vec2 current = current_ripple_slope(point, river_flow / current_speed, footprint, scale)
					* current_strength * runoff_normal_settings.y;
				slope += current;
				river_ripple_light = -dot(current, runoff_normal_sun.xz) * 2.2;
			}
		}
		slope *= smoothstep(0.01, 0.18, visible_depth);
		vec3 surface_normal = normalize(vec3(-slope.x, 1.0, -slope.y));
		NORMAL = mat3(VIEW_MATRIX) * surface_normal;
		if (normal_view == 5 && texture_ripples) {
			ALBEDO = vec3(clamp(length(slope) * 9.0, 0.0, 1.0));
		} else if (normal_view == 5) {
			ALBEDO = vec3(clamp(0.5 + ripple_height * mix(30.0, 17.0, cell_blend), 0.08, 0.92));
		} else if (normal_view > 0) {
			ALBEDO = vec3(surface_normal.xz * 0.95 + 0.5, surface_normal.y * 0.5 + 0.5);
		} else {
			// Show the normal changes in the unshaded depth view before adding optics.
			float tilt = dot(surface_normal, runoff_normal_sun) - runoff_normal_sun.y;
			float river_light = river_ripple_light * smoothstep(0.01, 0.18, visible_depth);
			surface_light = clamp(1.0 + tilt * mix(1.0, 2.5, sea_weight) + river_light, 0.74, 1.26);
			ALBEDO *= surface_light;
		}
	}
	if (show_crests) {
		const vec3 neutral = vec3(0.47, 0.68, 0.84);
		vec3 low = mix(neutral, vec3(0.19, 0.20, 0.59), smoothstep(0.0, 0.075, -sea_height));
		vec3 crest = mix(low, vec3(0.89, 0.97, 1.0), smoothstep(0.0, 0.075, sea_height));
		float near_sea = 1.0 - smoothstep(0.18, 0.38, abs(sea_height));
		ALBEDO = mix(ALBEDO, crest, sea_weight * max(near_sea, smoothstep(0.48, 0.95, sea_weight)));
	}
	#ifdef RUNOFF_SCREEN
	bool show_bottom_light = runoff_caustics && runoff_sun_strength > 0.0 && body_depth < 2.8 && !runoff_thickness_view;
	if (normal_view == 0 && !show_grid && !show_crests && !runoff_show_aeration && (runoff_optics || show_bottom_light)) {
		vec2 bottom_uv = SCREEN_UV;
		float raw_depth = textureLod(bottom_depth, bottom_uv, 0.0).r;
		vec3 bed_view = runoff_bottom_view(bottom_uv, max(raw_depth, 0.000001), INV_PROJECTION_MATRIX);
		vec3 bed = (INV_VIEW_MATRIX * vec4(bed_view, 1.0)).xyz;
		float surface_height = sea_height + sea_level;
		float eye_depth = VERTEX.z - bed_view.z;
		bool has_bottom = raw_depth > 0.000001 && eye_depth > 0.001 && bed.y < surface_height;
		float travel = has_bottom ? length(bed_view - VERTEX) : runoff_optics_visibility * 5.0;
		float optical_depth = travel / runoff_optics_visibility;
		float refracted_weight = 0.0;
		vec2 refracted_uv = bottom_uv;
		if (runoff_optics && !runoff_thickness_view && runoff_optics_refraction > 0.0 && has_bottom && optical_depth < 1.8) {
			vec3 flat_normal = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
			vec2 candidate_uv = runoff_refracted_uv(bottom_uv, VERTEX, NORMAL, flat_normal, -VIEW,
				eye_depth, visible_depth, PROJECTION_MATRIX);
			if (all(greaterThan(candidate_uv, vec2(0.0))) && all(lessThan(candidate_uv, vec2(1.0)))) {
				float candidate_depth = textureLod(bottom_depth, candidate_uv, 0.0).r;
				vec3 candidate_view = runoff_bottom_view(candidate_uv, max(candidate_depth, 0.000001), INV_PROJECTION_MATRIX);
				vec3 candidate_bed = (INV_VIEW_MATRIX * vec4(candidate_view, 1.0)).xyz;
				// Reject sky, foreground and depth discontinuities at the waterline.
				if (candidate_depth > 0.000001 && candidate_view.z < VERTEX.z - 0.001) {
					float height_margin = smoothstep(0.006, 0.07, surface_height - candidate_bed.y);
					float depth_jump = abs(candidate_view.z - bed_view.z) / max(0.45, eye_depth);
					refracted_weight = height_margin * (1.0 - smoothstep(0.18, 0.52, depth_jump))
						* (1.0 - smoothstep(0.65, 1.8, optical_depth));
					refracted_uv = candidate_uv;
					bed = mix(bed, candidate_bed, refracted_weight);
				}
			}
		}
		vec3 transmission = vec3(1.0);
		if (runoff_optics) {
			// Beer–Lambert attenuation along the view path. Red is lost first.
			transmission = exp(-vec3(3.4, 1.8, 1.15) * optical_depth);
			float wave_tone = clamp(sea_height, -0.25, 0.25) * sea_weight * 0.64;
			vec3 pigment = ember_nature_preview
				? mix(vec3(0.031, 0.215, 0.219), vec3(0.021, 0.135, 0.225), sea_weight)
				: vec3(0.027, 0.22, 0.32);
			vec3 body_color = pigment * (mix(1.0, surface_light, 0.78) + wave_tone);
			vec3 seabed = has_bottom && optical_depth < 4.0
				? textureLod(bottom_color, bottom_uv, 0.0).rgb : body_color;
			if (refracted_weight > 0.0) {
				seabed = mix(seabed, textureLod(bottom_color, refracted_uv, 0.0).rgb, refracted_weight);
			}
			ALBEDO = mix(body_color, seabed, transmission);
			if (runoff_thickness_view) ALBEDO = vec3(1.0 - exp(-optical_depth));
		}
		float depth_at_bed = surface_height - bed.y;
		float distance_to_bed = length(bed.xz - water_xz);
		if (show_bottom_light && has_bottom && depth_at_bed > 0.001 && depth_at_bed < 2.5 && distance_to_bed < 5.0) {
			vec2 caustic_uv = runoff_caustic_uv(bed.xz);
			float projection_depth = max(0.0, textureLod(runoff_caustic_field, caustic_uv, 0.0).r - bed.y);
			float focus = ember_nature_preview
				? ember_nature_caustic(bed.xz, ember_nature_phase(TIME), depth_at_bed, pixel_footprint)
				: runoff_caustic_map(bed, caustic_uv, projection_depth);
			float falloff = smoothstep(0.012, 0.12, depth_at_bed) * (1.0 - smoothstep(0.4, 2.5, depth_at_bed));
			float near_bottom = (1.0 - smoothstep(0.18, 2.5, depth_at_bed))
				* (1.0 - smoothstep(3.0, 5.0, distance_to_bed));
			if (!runoff_optics) {
				vec3 seabed = textureLod(bottom_color, bottom_uv, 0.0).rgb;
				vec3 tint = mix(vec3(0.98, 1.0, 0.97), vec3(0.58, 0.96, 1.04), smoothstep(0.0, 0.40, depth_at_bed));
				ALBEDO = mix(ALBEDO, seabed * tint, near_bottom * 0.51);
			}
			float caustic_light = 0.024 + focus * 0.061 + smoothstep(0.82, 0.99, focus) * 0.095;
			ALBEDO += runoff_sun * transmission * caustic_light * falloff * near_bottom * runoff_sun_strength * runoff_caustic_strength;
		}
	}
	#endif
	if (normal_view == 0 && !show_grid && !show_crests && !runoff_thickness_view
			&& !runoff_show_fresnel && (runoff_show_aeration || runoff_aeration_enabled)) {
		float bubbles = clamp(bubble_density, 0.0, 1.0) * smoothstep(0.018, 0.12, visible_depth);
		if (runoff_show_aeration) {
			ALBEDO = vec3(bubbles);
		} else if (bubbles > 0.001) {
			float amount = bubbles * runoff_aeration_strength;
			float scattering = amount / (0.70 + amount);
			ALBEDO = mix(ALBEDO, vec3(0.52, 0.77, 0.80), scattering);
		}
	}
	if (normal_view == 0 && !show_grid && !show_crests && !runoff_thickness_view
			&& !runoff_show_aeration && (runoff_reflection_enabled || runoff_show_fresnel)) {
		float fresnel = water_fresnel(dot(NORMAL, VIEW));
		if (runoff_show_fresnel) {
			ALBEDO = vec3(fresnel);
		} else {
			float wet = smoothstep(0.0, 0.075, visible_depth);
			vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
			vec3 sky = mix(runoff_sky_horizon, runoff_sky_zenith, sqrt(clamp(ray.y, 0.0, 1.0)));
			float sky_share = min(1.0, fresnel * runoff_reflection_strength.x * wet);
			if (ember_nature_preview) {
				vec3 world_normal = mat3(INV_VIEW_MATRIX) * NORMAL;
				vec4 mirror = ember_nature_reflection(vec3(water_xz.x, sea_height + sea_level, water_xz.y), world_normal, CAMERA_POSITION_WORLD);
				sky = mix(sky, mirror.rgb, mirror.a);
			}
			ALBEDO = mix(ALBEDO, sky, sky_share);
			if (runoff_reflection_sun_energy * runoff_reflection_strength.y > 0.0) {
				vec3 dx = dFdx(NORMAL);
				vec3 dy = dFdy(NORMAL);
				float roughness = runoff_reflection_roughness;
				float alpha = roughness * roughness;
				float alpha_squared = alpha * alpha + min((dot(dx, dx) + dot(dy, dy)) * 0.5, 0.04);
				float alignment = dot(ray, runoff_normal_sun);
				// Suppress the faint, wide GGX tail for the stylized sun and skip its work off-axis.
				float glint_limit = 0.997 - 0.5 * alpha;
				if (alignment > glint_limit) {
					vec3 light = mat3(VIEW_MATRIX) * runoff_normal_sun;
					float glint = water_sun_glint(NORMAL, VIEW, light, alpha_squared);
					float edge = smoothstep(glint_limit, mix(glint_limit, 1.0, 0.58), alignment);
					float brightness = glint * runoff_reflection_sun_energy * runoff_reflection_strength.y;
					ALBEDO += runoff_reflection_sun * wet * edge * (brightness / (1.0 + brightness * 1.3));
				}
			}
		}
	}
	if (ember_nature_preview && normal_view == 0 && !show_grid && !show_crests
			&& !runoff_thickness_view && !runoff_show_fresnel && !runoff_show_aeration) {
		float time = ember_nature_phase(TIME);
		float phase = dot(water_xz, vec2(3.1, 2.4)) - time * mix(0.61, 2.1, sea_weight);
		float patches = smoothstep(-0.15, 0.91, sin(phase + sin(water_xz.x * 2.2))
			* cos(water_xz.y * 5.2 + time * 0.48));
		float fringe = smoothstep(0.016, 0.047, visible_depth) * (1.0 - smoothstep(0.052, 0.16, visible_depth));
		float runup = fringe * patches * mix(0.12, 0.52, sea_weight);
		float whitewater = clamp(bubble_density, 0.0, 1.0) * patches * 0.21;
		ALBEDO = mix(ALBEDO, vec3(0.72, 0.87, 0.84), max(runup, whitewater));
	}
	if (show_grid) {
		vec2 line_from_edge = abs(fract(grid_point - 0.5) - 0.5);
		vec2 pixel = max(fwidth(grid_point), vec2(0.002));
		vec2 edge = 1.0 - smoothstep(vec2(0.15), vec2(1.1), line_from_edge / pixel);
		float line = max(edge.x, edge.y) * (1.0 - smoothstep(0.42, 0.9, max(pixel.x, pixel.y)));
		ALBEDO = mix(ALBEDO, vec3(0.05, 0.12, 0.22), line * 0.76);
	}
}
