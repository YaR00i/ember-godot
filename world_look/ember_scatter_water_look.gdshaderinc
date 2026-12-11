// Foam atlas and overlapping flow phases adapted from Terrain3D Scatter 0.8.0.
// The addon's license is in res://addons/terrain3d_scatter/LICENSE.
uniform bool ember_scatter_water_look = false;
uniform bool ember_scatter_stock_optics = false;
uniform sampler2D ember_scatter_foam_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D ember_scatter_foam_lace : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ember_scatter_normal_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ember_scatter_normal_b : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 ember_scatter_absorption = vec3(0.42, 0.11, 0.075);
uniform float ember_scatter_turbidity = 4.0;

vec2 ember_scatter_rotate(vec2 direction, float angle) {
	float sine = sin(angle);
	float cosine = cos(angle);
	return vec2(cosine * direction.x - sine * direction.y,
		sine * direction.x + cosine * direction.y);
}

float ember_scatter_marine(float sea_weight, float coast) {
	return max(smoothstep(0.78, 0.99, sea_weight), coast);
}

float ember_scatter_channel(vec4 course, float sea_weight, float marine) {
	return max(clamp(length(course.ba), 0.0, 1.0) * (1.0 - sea_weight),
		smoothstep(0.15, 0.65, course.r) * (1.0 - marine));
}

vec2 ember_scatter_flow(vec2 current, vec2 axis, vec2 wave_direction, float marine,
		float channel, float flow_speed) {
	float speed = length(current);
	// At low speeds the authored axis keeps the optical motion legible in
	// a broad canal. A resolved current can change its direction.
	vec2 direction = current / max(speed, 0.0001);
	float resolved = smoothstep(0.024, 0.115, speed);
	vec2 downstream = mix(axis, direction, resolved);
	vec2 stream = downstream * mix(0.36, 1.15, smoothstep(0.012, 0.74, speed));
	if (ember_scatter_stock_optics) {
		// In the flat part of a paved channel, weak numerical eddies must
		// not turn the texture flow across the authored river course.
		float guided = smoothstep(0.05, 0.55, length(axis)) * (1.0 - smoothstep(0.16, 0.55, speed));
		vec2 course = mix(downstream, axis, guided);
		float visible_speed = mix(1.08, 2.065, smoothstep(0.035, 1.15, speed));
		stream = course * max(visible_speed, speed);
		// The course's fallback is only for flowing water. Open water has no
		// authored optical current to carry its resting ripple field.
		return mix(current, stream, channel) * flow_speed;
	}
	vec2 drift = normalize(wave_direction + vec2(0.0001)) * mix(0.048, 0.24, marine);
	return mix(current + drift, stream, channel) * flow_speed;
}

// Two overlapping phases and adjacent speed bands from Terrain3D Scatter.
vec3 ember_scatter_normal_phase(sampler2D maps, vec2 world, vec2 travel, float cycle, float size) {
	float a = fract(cycle);
	float b = fract(cycle + 0.5);
	float weight = 1.0 - abs(1.0 - 2.0 * a);
	vec3 first = texture(maps, (world - travel * a) / size).rgb;
	vec3 second = texture(maps, (world - travel * b) / size + vec2(0.37, 0.61)).rgb;
	return mix(second, first, weight) * 2.0 - 1.0;
}

vec3 ember_scatter_current_normal(vec2 world, vec2 current, float clock, float steep) {
	const float period = 1.60;
	const vec4 speeds = vec4(0.0, 0.8, 2.2, 6.0);
	float speed = length(current);
	float band = speed < 0.8 ? speed / 0.8 : (speed < 2.2 ? 1.0 + (speed - 0.8) / 1.4
		: 2.0 + clamp((speed - 2.2) / 3.8, 0.0, 1.0));
	int lo = min(int(band), 2);
	float blend = band - float(lo);
	float cycle = clock / period;
	vec2 direction = current / max(speed, 0.0001);
	vec2 travel = direction * (speeds[lo] * period);
	vec3 low = ember_scatter_normal_phase(ember_scatter_normal_a, world, travel, cycle, 7.0);
	vec3 high = ember_scatter_normal_phase(ember_scatter_normal_b, world, travel * 1.25, cycle + 0.25, 1.6);
	if (blend > 0.01) {
		vec2 faster = direction * (speeds[lo + 1] * period);
		low = mix(low, ember_scatter_normal_phase(ember_scatter_normal_a, world, faster, cycle, 7.0), blend);
		high = mix(high, ember_scatter_normal_phase(ember_scatter_normal_b, world, faster * 1.25,
			cycle + 0.25, 1.6), blend);
	}
	return normalize(vec3(low.xy + high.xy * mix(0.60, 1.25, steep), low.z * high.z));
}

