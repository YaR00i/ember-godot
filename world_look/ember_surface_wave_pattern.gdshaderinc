#include "res://world_look/ember_scatter_water_look.gdshaderinc"

uniform sampler2D wave_a;
uniform sampler2D wave_b;
uniform vec2 wave_move_direction_a = vec2(-1.0, 0.0);
uniform vec2 wave_move_direction_b = vec2(0.0, 1.0);
uniform float wave_noise_scale_a = 15.0;
uniform float wave_noise_scale_b = 15.0;
uniform float wave_time_scale_a = 0.15;
uniform float wave_time_scale_b = 0.15;
uniform float wave_height_scale = 1.0;

// The shore and open water keep the same carrier clock.
vec2 ember_ocean_heading(vec4 motion) {
	return normalize(ember_scatter_rotate(wave_move_direction_a, motion.z) + vec2(0.0001, 0.0));
}

float ember_ocean_number(vec4 motion) {
	return 6.2831853 / (8.4 * max(motion.y, 0.5));
}

float ember_ocean_speed(float k, vec4 motion) {
	return 0.73 * sqrt(9.81 * k) * motion.w;
}

// Stable integer mixing shared with EmberWaterSurfaceWave. It also keeps
// negative world coordinates consistent between the shader and flotation.
uint ember_standing_seed(ivec2 cell) {
	uint seed = uint(cell.x) * 0x27d4eb2du ^ uint(cell.y) * 0x165667b1u;
	seed = (seed ^ (seed >> 16u)) * 0x7feb352du;
	seed = (seed ^ (seed >> 15u)) * 0x45d9f3bu;
	return seed ^ (seed >> 16u);
}

vec3 ember_standing_patch(ivec2 cell, vec2 offset, float clock) {
	uint seed = ember_standing_seed(cell);
	vec2 jitter = vec2(float(seed & 255u), float((seed >> 8u) & 255u)) / 255.0;
	vec2 delta = offset - (jitter - 0.5) * 0.09;
	float radius = mix(0.52, 0.63, float((seed >> 16u) & 15u) / 15.0);
	float inverse_radius_squared = 1.0 / (radius * radius);
	float support = max(0.0, 1.0 - dot(delta, delta) * inverse_radius_squared);
	float rhythm = mix(1.63, 2.73, float((seed >> 20u) & 15u) / 15.0);
	float phase = float(seed >> 24u) * (6.2831853 / 256.0);
	float amplitude = 0.48 * sin(clock * rhythm + phase);
	// The cubic radial envelope and its gradient vanish at the boundary.
	// Its center stays fixed as the water above it rises and falls.
	return amplitude * support * support
		* vec3(support, -6.0 * inverse_radius_squared * delta);
}

vec3 ember_wave_lattice(vec2 lattice, float clock) {
	// Nonparallel bends irregularly space the centers in wave coordinates.
	const vec2 frequency_a = vec2(0.82, 1.77);
	const vec2 frequency_b = vec2(-1.51, 0.63);
	const vec2 offset_a = vec2(0.38, -0.21);
	const vec2 offset_b = vec2(0.19, 0.35);
	float phase_a = dot(lattice, frequency_a) + 1.1;
	float phase_b = dot(lattice, frequency_b) + 2.4;
	vec2 local = lattice + offset_a * sin(phase_a) + offset_b * sin(phase_b);
	const float skew = 0.3660254;
	const float unskew = 0.2113249;
	ivec2 cell = ivec2(floor(local + (local.x + local.y) * skew));
	vec2 at = local - vec2(cell) + float(cell.x + cell.y) * unskew;
	ivec2 middle = at.x >= at.y ? ivec2(1, 0) : ivec2(0, 1);
	// A patch is too small to reach outside its adjacent triangles, even
	// with jitter, so three overlapping patches cover each point.
	vec3 wave = ember_standing_patch(cell, at, clock)
		+ ember_standing_patch(cell + middle, at - vec2(middle) + unskew, clock)
		+ ember_standing_patch(cell + ivec2(1), at - 1.0 + 2.0 * unskew, clock);
	vec2 gradient = wave.yz + frequency_a * (dot(wave.yz, offset_a) * cos(phase_a))
		+ frequency_b * (dot(wave.yz, offset_b) * cos(phase_b));
	return vec3(wave.x, gradient);
}

