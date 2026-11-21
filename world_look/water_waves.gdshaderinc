// Directional wave field from Ember, shaders/ember_water_wave.gdshaderinc.
float ember_water_hash(vec2 value) {
	// All callers hash lattice cells. Integer arithmetic gives the same node
	// value from either neighbouring cell; float/fract hashes can disagree
	// after GPU expression optimization and tear interpolated broad patches.
	uvec2 cell = uvec2(ivec2(value));
	uint hash = (cell.x * 1597334677u) ^ (cell.y * 3812015801u);
	hash = (hash ^ (hash >> 16u)) * 2246822519u;
	hash = (hash ^ (hash >> 13u)) * 3266489917u;
	hash = hash ^ (hash >> 16u);
	return float(hash & 16777215u) / 16777216.0;
}


float broad_value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 fraction = fract(point);
	fraction = fraction * fraction * (3.0 - 2.0 * fraction);
	float broad = mix(
		mix(ember_water_hash(cell), ember_water_hash(cell + vec2(1.0, 0.0)), fraction.x),
		mix(ember_water_hash(cell + vec2(0.0, 1.0)), ember_water_hash(cell + vec2(1.0)), fraction.x),
		fraction.y
	);
	return broad;
}


vec2 rotate_wave_direction(vec2 direction, float angle) {
	float sine = sin(angle);
	float cosine = cos(angle);
	return vec2(direction.x * cosine - direction.y * sine,
		direction.x * sine + direction.y * cosine);
}


vec2 shaped_wave(float phase, float sharpness) {
	// Return height and its phase derivative together, so sharpening a crest
	// also changes the normal that produces its light instead of painting an
	// unrelated bright stripe over a rounded wave.
	float sine = sin(phase);
	float base = max(sine * 0.5 + 0.5, 0.0001);
	float exponent = mix(1.0, 2.35, sharpness);
	return vec2(pow(base, exponent) * 2.0 - 1.0,
		exponent * pow(base, exponent - 1.0) * cos(phase));
}


vec3 natural_wave_state(vec2 point, float seconds) {
	// A compact directional spectrum: long swell owns the silhouette, a
	// neighbouring system breaks repetition, and two small components roughen
	// the edge. Low-frequency interference creates sets of stronger waves and
	// quieter gaps without per-cell random flicker.
	float direction_angle = radians(wave_direction_degrees);
	vec2 direction_a = vec2(cos(direction_angle), sin(direction_angle));
	vec2 side_a = vec2(-direction_a.y, direction_a.x);
	float spread = radians(wave_direction_spread);
	vec2 direction_b = rotate_wave_direction(direction_a, spread);
	vec2 direction_c = rotate_wave_direction(direction_a, -spread * 0.72 - 0.08);
	vec2 direction_d = rotate_wave_direction(direction_a, spread * 1.35 + 0.11);

	float time_phase = seconds * wave_speed;
	float variation = wave_scale_variation;
	float secondary_scale = mix(1.24, 1.72, variation);
	float detail_frequency = mix(2.25, 3.85, variation);
	float fine_scale = detail_frequency * 1.47;
	float bend = (broad_value_noise(point * 0.36 + vec2(13.2, 7.4)) - 0.5)
		* mix(0.30, 1.45, variation);
	float cross_bend = sin(dot(point, side_a) * 0.64 + time_phase * 0.08)
		* variation * 0.62;

	float group_a = sin(dot(point, direction_a) * 1.10 - time_phase * 0.16
		+ sin(dot(point, side_a) * 0.43) * 0.48) * 0.5 + 0.5;
	float group_b = sin(dot(point, direction_b) * 0.57 + time_phase * 0.07 + 1.9) * 0.5 + 0.5;
	float group_shape = smoothstep(0.16, 0.84, group_a * 0.72 + group_b * 0.28);
	float group_envelope = mix(1.0, mix(0.48, 1.22, group_shape), wave_grouping);

	float phase_a = dot(point, direction_a) * 6.283185 + bend + cross_bend - time_phase;
	float phase_b = dot(point, direction_b) * 6.283185 * secondary_scale
		- bend * 0.38 - time_phase * sqrt(secondary_scale) + 1.7;
	float phase_c = dot(point, direction_c) * 6.283185 * detail_frequency
		+ bend * 0.18 - time_phase * sqrt(detail_frequency) + 4.1;
	float phase_d = dot(point, direction_d) * 6.283185 * fine_scale
		- bend * 0.12 - time_phase * sqrt(fine_scale) + 0.8;

	vec2 wave_a = shaped_wave(phase_a, wave_crest_sharpness);
	vec2 wave_b = shaped_wave(phase_b, wave_crest_sharpness * 0.72);
	vec2 wave_c = shaped_wave(phase_c, wave_crest_sharpness * 0.28);
	vec2 wave_d = shaped_wave(phase_d, wave_crest_sharpness * 0.18);
	float amplitude_a = 0.66 * group_envelope;
	float amplitude_b = mix(0.14, 0.28, variation);
	float amplitude_c = 0.085 * wind_ripple_strength;
	float amplitude_d = 0.050 * wind_ripple_strength;
	float height = wave_a.x * amplitude_a + wave_b.x * amplitude_b
		+ wave_c.x * amplitude_c + wave_d.x * amplitude_d;
	vec2 slope = direction_a * wave_a.y * amplitude_a
		+ direction_b * wave_b.y * amplitude_b * min(secondary_scale, 1.45)
		+ direction_c * wave_c.y * amplitude_c * min(detail_frequency, 2.15)
		+ direction_d * wave_d.y * amplitude_d * min(fine_scale, 2.35);
	return vec3(slope, height);
}
