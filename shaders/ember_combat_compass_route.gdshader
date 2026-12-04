shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform bool soft_light = false;
varying vec3 route_position;

void vertex() {
	route_position = VERTEX;
}

void fragment() {
	float traveling_light = pow(0.5 + 0.5 * sin(TIME * 4.0 - dot(route_position.xz, vec2(1.7, 1.3))), 4.0);
	ALBEDO = COLOR.rgb * (0.90 + 0.24 * traveling_light);
	ALPHA = COLOR.a * (0.88 + 0.12 * traveling_light);
	if (soft_light) {
		float core = smoothstep(0.25, 0.84, COLOR.a);
		ALBEDO = COLOR.rgb * (0.83 + core * 0.23 + traveling_light * 0.15);
		ALPHA = COLOR.a * (0.72 + core * 0.20 + traveling_light * 0.08);
	}
}