vec2 ember_scatter_foam_phase(vec2 at, vec2 flow, float channel, vec4 pattern) {
	at *= 0.62 / max(0.16, pattern.x);
	vec2 heading = flow / max(length(flow), 0.001);
	vec2 across = vec2(-heading.y, heading.x);
	vec2 grain_uv = at * 0.41;
	float broad = texture(ember_scatter_foam_noise, grain_uv).r;
	float fine = texture(ember_scatter_foam_noise, grain_uv * 2.23 + vec2(0.51, 0.13)).r;
	// Make threads longer downstream without a grid aligned to world axes.
	vec2 stretched = at - heading * dot(at, heading) * channel * 0.34;
	stretched += across * (broad - fine) * 0.36 * pattern.z;
	vec2 lace_uv = stretched * mix(0.92, 1.27, channel);
	float lace = texture(ember_scatter_foam_lace, lace_uv).r;
	float footprint = length(fwidth(lace_uv));
	float wall = 1.0 - smoothstep(0.042, 0.042 + 0.088 * pattern.y + min(0.09, footprint * 0.9), lace);
	wall = mix(wall, 0.30, smoothstep(0.055, 0.26, footprint));
	return vec2(broad * 0.70 + fine * 0.30, wall);
}

float ember_scatter_foam(vec2 world_xz, vec2 flow, float clock, float channel, float cover, vec4 pattern) {
	// At a reset only the phase with zero weight wraps.
	float phase = fract(clock / 2.35);
	float other = fract(phase + 0.5);
	float fade = abs(phase * 2.0 - 1.0);
	vec2 a = ember_scatter_foam_phase(world_xz - flow * phase * 2.35, flow, channel, pattern);
	vec2 b = ember_scatter_foam_phase(world_xz - flow * other * 2.35, flow, channel, pattern);
	float threshold = mix(0.76, 0.28, cover);
	float foam_a = smoothstep(threshold - 0.12, threshold + 0.19, a.x) * mix(a.y, 0.72, cover * cover * 0.42);
	float foam_b = smoothstep(threshold - 0.12, threshold + 0.19, b.x) * mix(b.y, 0.72, cover * cover * 0.42);
	return mix(foam_a, foam_b, fade) * min(1.0, cover * 1.32);
}

float ember_scatter_break_pattern(vec2 world, vec2 flow, float channel, float energy, vec4 pattern) {
	// Generate only at an active breaker. The world-space history moves
	// this shape thereafter, including through the recession of the wave.
	vec2 shape = ember_scatter_foam_phase(world, flow, channel, pattern);
	float threshold = mix(0.68, 0.30, clamp(energy, 0.0, 1.0));
	float patch = smoothstep(threshold - 0.12, threshold + 0.19, shape.x);
	return patch * mix(shape.y, 0.65, smoothstep(0.48, 0.95, energy) * 0.38);
}

vec3 ember_scatter_water_color(vec3 bottom, float path, float channel, float marine) {
	vec3 absorption = mix(vec3(0.66, 0.26, 0.24), vec3(1.38, 0.71, 0.59), channel);
	absorption = mix(absorption, vec3(0.69, 0.36, 0.25), marine);
	vec3 volume = mix(vec3(0.038, 0.15, 0.127), vec3(0.018, 0.097, 0.070), channel);
	volume = mix(volume, vec3(0.035, 0.146, 0.208), marine);
	vec3 transmission = exp(-absorption * clamp(path, 0.0, 40.0));
	return mix(volume, bottom, transmission);
}

vec3 ember_scatter_stock_transmission(float path, float density, float channel, float marine) {
	// Beer–Lambert as in the Scatter material. A continuous rise to the
	// coastal palette keeps the river mouth free of a hard region border.
	vec3 absorption = mix(ember_scatter_absorption, vec3(0.40, 0.21, 0.13), marine);
	float turbidity = ember_scatter_turbidity * mix(mix(0.59, 1.0, channel), 0.66, marine);
	return exp(-absorption * (1.0 + turbidity) * clamp(path, 0.0, 40.0) * density);
}
