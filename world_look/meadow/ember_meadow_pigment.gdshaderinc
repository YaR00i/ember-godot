float meadow_pigment_noise(vec2 point) {
	vec2 tile = floor(point);
	vec2 f = fract(point);
	f = f * f * (3.0 - 2.0 * f);
	vec4 dots = vec4(dot(tile, vec2(127.1,311.7))) + vec4(0.0,127.1,311.7,438.8);
	vec4 values = fract(sin(dots) * 43758.54);
	return mix(mix(values.x, values.y, f.x), mix(values.z, values.w, f.x), f.y);
}

float meadow_patch_density(vec2 root, float strength) {
	vec2 bend = vec2(
		meadow_pigment_noise(root * 0.27 + vec2(5.2, 8.6)),
		meadow_pigment_noise(root * 0.27 + vec2(12.8, 1.4)));
	vec2 patch_uv = (root + (bend - vec2(0.5)) * 2.4) * 0.36;
	float patch = 0.82 * meadow_pigment_noise(patch_uv + vec2(43.6, 51.2))
		+ 0.18 * meadow_pigment_noise(root * 0.92 + vec2(18.9, 6.7));
	return mix(1.0, smoothstep(0.36, 0.64, patch), strength);
}

float sample_meadow_pigment(vec2 root) {
	return 0.77 * meadow_pigment_noise(root * 0.46)
		+ 0.23 * meadow_pigment_noise(root * 0.91 + vec2(18.2,29.3));
}

vec3 meadow_field_tone(float pigment_variation) {
	return mix(vec3(0.81,0.94,1.22), vec3(1.17,1.06,0.73), smoothstep(0.10,0.88,pigment_variation));
}
