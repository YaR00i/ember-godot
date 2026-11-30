// A mode shared by the simulated boundary and its seaward continuation.
// The last two channels are the slopes inland and along the boundary.
vec3 runoff_wind_mode(int index, float time, float lateral, float offshore_distance,
		float period, float depth) {
	float mode = float(index);
	float omega = 6.2831853 * (0.68 + mode * 0.16) / period;
	float k = omega / sqrt(9.81 * max(depth, 0.8));
	float angle = (0.10 + mode * 0.019) * lateral + mode * 2.37;
	float bend = (0.16 + mode * 0.021) * lateral + mode * 1.73;
	float strength = 0.88 + 0.22 * cos(angle);
	float side_k = float((index * 3) % 7 - 3) * 0.072 * k;
	float phase = omega * time + k * offshore_distance - side_k * lateral
		+ mode * mode * 1.73 + 0.95 * sin(bend);
	float height = sin(phase);
	float slope = cos(phase) * strength;
	float strength_slope = -0.22 * (0.10 + mode * 0.019) * sin(angle);
	float phase_slope = -side_k + 0.95 * (0.16 + mode * 0.021) * cos(bend);
	return vec3(height * strength, -k * slope, phase_slope * slope + strength_slope * height);
}
