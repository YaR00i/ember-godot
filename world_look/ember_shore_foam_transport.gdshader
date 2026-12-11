shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://world_look/ember_runoff_shore.gdshaderinc"
#include "res://world_look/ember_runoff_cells.gdshaderinc"
#include "res://world_look/ember_runoff_region_lookup.gdshaderinc"
#include "res://world_look/ember_foam_profiles.gdshaderinc"
#include "res://world_look/ember_surface_wave_pattern.gdshaderinc"
#include "res://world_look/ember_swash.gdshaderinc"

uniform sampler2D previous_foam : filter_linear, repeat_disable;
uniform sampler2D shore_detail_ground : filter_linear, repeat_disable;
uniform sampler2D ember_levels : filter_linear, repeat_disable;
uniform sampler2D ember_flow : filter_linear, repeat_disable;
uniform sampler2D ember_floor : filter_linear, repeat_disable;
uniform sampler2D ember_river_optics_mask : filter_linear, repeat_disable, hint_default_black;
uniform vec4 ember_region_motion[64];
uniform float visible_wave_time = 0.0;
uniform vec4 runoff_caustic_frame;
uniform vec4 foam_frame;
uniform vec4 previous_frame;
uniform bool shore_detail_enabled = true;
uniform float step_seconds;
uniform bool clear_state;
uniform float foam_line_width = 1.0;
uniform float ember_sea = 0.0;
uniform float ember_cell = 0.50;
uniform vec4 ember_lake_bounds = vec4(0.0);
uniform float ember_lake_level = 0.0;
uniform int foot_count = 0;
uniform vec4 foot_marks[8];
uniform vec2 foot_headings[8];

// History records visible foam, native air, signed depth, and breaker load or a marine beach deposit.
vec2 terrain_height(vec2 world, vec2 uv) {
	if (!shore_detail_enabled) return vec2(textureLod(ember_floor, uv, 0.0).r, 100000.0);
	vec2 size = vec2(textureSize(shore_detail_ground, 0));
	vec4 page = runoff_shore_address(world, size);
	if (page.z < 0.5) return vec2(textureLod(ember_floor, uv, 0.0).r, 100000.0);
	return vec2(textureLod(shore_detail_ground, page.xy, 0.0).r,
		texelFetch(shore_detail_ground, ivec2(page.xy * size), 0).g);
}

float foam_thread(vec2 world, float depth, vec2 velocity, float rise, float compression,
		vec4 pattern, float pattern_depth) {
	vec2 p = world / pattern.x;
	float speed = length(velocity);
	vec2 heading = velocity / max(speed, 0.015);
	vec2 tangent = vec2(-heading.y, heading.x);
	// Shape the cells when the crest lays them down. Existing cells move with the water.
	p -= heading * (clamp(speed, 0.0, 1.2) + 1.35 * rise) * pattern.w;
	p += tangent * (0.62 * compression + 0.23 * clamp(speed, 0.0, 1.0))
		* sin(dot(p, vec2(0.81, -0.63))) * pattern.w;
	p += heading * 0.31 * rise * sin(dot(p, vec2(0.39, 0.84))) * pattern.w;
	p += 0.28 * pattern.z * vec2(sin(p.y * 1.18 + p.x * 0.28), sin(p.x * 1.04 - p.y * 0.24));
	vec2 base = floor(p);
	vec2 local = fract(p);
	float hole = 1.0;
	float opening = smoothstep(min(0.018, pattern_depth * 0.12), pattern_depth,
		depth + 0.063 * compression - 0.049 * rise);
	for (int z = -1; z <= 1; z++) {
		for (int x = -1; x <= 1; x++) {
			vec2 cell = vec2(float(x), float(z));
			vec3 seed = runoff_cell_site(base + cell);
			vec2 offset = local - (cell + 0.22 + 0.56 * seed.xy);
			vec2 oblong = vec2(offset.x + offset.y * (seed.x - 0.5) * 0.65, offset.y);
			float radius = mix(0.27, 0.535, opening) * mix(0.82, 1.17, seed.z) / sqrt(pattern.y);
			oblong -= heading * dot(oblong, heading) * (0.26 * compression);
			float pool = length(oblong * vec2(0.94, 1.10)) - radius;
			float merge = max(0.12 - abs(hole - pool), 0.0);
			hole = min(hole, pool) - merge * merge / 0.48;
		}
	}
	float pools = (1.0 - smoothstep(-0.028, 0.034, hole)) * opening;
	return 1.0 - pools;
}

