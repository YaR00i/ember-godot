shader_type spatial;

uniform vec4 glow_tint : source_color;

void fragment() {
	float flame = sin(TIME * 2.5 + UV.y * 3.6) * 0.045
		+ sin(TIME * 4.1 + UV.x * 2.1) * 0.022;
	ALBEDO = glow_tint.rgb * 0.52;
	EMISSION = glow_tint.rgb * (0.32 + flame);
	ROUGHNESS = 0.74;
}
