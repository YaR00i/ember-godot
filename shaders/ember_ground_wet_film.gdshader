shader_type spatial;
render_mode depth_draw_never;

uniform sampler2D coverage_map : source_color, filter_linear_mipmap, repeat_disable;

void fragment() {
	vec4 patch = texture(coverage_map, UV);
	float pool = smoothstep(0.055, 0.16, patch.b);
	float mask = smoothstep(0.35, 0.86, patch.a) * pool;
	if (mask < 0.004) { discard; }
	vec3 n = normalize(NORMAL);
	float fresnel = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 2.6);
	vec3 reflection = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz);
	float sky = smoothstep(-0.12, 0.68, reflection.y);
	ALBEDO = vec3(0.07, 0.11, 0.14);
	ROUGHNESS = 0.055;
	SPECULAR = 0.82;
	EMISSION = mix(vec3(0.29, 0.34, 0.38), vec3(0.11, 0.24, 0.42), sky) * (0.10 + 0.65 * fresnel);
	ALPHA = mask * (0.30 + 0.52 * fresnel);
}