vec2 bank_rise(vec2 uv, vec2 dx, vec2 dz) {
	return vec2(
		textureLod(ember_floor, uv + dx, 0.0).r - textureLod(ember_floor, uv - dx, 0.0).r,
		textureLod(ember_floor, uv + dz, 0.0).r - textureLod(ember_floor, uv - dz, 0.0).r
	);
}

vec2 shoreline_breaker(vec2 world, float stored_load, float static_depth, float wet, float rise,
		vec2 velocity, vec2 uphill, float slope, float compression, vec4 breaker) {
	float shoreward = dot(velocity, uphill);
	float incident = smoothstep(0.045, 0.49, shoreward);
	float advancing = smoothstep(-0.015, 0.095, rise);
	float relative_flow = shoreward * inversesqrt(9.81 * max(wet, 0.045));
	float feed = max(incident, 0.60 * smoothstep(0.08, 0.58, relative_flow)) * advancing;
	feed *= smoothstep(0.010, 0.073, wet) * (0.77 + 0.23 * compression);
	// Loading starts with the arriving water and is retained through the crest.
	float reset = smoothstep(0.022, 0.115, -rise) * 1.35;
	float load = clamp(stored_load + step_seconds * (feed - reset), 0.0, 1.0);
	vec2 along = vec2(-uphill.y, uphill.x);
	vec2 shore_sample = world + along * clamp(dot(velocity, along) * 1.8, -0.65, 0.65);
	// Coherent differences along the shoal stand in for bottom detail below the solver's cell size.
	float exposure = ember_foam_shoal_noise(shore_sample * 0.20 + vec2(5.3, -3.1));
	float threshold = 0.40 + (mix(0.074, 0.79, smoothstep(0.15, 0.82, exposure)) - 0.40) * breaker.y;
	threshold += 0.09 * smoothstep(0.08, 0.33, slope) + 0.14 * max(static_depth, 0.0);
	threshold = clamp(threshold * breaker.x, 0.024, 1.14);
	// Active spilling stops as the front runs out or passes. The history carries the foam onward.
	float front = smoothstep(threshold - 0.043, threshold + 0.071, load);
	front *= 1.0 - smoothstep(threshold + 0.19 * breaker.z, threshold + 0.37 * breaker.z, load);
	front *= smoothstep(0.06, 0.32, feed);
	return vec2(front, load);
}

float return_foam_sample(vec2 uv, vec2 tangent) {
	// Limit cubic interpolation to the two bracketing values across the grain.
	// This keeps a fine strand from being blurred sideways every transport step.
	vec2 axis = abs(tangent.x) > abs(tangent.y) ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
	float texels = dot(vec2(textureSize(previous_foam, 0)), axis);
	vec2 tap = axis / texels;
	float f = fract(dot(uv, axis) * texels - 0.5);
	vec2 base = uv - tap * f;
	float a = textureLod(previous_foam, base - tap, 0.0).r;
	float b = textureLod(previous_foam, base, 0.0).r;
	float c = textureLod(previous_foam, base + tap, 0.0).r;
	float d = textureLod(previous_foam, base + 2.0 * tap, 0.0).r;
	float value = b + 0.5 * f * ((c - a) + f * (2.0 * a - 5.0 * b + 4.0 * c - d
		+ f * (3.0 * (b - c) + d - a)));
	return clamp(value, min(b, c), max(b, c));
}

float wading_contact(vec2 world) {
	float result = 0.0;
	for (int i = 0; i < foot_count; i++) {
		vec4 mark = foot_marks[i];
		vec2 d = (world - mark.xy) / mark.z;
		if (dot(d, d) > 2.56) continue;
		vec2 heading = foot_headings[i];
		vec2 axes = vec2(dot(d, vec2(-heading.y, heading.x)), dot(d, heading));
		float distance = length(vec2(axes.x * 1.15, axes.y * 0.84));
		float rim = 1.0 - smoothstep(0.10, 0.31, abs(distance - 0.68));
		float arc = 0.28 + 0.72 * smoothstep(-0.49, 0.43, axes.y);
		result = max(result, mark.w * rim * arc);
	}
	return result;
}

