shader_type canvas_item;
render_mode unshaded;

uniform sampler2D levels : filter_linear, repeat_disable;
uniform sampler2D floor_field : filter_linear, repeat_disable;
uniform vec2 from_uv;
uniform vec2 to_uv;
uniform float sea_level;

void fragment() {
	vec2 field_uv = mix(from_uv, to_uv, UV.x);
	vec4 water = texture(levels, field_uv);
	float bed = texture(floor_field, field_uv).r;
	// Vertical scale is fixed relative to the sea datum, matching the caption.
	float elevation = sea_level + mix(1.5, -3.0, UV.y);
	float pixel = max(fwidth(elevation), 0.001);
	vec3 color = vec3(0.08, 0.12, 0.18);
	float datum = 1.0 - smoothstep(pixel, pixel * 2.0, abs(elevation - sea_level));
	color = mix(color, vec3(0.43, 0.53, 0.65), datum * 0.65);
	float below_surface = 1.0 - smoothstep(0.0, pixel, elevation - water.r);
	float wet = smoothstep(0.0, 0.02, water.g);
	vec3 blue = mix(vec3(0.12, 0.31, 0.57), vec3(0.21, 0.71, 0.87),
		exp(-max(water.r - elevation, 0.0) * 0.95));
	color = mix(color, blue, below_surface * wet);
	float surface = 1.0 - smoothstep(pixel * 0.5, pixel * 2.0, abs(elevation - water.r));
	color = mix(color, vec3(0.79, 0.96, 1.0), wet * surface);
	float below_bed = 1.0 - smoothstep(0.0, pixel, elevation - bed);
	color = mix(color, mix(vec3(0.22, 0.20, 0.18), vec3(0.61, 0.49, 0.35),
		exp(-max(bed - elevation, 0.0) * 1.3)), below_bed);
	COLOR = vec4(color, 1.0);
}
