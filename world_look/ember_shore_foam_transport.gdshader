shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://world_look/ember_runoff_shore.gdshaderinc"
#include "res://world_look/ember_runoff_cells.gdshaderinc"
#include "res://world_look/ember_runoff_region_lookup.gdshaderinc"
#include "res://world_look/ember_foam_profiles.gdshaderinc"

uniform sampler2D previous_foam : filter_linear, repeat_disable;
uniform sampler2D shore_detail_ground : filter_linear, repeat_disable;
uniform sampler2D ember_levels : filter_linear, repeat_disable;
uniform sampler2D ember_flow : filter_linear, repeat_disable;
uniform sampler2D ember_floor : filter_linear, repeat_disable;
uniform vec4 runoff_caustic_frame;
uniform vec4 foam_frame;
uniform vec4 previous_frame;
uniform bool shore_detail_enabled = true;
uniform float step_seconds;
uniform bool clear_state;
uniform float foam_line_width = 1.0;
uniform float ember_sea = 0.0;
uniform vec4 ember_lake_bounds = vec4(0.0);
uniform float ember_lake_level = 0.0;
uniform int foot_count = 0;
uniform vec4 foot_marks[8];
uniform vec2 foot_headings[8];

// The history stores visible foam, native air, signed depth, and accumulated breaker load.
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

void fragment() {
	vec2 world = foam_frame.xy + UV * foam_frame.zw;
	vec2 uv = (world - runoff_caustic_frame.xy) * runoff_caustic_frame.zw;
	float inside_water = min(min(uv.x, uv.y), min(1.0 - uv.x, 1.0 - uv.y));
	vec4 water = textureLod(ember_levels, uv, 0.0);
	vec4 flow = textureLod(ember_flow, uv, 0.0);
	vec2 bed = terrain_height(world, uv);
	float deck_guard = smoothstep(water.x - 0.06, water.x, bed.y);
	float wet = mix(water.y, water.x - bed.x, deck_guard);
	vec4 next = vec4(0.0, flow.a, wet, 0.0);
	if (!clear_state && inside_water > 0.0 && wet > 0.002 && wet < 9.0 && deck_guard > 0.01) {
		vec2 last_here = (world - previous_frame.xy) / previous_frame.zw;
		vec2 past_margin = min(last_here, 1.0 - last_here) * previous_frame.zw;
		float rise = 0.0;
		float stored_load = 0.0;
		if (min(past_margin.x, past_margin.y) > 0.32) {
			vec2 local_history = textureLod(previous_foam, last_here, 0.0).ba;
			rise = clamp((wet - local_history.x) / max(step_seconds, 0.001), -0.65, 1.0);
			stored_load = local_history.y;
		}
		int region = ember_runoff_region(uv, world, water.x, water.w, ember_sea, ember_lake_bounds, ember_lake_level);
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
		vec2 midpoint = uv - 0.5 * flow.gb * step_seconds * runoff_caustic_frame.zw;
		vec2 velocity = textureLod(ember_flow, midpoint, 0.0).gb;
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
		if (coast > 0.001) {
			vec2 front = shoreline_breaker(world, stored_load, static_depth, wet, rise,
				flow.gb, uphill, slope, compression, breaker);
			shore_source = front.x;
			next.a = front.y;
		}
		float edge_support = smoothstep(0.0, 0.022, inside_water);
		float breaking = mix(max(air_source * sources.y, crest_source * sources.x), shore_source, coast);
		float stirring = max(clamp(shore_source, 0.0, 1.0), smoothstep(-0.020, 0.13, rise));
		float advancing_lip = 1.0 - smoothstep(0.018, 0.112, -rise);
		stirring = max(stirring, 0.55 * smoothstep(0.17, 0.62, speed)) * advancing_lip;
		float edge_depth = edge.y;
		if (edge.x > 0.0 && wet < edge.y * 1.9 + 0.20) {
			edge_depth = ember_foam_edge_depth(world, flow.gb, edge);
		}
		float lip = 0.0;
		float ledge = 0.0;
		if (edge.x > 0.0 && wet < edge_depth + 0.20) {
			lip = ember_foam_edge_band(wet, edge_depth, edge.z);
			// A share of the growing lip enters the foam history. Its visible skin stays at the wet edge.
			lip *= 0.37 * edge.x * birth.y * stirring;
			ledge = 0.48 * edge.x * birth.y * stirring * smoothstep(0.32 * edge_depth, edge_depth, wet);
			ledge *= 1.0 - smoothstep(edge_depth, edge_depth + 0.075 * birth.y + 0.015, wet);
		}
		float wet_lip = smoothstep(0.002, 0.009, wet) * deck_guard * edge_support;
		if (max(breaking, ledge) > 0.001 && birth.z > 0.0 && birth.w > 0.0) {
			vec4 pattern = ember_foam_profile(region, FOAM_PATTERN);
			float thread = foam_thread(world, wet / max(0.45, foam_line_width), flow.gb, rise, compression,
				pattern, breaker.w);
			float deposit = birth.z * mix(0.83, 0.65, smoothstep(0.11, 0.65, wet));
			float coverage = 1.0 - exp(-birth.w * (breaking + ledge) * water_support * edge_support * step_seconds);
			foam += max(deposit * thread - foam, 0.0) * coverage;
		}
		float lip_feed = 1.0 - exp(-birth.w * stirring * step_seconds);
		foam += max(lip * wet_lip - foam, 0.0) * lip_feed;
		foam = max(foam, wading_contact(world) * water_support * sources.z);
		next.r = clamp(foam, 0.0, 1.0);
	}
	COLOR = next;
}
