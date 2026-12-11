#include "res://world_look/ember_runoff_cells.gdshaderinc"

uniform sampler2D runoff_caustic_field : filter_linear, repeat_disable;
uniform vec4 runoff_caustic_frame;
uniform float runoff_caustic_cell = 0.5;
uniform vec3 runoff_sun_direction = vec3(-0.4, 0.67, 0.63);
uniform float runoff_caustic_time = 0.0;
uniform float runoff_caustic_line_width : hint_range(0.65, 1.65) = 1.0;
uniform float runoff_caustic_edge_softness : hint_range(0.0, 1.0) = 1.0;
uniform float runoff_caustic_roundness : hint_range(0.0, 1.0) = 1.0;
uniform float runoff_caustic_pattern_size : hint_range(0.5, 2.5) = 1.0;
uniform float runoff_caustic_contrast : hint_range(0.0, 1.25) = 1.0;
uniform float runoff_caustic_grid_blend : hint_range(0.0, 1.0) = 0.0;
uniform float runoff_caustic_corner_softness : hint_range(0.0, 1.0) = 0.45;
uniform float runoff_caustic_cell_shape_variation : hint_range(0.0, 1.0) = 1.0;
uniform float runoff_caustic_cell_brightness_variation : hint_range(0.0, 1.0) = 0.45;

vec2 runoff_caustic_uv(vec2 ground_xz) {
	return (ground_xz - runoff_caustic_frame.xy) * runoff_caustic_frame.zw;
}

vec2 runoff_caustic_projection(vec3 bed, vec2 uv, float depth) {
	vec2 texel = 1.0 / vec2(textureSize(runoff_caustic_field, 0));
	vec2 slope = vec2(
		textureLod(runoff_caustic_field, uv + vec2(texel.x, 0.0), 0.0).r
			- textureLod(runoff_caustic_field, uv - vec2(texel.x, 0.0), 0.0).r,
		textureLod(runoff_caustic_field, uv + vec2(0.0, texel.y), 0.0).r
			- textureLod(runoff_caustic_field, uv - vec2(0.0, texel.y), 0.0).r
	) / (2.0 * runoff_caustic_cell);
	vec2 sun_shift = runoff_sun_direction.xz / max(runoff_sun_direction.y + 0.45, 0.45);
	vec2 offset = (sun_shift * 0.38 - slope * 0.85) * min(depth, 1.25);
	return bed.xz + offset * (0.11 / max(0.11, length(offset)));
}

vec2 runoff_caustic_point(vec2 projected, float time) {
	vec2 point = vec2(dot(projected, vec2(0.93, -0.37)), dot(projected, vec2(0.37, 0.93)));
	point += vec2(sin(point.y * 1.2 + time * 0.93), sin(point.x * 1.05 - time * 0.87)) * 0.20;
	point += vec2(sin(dot(projected, vec2(1.42, 0.66)) - time * 1.13),
		sin(dot(projected, vec2(-0.58, 1.56)) + time * 1.26)) * 0.075;
	return point;
}

float runoff_caustic_pools(vec2 tile, vec2 local) {
	float width_squared = runoff_caustic_line_width * runoff_caustic_line_width;
	float light = 1.0;
	for (int z = -1; z <= 1; ++z) {
		for (int x = -1; x <= 1; ++x) {
			vec2 cell_offset = vec2(float(x), float(z));
			vec3 site = runoff_cell_site(tile + cell_offset);
			vec2 delta = cell_offset + 0.16 + site.xy * 0.68 - local;
			float aspect = mix(0.80, 1.20, site.x);
			vec2 shape = vec2(delta.x * aspect, delta.y / aspect + (site.y - 0.5) * 0.32 * delta.x);
			float radius_squared = dot(shape, shape);
			float diamond = abs(shape.x) + abs(shape.y);
			float profile_radius = mix(diamond * diamond, radius_squared, runoff_caustic_roundness);
			float spread = mix(5.5, 9.8, site.y) * width_squared;
			float strength = mix(0.45, 0.77, site.z * site.z) * runoff_caustic_contrast;
			float pool = exp2(-profile_radius * spread);
			pool = mix(smoothstep(0.32, 0.68, pool), pool, runoff_caustic_edge_softness);
			// Cut off the soft tail before the seed can leave the neighborhood.
			pool *= 1.0 - smoothstep(0.62, 0.75, radius_squared);
			light *= 1.0 - strength * pool;
		}
	}
	return light;
}