vec3 ember_standing_wave(vec2 world, float clock, vec4 motion, float spacing) {
	vec2 wind = ember_ocean_heading(motion);
	vec2 across = vec2(-wind.y, wind.x);
	float length_scale = max(motion.y, 0.5);
	vec2 scale = vec2(1.0, 1.18) / (length_scale * spacing);
	vec2 lattice = vec2(dot(world, wind), dot(world, across)) * scale;
	vec3 wave = ember_wave_lattice(lattice, clock * motion.w / sqrt(length_scale));
	vec2 slope = wave.yz * scale;
	return vec3(wave.x, wind * slope.x + across * slope.y) * motion.x;
}

vec3 ember_ocean_wave(vec2 world, float clock, vec4 motion) {
	return ember_standing_wave(world, clock, motion, 4.7);
}

vec3 ember_calm_wave(vec2 world, float clock, vec4 motion) {
	return ember_standing_wave(world, clock, motion, 2.7);
}

vec3 ember_watercourse_swell(vec2 world, float station, vec2 heading, float clock,
		vec4 shared_motion, float height, float flow_speed) {
	// All connected reaches carry the same rough crests through their joins.
	// The lateral bend stays in world space and avoids straight crossbars.
	const vec2 bend_a = vec2(0.34, 0.23);
	const vec2 bend_b = vec2(-0.21, 0.31);
	float a = dot(world, bend_a) + 1.2;
	float b = dot(world, bend_b);
	float lateral = 0.68 * sin(a) + 0.58 * sin(b);
	float length_scale = max(shared_motion.y, 0.5);
	vec2 scale = vec2(1.0, 1.18) / (4.5 * length_scale);
	float travel = clock * 2.15 * shared_motion.w * flow_speed;
	vec3 wave = ember_wave_lattice(vec2(station - travel, lateral) * scale,
		clock * 0.36 * shared_motion.w / sqrt(length_scale));
	vec2 across = 0.68 * cos(a) * bend_a + 0.58 * cos(b) * bend_b;
	vec2 slope = wave.y * scale.x * heading + wave.z * scale.y * across;
	return vec3(wave.x, slope) * min(1.65, 10.8 * height);
}

float ember_course_lake_mix(vec2 world, float station, vec4 lake_bounds) {
	if (any(lessThanEqual(lake_bounds.zw, lake_bounds.xy))) return 0.0;
	vec2 outside = max(lake_bounds.xy - world, world - lake_bounds.zw);
	float distance = max(outside.x, outside.y);
	return (1.0 - smoothstep(0.0, 4.4, station)) * (1.0 - smoothstep(0.0, 4.4, distance));
}

float wave_pattern(vec2 world_xz, float wave_time, vec4 motion) {
	// Both fields stay fixed in world space while each region sets length,
	// direction and speed. The foam pass samples these same visible crests.
	vec2 uv_a = world_xz / (wave_noise_scale_a * motion.y)
		+ ember_scatter_rotate(wave_move_direction_a, motion.z) * wave_time * wave_time_scale_a * motion.w;
	vec2 uv_b = world_xz / (wave_noise_scale_b * motion.y)
		+ ember_scatter_rotate(wave_move_direction_b, motion.z) * wave_time * wave_time_scale_b * motion.w;
	return (texture(wave_a, uv_a).y + texture(wave_b, uv_b).y) * 0.5 - 0.5;
}

float wave_amplitude(float marine, float depth) {
	return wave_height_scale * mix(0.14, 0.87, marine) * smoothstep(0.11, 0.95, depth);
}
