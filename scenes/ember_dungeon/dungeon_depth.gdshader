shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

uniform vec4 shadow_tone : source_color;
uniform vec4 mist_tone : source_color;
varying vec3 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_point.xz * 0.18;
	float wash = 0.52 + 0.22 * sin(p.x + sin(p.y * 0.64))
		+ 0.11 * sin(p.y * 1.14 - p.x * 0.35);
	float distance_fade = clamp(length(VERTEX) / 42.0, 0.0, 1.0);
	ALBEDO = mix(shadow_tone.rgb, mist_tone.rgb, wash * distance_fade + 0.12);
}