float runoff_caustic_grid(vec2 tile, vec2 local) {
	vec3 nearest = vec3(4.0);
	float shade_sum = 0.0;
	float shade_weight = 0.0;
	for (int z = -1; z <= 1; ++z) {
		for (int x = -1; x <= 1; ++x) {
			vec2 cell_offset = vec2(float(x), float(z));
			vec3 site = runoff_cell_site(tile + cell_offset);
			vec2 delta = cell_offset + 0.5 + (site.xy - 0.5) * (0.64 * runoff_caustic_cell_shape_variation) - local;
			float distance_squared = dot(delta, delta);
			float runner_up = max(distance_squared, nearest.x);
			nearest = vec3(min(distance_squared, nearest.x), min(runner_up, nearest.y),
				min(max(runner_up, nearest.y), nearest.z));
			// Blend brightness across a cell border so it cannot jump when the nearest site changes.
			float influence = max(1.0 - distance_squared, 0.0);
			float weight = influence * influence;
			shade_sum += weight * site.z;
			shade_weight += weight;
		}
	}
	float edge = nearest.y - nearest.x;
	float corner_width = runoff_caustic_corner_softness * 0.35 * (1.0 - smoothstep(0.78, 0.98, nearest.y));
	float meeting = max(corner_width - (nearest.z - nearest.y), 0.0);
	edge = max(0.0, edge - meeting * meeting / max(4.0 * corner_width, 0.0001));
	float profile = edge / runoff_caustic_line_width;
	float profile_squared = profile * profile;
	float core = exp2(-105.0 * profile_squared);
	float halo = exp2(-12.0 * profile_squared);
	float highlight = mix(core, core * 0.36 + halo * 0.64, runoff_caustic_edge_softness);
	float shade = shade_sum / max(shade_weight, 0.0001);
	float darkness = mix(0.47, mix(0.21, 0.73, shade), runoff_caustic_cell_brightness_variation);
	return 1.0 - darkness * runoff_caustic_contrast * (1.0 - highlight);
}

float runoff_caustic_pattern(vec2 point) {
	vec2 tile = floor(point);
	vec2 local = fract(point);
	if (runoff_caustic_grid_blend <= 0.0) {
		return runoff_caustic_pools(tile, local);
	}
	float grid = runoff_caustic_grid(tile, local);
	if (runoff_caustic_grid_blend >= 1.0) {
		return grid;
	}
	return mix(runoff_caustic_pools(tile, local), grid, runoff_caustic_grid_blend);
}

float runoff_caustic_map(vec3 bed, vec2 uv, float depth, vec2 moving_focus) {
	vec2 projected = (runoff_caustic_projection(bed, uv, depth) + moving_focus)
		* (3.15 / max(runoff_caustic_pattern_size, 0.5));
	vec2 point = runoff_caustic_point(projected, runoff_caustic_time)
		+ vec2(0.10, -0.07) * runoff_caustic_time;
	return runoff_caustic_pattern(point);
}

float runoff_caustic_flowing_map(vec3 bed, vec2 uv, float depth, vec2 velocity, vec2 refraction, float clock) {
	vec2 projected = runoff_caustic_projection(bed, uv, depth) + refraction;
	float scale = 2.64 / max(runoff_caustic_pattern_size, 0.5);
	float evolution = clock * mix(0.72, 0.37, smoothstep(0.025, 0.42, length(velocity)));
	if (dot(velocity, velocity) < 0.0025) {
		return runoff_caustic_pattern(runoff_caustic_point(projected * scale, evolution));
	}
	// The phase with a hidden reset fades out completely before wrapping.
	// Keep distinct patterns in the two phases so their drift doesn't cancel.
	const float period = 3.2;
	float first = fract(clock / period);
	float second = fract(first + 0.5);
	float blend = smoothstep(0.0, 1.0, abs(2.0 * first - 1.0));
	vec2 a = runoff_caustic_point((projected - velocity * first * period) * scale, evolution);
	vec2 dither = vec2(2.7, -4.1) * smoothstep(0.05, 0.12, length(velocity));
	vec2 b = runoff_caustic_point((projected - velocity * second * period) * scale + dither, evolution);
	return mix(runoff_caustic_pattern(a), runoff_caustic_pattern(b), blend);
}

vec2 runoff_sun_ray_slope(vec3 water_normal) {
	vec3 bent = refract(-normalize(runoff_sun_direction), water_normal, 0.750);
	return bent.xz / max(0.38, -bent.y);
}

vec2 runoff_caustic_rotate(vec2 point, vec2 basis) {
	return vec2(dot(point, basis), dot(point, vec2(-basis.y, basis.x)));
}

vec2 runoff_crossing_caustics(vec2 projected, vec2 flow, float clock) {
	float scale = 2.64 / max(runoff_caustic_pattern_size, 0.5);
	float drift = smoothstep(0.026, 0.105, length(flow));
	const float period = 3.2;
	float first = fract(clock / period);
	float second = fract(first + 0.5);
	float blend = smoothstep(0.0, 1.0, abs(2.0 * first - 1.0));
	float age = clock * mix(0.72, 0.37, drift);

	// Independently shaped light ridges cross diagonally in the refracted
	// projection. The flowing reach adds the same downstream velocity to both.
	// In calm water only the local refraction and bounded shape changes
	// animate these ridges. An actual current translates both layers.
	vec2 advection = flow * (period * drift);
	vec2 a = runoff_caustic_rotate(projected - advection * first, vec2(0.84, 0.543)) * scale;
	vec2 b = runoff_caustic_rotate(projected - advection * second, vec2(0.58, -0.815)) * (scale * 1.34);
	float broad = runoff_caustic_pattern(runoff_caustic_point(a, age));
	float fine = runoff_caustic_pattern(runoff_caustic_point(b + vec2(2.7, -4.1), age * 0.83));
	vec2 light = smoothstep(vec2(0.71, 0.75), vec2(0.993, 0.998), vec2(broad, fine));
	return light * mix(vec2(1.0, 0.83), vec2(1.0 - blend, blend) * 1.54, drift);
}

float runoff_caustic_map(vec3 bed, vec2 uv, float depth) {
	return runoff_caustic_map(bed, uv, depth, vec2(0.0));
}
