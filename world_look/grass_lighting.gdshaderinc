// Shared grass lighting from grass_dylearn.gdshader. See ember_assets/Dylearn-MIT.txt.
float ember_vegetation_diffuse(float facing, float attenuation) {
	float amount = facing + attenuation - 1.0 + 0.35;
	float cut = 1.0 / 3.0;
	float boundary = clamp(floor(amount / cut + 0.5) * cut, 0.0, 1.0);
	float half_width = 0.1275 * cut;
	float blend = smoothstep(max(0.0, boundary - half_width), min(1.0, boundary + half_width), amount);
	return mix(boundary, min(boundary + cut, 1.0), blend);
}

vec3 ember_vegetation_soft_shade(float facing, float visibility, float bands, vec3 shade, vec3 sun) {
	float soft = smoothstep(-0.48, 0.78, facing + visibility - 1.0);
	float accents = ember_vegetation_diffuse(facing, visibility);
	return mix(shade, sun, mix(soft, accents, bands));
}

#ifndef EMBER_VEGETATION_CUSTOM_LIGHT
void light() {
	float diffuse = ember_vegetation_diffuse(dot(NORMAL, LIGHT), ATTENUATION);
	DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, LIGHT_COLOR * diffuse / PI);
}
#endif

