vec2 ember_swash_rise(sampler2D ground, vec2 uv, vec2 texel) {
	vec2 x = vec2(texel.x, 0.0);
	vec2 z = vec2(0.0, texel.y);
	return vec2(textureLod(ground, uv + x, 0.0).r - textureLod(ground, uv - x, 0.0).r,
		textureLod(ground, uv + z, 0.0).r - textureLod(ground, uv - z, 0.0).r);
}

// The shallow crest keeps the incoming phase at the shore point. It travels
// across the local shelf, so its bend is in the water, not in the foam UV.
vec3 ember_swash(vec2 world, float clock, float datum_depth, vec4 motion, bool lake, vec2 rise, float cell) {
	float bank = smoothstep(-0.49, -0.07, datum_depth)
		* (1.0 - smoothstep(0.38, 1.27, datum_depth));
	if (bank < 0.001 || motion.x <= 0.0) return vec3(0.0);
	float grade = length(rise) / max(2.0 * cell, 0.1);
	vec2 heading = ember_ocean_heading(motion);
	vec2 uphill = rise / max(length(rise), 0.001);
	float known_bank = smoothstep(0.04, 0.19, grade);
	vec2 shoreward = mix(heading, uphill, known_bank);
	shoreward = length(shoreward) < 0.03 ? uphill : normalize(shoreward);
	float exposed = smoothstep(-0.29, 0.73, dot(heading, uphill));
	bank *= mix(1.0, mix(lake ? 0.71 : 0.34, 1.0, exposed), known_bank);
	float distance = clamp(datum_depth / max(grade, 0.16), -2.0, 7.0);
	vec2 boundary = world + shoreward * distance;
	vec2 across = vec2(-heading.y, heading.x);
	float k = ember_ocean_number(motion) * (lake ? 1.45 : 1.0);
	float omega = ember_ocean_speed(k, motion);
	float side = dot(boundary, across);
	float bend = 0.60 * sin(side * 0.27 + clock * 0.14)
		+ 0.22 * sin(dot(boundary, heading) * 0.19 - clock * 0.19);
	if (!lake) {
		bend += 0.29 * sin(side * 1.16 + sin(side * 0.43) - clock * 0.32)
			+ 0.14 * sin(side * 2.37 + dot(boundary, heading) * 0.31 + clock * 0.16);
	}
	float crowd = 1.13 + 0.33 * (1.0 - smoothstep(0.0, 3.2, distance));
	float phase = k * (dot(boundary, heading) - distance * crowd) - clock * omega + bend;
	float crossing = phase * 1.62 + side * 0.32 + 1.2;
	float swell = 0.83 * sin(phase) + 0.17 * sin(crossing);
	float rate = -omega * (0.83 * cos(phase) + 0.2754 * cos(crossing));
	float groups = 0.68 + 0.32 * sin(side * 0.19 - clock * 0.41 + 0.4);
	if (!lake) groups *= 0.84 + 0.16 * sin(side * 0.78 + sin(side * 0.21));
	float amplitude = (lake ? 0.075 : 0.213) * sqrt(motion.x) * bank;
	return vec3(swell * amplitude * groups,
		smoothstep(0.12, 0.68, swell) * smoothstep(-0.10, 0.55, rate) * bank * groups,
		smoothstep(0.08, 0.84, -rate) * bank);
}

float ember_swash_foam_energy(float crest) {
	return 1.0 - exp(-5.2 * crest);
}

// One coarse set of water pockets in the fresh film. The Scatter atlas has
// many cells across one repeat, so convert the controls from metres per cell
// into the world span of the whole atlas.
float ember_swash_film(vec2 world, vec4 pattern, vec4 surf, float wobble, float energy) {
	float tile = max(pattern.x * sqrt(surf.z / 0.53), 0.24);
	float cells_per_repeat = 0.035 * float(textureSize(ember_scatter_foam_lace, 0).x);
	vec2 grain = world / (tile * max(1.0, cells_per_repeat));
	vec2 bend = vec2(textureLod(ember_scatter_foam_noise, grain * 1.7, 0.0).r,
		textureLod(ember_scatter_foam_noise, grain.yx * 1.9 + vec2(0.52, 0.4), 0.0).r) - 0.5;
	vec2 web = grain + bend * pattern.z * (0.021 + wobble * 0.036);
	float pocket = textureLod(ember_scatter_foam_lace, web, 0.7).r;
	float width = mix(0.32, 0.54, smoothstep(0.08, 0.87, energy));
	width *= mix(0.68, 1.35, clamp((pattern.y - 0.35) / 1.45, 0.0, 1.0));
	return 1.0 - smoothstep(width * 0.76, width + 0.085, pocket);
}
