shader_type spatial;

void fragment() {
	float height = COLOR.r;
	float plane = COLOR.g;
	float hue = COLOR.b;
	vec3 violet = mix(vec3(0.22, 0.048, 0.51), vec3(0.21, 0.15, 0.59), hue);
	vec3 tint = mix(vec3(0.023, 0.012, 0.065), violet, smoothstep(0.03, 0.85, height));
	tint *= mix(0.64, 1.40, plane);
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
	float tip = smoothstep(0.68, 0.97, height);
	vec3 sheen = mix(vec3(0.30, 0.19, 0.58), vec3(0.56, 0.50, 0.85), plane);
	ALBEDO = mix(tint, sheen, tip * 0.54 + fresnel * 0.24);
	ROUGHNESS = mix(0.31, 0.15, height);
	SPECULAR = 0.78;
	EMISSION = tint * (0.24 + plane * 0.26) + sheen * (tip * 0.18 + fresnel * 0.13);
}