float marine_front_birth(vec2 world, float wet, float previous_wet, float rise, vec2 uphill,
		float grade, float edge_support, vec4 edge, vec4 birth, vec4 breaker) {
	if (rise <= 0.0 || birth.w <= 0.0 || wet >= previous_wet + 0.20 || grade <= 0.008) return 0.0;
	float depth_span = clamp(ember_foam_edge_depth(world, vec2(0.0), edge), 0.018, 0.16);
	float width = max(depth_span * 0.60, 0.022);
	float swept = 1.0 - smoothstep(0.004, width, previous_wet);
	float shallow = 1.0 - smoothstep(width * 0.60, width * min(1.6, breaker.z + 0.58), wet);
	if (swept * shallow <= 0.001) return 0.0;

	// Use a world-stable pattern on the bank, evaluated only in the newly wetted strip.
	// Fragments left behind that strip retain the recorded foam and follow the water.
	vec2 bank = world + uphill * clamp(wet / grade, 0.0, 0.85);
	float shoal = ember_foam_shoal_noise(bank * 1.67 + vec2(5.3, -3.1));
	float threshold = mix(0.008, 0.038, birth.x);
	threshold *= breaker.x * mix(1.0, mix(0.66, 1.32, shoal), min(breaker.y, 1.0));
	float advance = sqrt(smoothstep(threshold * 0.72, threshold + 0.075, rise));

	vec4 pattern = ember_foam_profile(1, FOAM_PATTERN);
	vec4 surf = ember_region_motion[7];
	float holes = ember_swash_film(world - uphill * rise * 0.35 * pattern.w, pattern, surf,
		ember_region_motion[6].w, advance);
	float chunks = smoothstep(0.25, 0.60, shoal + 0.22 * advance);
	float drawn_edge = ember_foam_edge_band(wet, depth_span, edge.z);
	float rim = drawn_edge * edge.x * (0.46 + 0.54 * holes) * chunks;
	float reach = 1.0 - smoothstep(0.0, max(0.055, breaker.w), wet);
	float trail = holes * min(birth.y, 1.35) * birth.z * chunks * reach;
	// Make one packet from the duration for which this cell is covered by the tip.
	float build = 1.0 - exp(-birth.w * (step_seconds + min(0.08, width / max(rise, 0.04))));
	float mass = max(rim * 1.13, trail) * advance * shallow * swept * build;
	return mass * surf.x * edge_support * smoothstep(0.002, 0.009, wet);
}

vec2 marine_beach_history(vec2 world, float wet, vec2 incline, float front_mass, vec4 retention) {
	vec2 previous = (world - previous_frame.xy) / previous_frame.zw;
	vec2 margin = min(previous, 1.0 - previous) * previous_frame.zw;
	if (min(margin.x, margin.y) < 0.54) return vec2(0.0);

	vec4 local = textureLod(previous_foam, previous, 0.0);
	float texture_edge = ember_foam_shoal_noise(world * 4.1 + vec2(0.7, -0.3));
	// The advancing tip drops foam on the substrate. Keep this mass at the
	// same texel while the mobile film moves, then reveal it on withdrawal.
	float resubmerged = smoothstep(0.12, 0.32, wet);
	float uncovered = 1.0 - smoothstep(-0.018, 0.008, wet);
	float submerged_loss = mix(0.14, 0.36, texture_edge) + 1.65 * resubmerged;
	float exposed_loss = mix(0.78, 2.25, texture_edge);
	float parked = local.a * exp(-mix(submerged_loss, exposed_loss, uncovered)
		* step_seconds * max(0.1, retention.w) / max(0.22, retention.z));
	parked = max(parked, front_mass * 0.94);
	if (wet >= 0.023) return vec2(0.0, parked);
	float loss = exposed_loss / max(0.22, retention.z);
	float left = max(0.0, local.r * exp(-loss * step_seconds) - 0.032 * step_seconds);
	float slope = length(incline);
	if (slope > 0.008 && wet < 0.002) {
		// Transfer only from a moving wet edge. A dry patch cannot seed another dry patch.
		float reach = mix(0.12, 0.25, texture_edge);
		vec2 below = previous - (incline / slope) * reach / previous_frame.zw;
		vec4 source = textureLod(previous_foam, below, 0.0);
		float wet_source = smoothstep(0.004, 0.032, source.b) * (1.0 - smoothstep(0.075, 0.15, source.b));
		float rise = (wet - local.b) / max(step_seconds, 0.001);
		float advancing = smoothstep(0.015, 0.13, rise) * (1.0 - smoothstep(-0.002, 0.016, local.b));
		float just_exposed = smoothstep(0.002, 0.016, local.b) * (1.0 - smoothstep(-0.02, 0.02, rise));
		float at_lip = 1.0 - smoothstep(0.016, mix(0.031, 0.075, texture_edge), -wet);
		float fresh = source.r * wet_source * max(advancing, just_exposed) * at_lip;
		left = max(left, fresh * mix(0.57, 0.94, texture_edge));
	}
	float revealed = parked * uncovered * smoothstep(-0.104, -0.038, wet);
	return vec2(max(left, revealed), parked);
}

