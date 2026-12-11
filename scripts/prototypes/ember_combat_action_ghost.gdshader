shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

instance uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D base_texture : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 base_factor : source_color = vec4(1.0);
uniform vec3 tint : source_color = vec3(0.58, 0.83, 0.91);
uniform vec3 edge : source_color = vec3(0.94, 0.84, 0.62);

void fragment() {
	float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.4);
	vec4 base = texture(base_texture, UV) * base_factor;
	if (base.a < 0.1) {
		discard;
	}
	ALBEDO = mix(mix(base.rgb, tint, 0.35), edge, rim * 0.65);
	EMISSION = ALBEDO * rim * 0.12;
	ALPHA = strength * base.a * (0.43 + rim * 0.34);
}
