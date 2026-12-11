// Wind boundary shared by the runoff solver and its sea approach.
vec3 runoff_wind_mode(int index, float time, float lateral, float offshore_distance,
		float period, float depth) {
	float mode = float(index);
	float center_frequency = 0.68 + mode * 0.16;
	float phase_speed = sqrt(9.81 * max(depth, 0.8));
	float phase0 = mode * mode * 1.73;
	float bend = (0.16 + mode * 0.021) * lateral + mode * 1.73;
	float led = 0.55 * sin(bend);
	float led_slope = 0.55 * (0.16 + mode * 0.021) * cos(bend);
	float envelope_angle = (0.10 + mode * 0.019) * lateral + mode * 2.37;
	float strength = 0.88 + 0.22 * cos(envelope_angle);
	float strength_slope = -0.22 * (0.10 + mode * 0.019) * sin(envelope_angle);
	vec3 result = vec3(0.0);

	// Near frequencies travel at different headings. Their overlap changes as groups pass.
	for (int direction = 0; direction < 3; ++direction) {
		float offset = float(direction - 1);
		float width = mix(0.58, 0.93, float((index * 5 + direction * 3) % 7) / 6.0);
		float theta = offset * width;
		float detune = offset * mix(0.055, 0.110, float((index * 3 + direction * 2) % 7) / 6.0);
		float omega = 6.2831853 * (center_frequency + detune) / period;
		float k = omega / phase_speed;
		float weight = direction == 1 ? 0.70710678 : 0.5;
		float side_phase = offset * (1.8 + 1.19 * mode) + offset * offset * (0.83 + 0.73 * mode);
		float along_k = k * cos(theta);
		float cross_k = k * sin(theta);
		float phase = omega * time + along_k * offshore_distance - cross_k * lateral
			+ phase0 + led + side_phase;
		float height = sin(phase);
		float slope = cos(phase) * strength;
		result += weight * vec3(height * strength, -along_k * slope,
			(led_slope - cross_k) * slope + strength_slope * height);
	}
	// The three directions retain the spectral weights. Their overlap near the
	// island needs this gain to match the magnitude of the authored wind look.
	return result * 1.39;
}