void fragment() {
	vec2 world = foam_frame.xy + UV * foam_frame.zw;
	vec2 uv = (world - runoff_caustic_frame.xy) * runoff_caustic_frame.zw;
	float inside_water = min(min(uv.x, uv.y), min(1.0 - uv.x, 1.0 - uv.y));
	vec4 water = textureLod(ember_levels, uv, 0.0);
	vec4 flow = textureLod(ember_flow, uv, 0.0);
	vec2 bed = terrain_height(world, uv);
	float deck_guard = smoothstep(water.x - 0.06, water.x, bed.y);
	float wet = mix(water.y, water.x - bed.x, deck_guard);
	int region = ember_runoff_region(uv, world, water.x, water.w, ember_sea, ember_lake_bounds, ember_lake_level);
	vec3 swash = vec3(0.0);
	vec2 incline = vec2(0.0);

	if (ember_scatter_stock_optics && inside_water > 0.0 && (region == 1 || region == 4) && wet > -0.55 && wet < 1.05) {
		bool lake = region == 4;
		float datum = lake ? ember_lake_level : ember_sea;
		float backing = lake ? smoothstep(-0.29, -0.03, water.y) : smoothstep(1.5, 2.0, water.w);
		if (backing > 0.0 && abs(water.x - datum) < 0.44) {
			float reference_depth = datum - textureLod(ember_floor, uv, 0.0).r;
			float exposure = backing * (1.0 - smoothstep(0.28, 0.86, abs(reference_depth)));
			incline = ember_swash_rise(ember_floor, uv, runoff_caustic_frame.zw * ember_cell);
			exposure *= 1.0 - smoothstep(0.24, 0.68, length(incline));
			float supported = smoothstep(-0.25, -0.02, water.y);
			swash = ember_swash(world, visible_wave_time, reference_depth,
				ember_region_motion[region * 4], lake, incline, ember_cell) * exposure * mix(0.65, 1.0, supported) * deck_guard;
			wet += swash.x;
		}
	}
	bool marine = ember_scatter_stock_optics && region == 1;
	bool beach = marine && inside_water > 0.0
		&& abs(water.x - ember_sea) < 0.40 && abs(bed.x - ember_sea) < 0.38 && deck_guard > 0.95
		&& wet > -0.104 && wet < 0.34;
	float front_mass = 0.0;
	vec4 next = vec4(0.0, flow.a, wet, 0.0);
	if (!clear_state && inside_water > 0.0 && wet > 0.002 && wet < 9.0 && deck_guard > 0.01) {
		vec2 last_here = (world - previous_frame.xy) / previous_frame.zw;
		vec2 past_margin = min(last_here, 1.0 - last_here) * previous_frame.zw;
		float rise = 0.0;
		float previous_wet = wet;
		float stored_load = 0.0;
		if (min(past_margin.x, past_margin.y) > 0.32) {
			vec2 local_history = textureLod(previous_foam, last_here, 0.0).ba;
			previous_wet = local_history.x;
			rise = clamp((wet - previous_wet) / max(step_seconds, 0.001), -0.65, 1.0);
			stored_load = local_history.y;
		}
		vec4 edge = ember_foam_profile(region, FOAM_EDGE);
		vec4 birth = ember_foam_profile(region, FOAM_EDGE_AND_BIRTH);
		vec4 breaker = ember_foam_profile(region, FOAM_BREAKER);
		vec4 back = ember_foam_profile(region, FOAM_RETURN);
		vec4 retention = ember_foam_profile(region, FOAM_RETENTION);
		vec4 sources = ember_foam_profile(region, FOAM_SOURCES);
		float static_depth = ember_sea - bed.x;
		float sea_band = float(region == 1) * smoothstep(-0.31, -0.12, static_depth);
		float coast = (1.0 - smoothstep(0.46, 1.08, static_depth)) * sea_band;
		vec2 dx = vec2(0.50 * runoff_caustic_frame.z, 0.0);
		vec2 dz = vec2(0.0, 0.50 * runoff_caustic_frame.w);
		float return_zone = (1.0 - smoothstep(0.64 * back.y, 1.45 * back.y, static_depth)) * sea_band;
		float channel = 0.0;
		float lake_bank = 0.0;
		float hard_channel = 0.0;
		float open_sea = 0.0;
		vec2 optical_flow = vec2(0.0);
		if (ember_scatter_water_look) {
			vec4 course = textureLod(ember_river_optics_mask, uv, 0.0);
			float breadth = length(course.ba);
			float sea_weight = clamp(water.w - 2.0 * step(1.5, water.w), 0.0, 1.0);
			open_sea = ember_scatter_marine(sea_weight, coast);
			channel = ember_scatter_channel(course, sea_weight, open_sea);
			hard_channel = channel * (1.0 - smoothstep(0.10, 0.62, course.r));
			vec2 heading = course.ba / max(breadth, 0.0001);
			vec2 wind = ember_scatter_rotate(wave_move_direction_a, ember_region_motion[region * 4].z);
			optical_flow = ember_scatter_flow(flow.gb, heading, wind, open_sea, channel, ember_region_motion[region * 4 + 1].w);
			optical_flow = ember_scatter_rotate(optical_flow, ember_region_motion[region * 4 + 2].x);
			lake_bank = (1.0 - max(sea_band, channel)) * (1.0 - smoothstep(0.11, 0.61, wet));
			return_zone = max(return_zone, lake_bank * 0.53);
		}
		vec2 uphill = vec2(0.0);
		float slope = 0.0;
		if (return_zone > 0.001) {
			uphill = bank_rise(uv, dx, dz);
			slope = length(uphill);
			uphill /= max(slope, 0.035);
		}
		float backwash = return_zone * smoothstep(0.007, 0.078, -rise)
			* (1.0 - smoothstep(0.27 * back.y, back.y, wet)) * smoothstep(0.027, 0.085, slope)
			* smoothstep(0.0, 0.18, back.x);
		backwash = max(backwash, swash.z * return_zone * smoothstep(0.02, 0.10, slope)
			* smoothstep(0.02, 0.22, back.x) * (1.0 - smoothstep(0.18, back.y, wet)));
		vec2 midpoint = uv - 0.5 * flow.gb * step_seconds * runoff_caustic_frame.zw;
		vec2 velocity = textureLod(ember_flow, midpoint, 0.0).gb;
		if (ember_scatter_water_look) {
			// A resolved swash still feeds and carries foam; the optical
			// drift makes the slow stream and eddies readable at game scale.
			velocity = mix(velocity, optical_flow, mix(0.35, 0.90, channel));
		}
		vec2 along = vec2(-uphill.y, uphill.x);
		float shear = 0.0;
		if (backwash > 0.001) {
			float normal_speed = dot(velocity, uphill);
			float retreat_speed = max(-rise, 0.0) / max(slope, 0.10);
			// Project the speed variation onto the bank so it stays coherent along the return flow.
			vec2 bank = world + uphill * clamp(static_depth / max(slope, 0.10), -0.5, 2.9);
			float lane = smoothstep(0.22, 0.78, ember_foam_shoal_noise(bank * 1.55 + vec2(2.7, 0.4)));
			float draw = (0.30 + 3.9 * retreat_speed) * max(0.05, 1.0 + (mix(0.47, 1.43, lane) - 1.0) * back.z) * back.x;
			float outward = min(max(-normal_speed, draw), 2.55 * max(1.0, back.x));
			velocity -= uphill * ((normal_speed + outward) * backwash);
			shear = backwash * smoothstep(0.18, 1.25, outward);
		}
		if (marine && return_zone > 0.001 && rise > 0.0) {
			float inward = min(1.35, rise / max(slope, 0.08));
			float shoal = 1.0 - smoothstep(0.08, 0.48, wet);
			velocity += uphill * max(0.0, inward * 0.45 - dot(velocity, uphill))
				* shoal * (1.0 - backwash) * return_zone;
		}
		if (ember_scatter_stock_optics && return_zone > 0.0) {
			float foam_motion = ember_region_motion[region * 4 + 3].w;
			velocity *= mix(1.0, clamp(foam_motion / 0.8, 0.0, 2.6), return_zone);
		}
		vec2 from = (world - velocity * step_seconds - previous_frame.xy) / previous_frame.zw;
		vec2 margin = min(from, 1.0 - from) * previous_frame.zw;
		float inside = smoothstep(0.0, 0.32, min(margin.x, margin.y));
		vec3 stored = textureLod(previous_foam, from, 0.0).rgb * inside;
		float water_support = smoothstep(0.002, 0.019, wet) * deck_guard;

		float carried = stored.r;
		float edge_loss = 0.0;
		if (shear > 0.025 && inside > 0.05) {
			// The faster surface draws out the seaward end of the same patch.
			vec2 trailing_uv = from + uphill * 0.128 / previous_frame.zw;
			float trailing = textureLod(previous_foam, trailing_uv, 0.0).r * inside;
			if (max(carried, trailing) > 0.018) {
				carried = return_foam_sample(from, along) * inside;
				float stretch = 1.0 - exp(-11.0 * back.w * shear * step_seconds);
				// Split off the thinner tips as they lose bubbles into the surrounding water.
				carried += max(trailing * 0.91 - carried, 0.0) * stretch;
				vec2 across_flow = along * 0.108 / previous_frame.zw;
				float a = textureLod(previous_foam, from + across_flow, 0.0).r;
				float b = textureLod(previous_foam, from - across_flow, 0.0).r;
				edge_loss = max(carried - min(a, b), 0.0) * (0.60 * shear * retention.x);
			}
		}
		float persistent_film = sqrt(backwash);
		float decay = mix(0.54, 0.12 / retention.y, persistent_film) / retention.z;
		float drain = mix(0.085, 0.013 / retention.y, persistent_film) * retention.w / retention.z;
		float foam = max(0.0, carried - (drain + edge_loss) * step_seconds)
			* exp(-decay * step_seconds) * water_support;

		float air_birth = max(0.0, flow.a - stored.g * exp(-1.2 * step_seconds));
		float air_source = smoothstep(0.003, 0.022, air_birth) * smoothstep(0.014, 0.15, flow.a);
		float speed = length(flow.gb);
		float compression = 0.0;
		float shore_source = 0.0;
		float crest_source = 0.0;
		if (speed > 0.018 && flow.r > 0.010) {
			vec2 u0 = textureLod(ember_flow, uv - dx, 0.0).gb;
			vec2 u1 = textureLod(ember_flow, uv + dx, 0.0).gb;
			vec2 v0 = textureLod(ember_flow, uv - dz, 0.0).gb;
			vec2 v1 = textureLod(ember_flow, uv + dz, 0.0).gb;
			float convergence = max(0.0, u0.x - u1.x + v0.y - v1.y);
			compression = smoothstep(0.02, 0.40, convergence);
			// A convex, compressing crest can release bubbles at any depth.
			float adjacent_level = 0.25 * (
				textureLod(ember_levels, uv - dx, 0.0).x + textureLod(ember_levels, uv + dx, 0.0).x
				+ textureLod(ember_levels, uv - dz, 0.0).x + textureLod(ember_levels, uv + dz, 0.0).x
			);
			float convex = max(0.0, water.x - adjacent_level);
			float shallow = 1.0 - smoothstep(0.36, 1.24, wet);
			float crest = convex + shallow * 0.009 * smoothstep(0.022, 0.16, rise);
			float energy = convergence * speed * crest;
			crest_source = smoothstep(0.000019, 0.00023, energy);
			crest_source *= mix(smoothstep(0.003, 0.038, convex),
				max(smoothstep(0.004, 0.035, convex), smoothstep(0.015, 0.075, rise)), shallow);
		}
		if (coast > 0.001 && !marine) {
			vec2 front = shoreline_breaker(world, stored_load, static_depth, wet, rise,
				flow.gb, uphill, slope, compression, breaker);
			shore_source = front.x;
			next.a = front.y;
		}
		float edge_support = smoothstep(0.0, 0.022, inside_water);
		// In stream beds, entrained solver air alone would repaint the
		// entire shallow bank on every tick. Let visible crests release it.
		if (ember_scatter_stock_optics) {
			float natural_stream = max(0.0, channel - hard_channel);
			air_source *= mix(1.0, smoothstep(0.24, 0.73, crest_source) * 0.58, natural_stream);
		}
		float breaking = mix(max(air_source * sources.y, crest_source * sources.x), shore_source, coast);
		float swash_crest = swash.y * (1.0 - smoothstep(0.20, 0.78, wet));
		breaking = max(breaking, swash_crest * mix(0.84, 0.40, float(region == 4)));
		float stirring = max(max(swash_crest, clamp(shore_source, 0.0, 1.0)), smoothstep(-0.020, 0.13, rise));
		if (ember_scatter_water_look && !marine) {
			float shallows = 1.0 - smoothstep(0.08, 0.50, wet);
			float stream_break = channel * mix(0.26, 1.0, sources.w) * smoothstep(0.04, 0.69, speed);
			stream_break *= max(crest_source, shallows * smoothstep(0.012, 0.12, rise));
			float wall_channel = ember_scatter_stock_optics ? hard_channel : channel;
			if (wall_channel > 0.10 && length(optical_flow) > 0.035) {
				// Masonry can go straight from dry to a deep channel cell.
				// Read the edge across the current so bridges along the flow
				// do not become foam sources across the whole canal.
				vec2 along_channel = normalize(optical_flow);
				vec2 bank = vec2(-along_channel.y, along_channel.x) * runoff_caustic_frame.zw;
				float near_wall = min(textureLod(ember_levels, uv + bank * 0.72, 0.0).y,
					textureLod(ember_levels, uv - bank * 0.72, 0.0).y);
				float wall = 1.0 - smoothstep(0.06, 0.59, near_wall);
				vec2 pulse_uv = (world - optical_flow * visible_wave_time) * 0.39;
				float pulse = textureLod(ember_scatter_foam_noise, pulse_uv, 0.0).r;
				float agitation = smoothstep(0.29, 0.67, pulse);
				stream_break = max(stream_break, wall * wall_channel * agitation * mix(0.47, 0.79, sources.w));
			}
			float visual_break = 0.0;
			if (open_sea > 0.06 || lake_bank > 0.02) {
				vec4 sea_motion = ember_region_motion[4];
				vec4 lake_motion = ember_region_motion[region * 4];
				float wave = wave_pattern(world, visible_wave_time, open_sea > 0.5 ? sea_motion : lake_motion);
				if (ember_scatter_stock_optics && open_sea > 0.5) {
					wave = ember_ocean_wave(world, visible_wave_time, sea_motion).x * (1.0 - coast);
				}
				float lapping = lake_bank * smoothstep(0.065, 0.20, wave)
					* smoothstep(0.0, 0.36, lake_motion.x) * 0.59;
				float wave_face = smoothstep(0.023, 0.17, wave / max(0.35, breaker.x));
				float marine_break = wave_face * open_sea * smoothstep(0.10, 0.60, sea_motion.x)
					* mix(0.43, 0.93, coast) * sources.x;
				visual_break = max(lapping, marine_break);
			}
			breaking = max(breaking, max(stream_break, visual_break));
			stirring = max(stirring, channel * smoothstep(0.05, 0.49, length(optical_flow)) * 0.68);
		}
		float advancing_lip = 1.0 - smoothstep(0.018, 0.112, -rise);
		stirring = max(stirring, 0.55 * smoothstep(0.17, 0.62, speed)) * advancing_lip;
		float edge_depth = edge.y;
		if (!marine && edge.x > 0.0 && wet < edge.y * 1.9 + 0.20) {
			edge_depth = ember_foam_edge_depth(world, flow.gb, edge);
		}
		float lip = 0.0;
		float lip_threads = 0.0;
		float feather = edge_depth + 0.075 * birth.y;
		if (!marine && edge.x > 0.0 && wet < feather) {
			float edge_source = edge.x * birth.y * stirring;
			lip = 0.37 * edge_source * ember_foam_edge_band(wet, edge_depth, edge.z);
			// Seed the cellular stretch continuously from the same wet edge.
			lip_threads = 0.48 * edge_source * (1.0 - smoothstep(edge_depth * 0.40, feather, wet));
		}
		float wet_lip = smoothstep(0.002, 0.009, wet) * deck_guard * edge_support;
		if (marine) {
			if (beach && wet < 0.19) {
				front_mass = marine_front_birth(world, wet, previous_wet, rise, uphill, slope,
					edge_support, edge, birth, breaker);
				foam = max(foam, front_mass);
			}
			// Active offshore breakers still require simulated convergence and a raised crest.
			float breaker_mass = crest_source * open_sea * smoothstep(0.65, 1.2, static_depth) * sources.x;
			float offshore = 1.0 - exp(-birth.w * breaker_mass * step_seconds);
			foam += max(birth.z * breaker_mass - foam, 0.0) * offshore * water_support;
		} else if (max(breaking, lip_threads) > 0.001 && birth.z > 0.0 && birth.w > 0.0) {
			vec4 pattern = ember_foam_profile(region, FOAM_PATTERN);
			float thread;
			if (ember_scatter_water_look) {
				float energy = clamp(breaking + lip_threads * 0.75 + compression * 0.25, 0.0, 1.0);
				vec2 reshaped = world - optical_flow * rise * 0.46 * pattern.w;
				thread = ember_scatter_break_pattern(reshaped, velocity, channel, energy, pattern);
				float bank_break = max(swash_crest, shore_source * coast);
				if (ember_scatter_stock_optics && bank_break > 0.0) {
					vec4 surf = ember_region_motion[region * 4 + 3];
					float energy_at_bank = ember_swash_foam_energy(bank_break);
					float film = ember_swash_film(world, pattern, surf, ember_region_motion[region * 4 + 2].w, energy_at_bank);
					float lip_join = 1.0 - smoothstep(edge_depth * 0.45, edge_depth + 0.097, wet);
					float bank_film = mix(film, 0.94, lip_join * min(1.0, birth.y));
					float film_gain = min(1.0, surf.x / 0.66);
					float weight = energy_at_bank * film_gain;
					thread = mix(thread, bank_film, weight);
					breaking = max(breaking, energy_at_bank * film_gain * 0.83);
				}
			} else {
				thread = foam_thread(world, wet / max(0.45, foam_line_width), flow.gb, rise, compression,
					pattern, breaker.w);
			}
			float deposit = birth.z * mix(0.83, 0.65, smoothstep(0.11, 0.65, wet));
			float coverage = 1.0 - exp(-birth.w * (breaking + lip_threads) * water_support * edge_support * step_seconds);
			foam += max(deposit * thread - foam, 0.0) * coverage;
		}
		float lip_feed = 1.0 - exp(-birth.w * stirring * step_seconds);
		foam += max(lip * wet_lip - foam, 0.0) * lip_feed;
		foam = max(foam, wading_contact(world) * water_support * sources.z);
		next.r = clamp(foam, 0.0, 1.0);
	}
	if (!clear_state && beach) {
		if (length(incline) < 0.008) {
			incline = ember_swash_rise(ember_floor, uv, runoff_caustic_frame.zw * ember_cell);
		}
		vec2 deposit = marine_beach_history(world, wet, incline, front_mass, ember_foam_profile(region, FOAM_RETENTION));
		next.r = clamp(max(next.r, deposit.x), 0.0, 1.0);
		next.a = clamp(deposit.y, 0.0, 1.0);
	}
	COLOR = next;
}
