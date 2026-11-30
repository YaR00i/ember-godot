shader_type spatial;
render_mode specular_disabled;

#include "res://world_look/grass_lighting.gdshaderinc"

float painted_leaf(vec2 uv, vec2 center, vec2 axis, vec2 size) {
	vec2 point = uv - center;
	vec2 along = vec2(dot(point, axis), dot(point, vec2(-axis.y, axis.x))) / size;
	float edge = abs(along.x) + along.y * along.y;
	return 1.0 - smoothstep(0.72, 1.0, edge);
}

void fragment() {
	float highlights = painted_leaf(UV, vec2(0.35, 0.57), vec2(0.8, 0.6), vec2(0.17, 0.07))
		+ painted_leaf(UV, vec2(0.64, 0.69), vec2(0.6, 0.8), vec2(0.13, 0.06));
	float shade = painted_leaf(UV, vec2(0.55, 0.39), vec2(0.8, 0.6), vec2(0.19, 0.09))
		+ painted_leaf(UV, vec2(0.75, 0.46), vec2(0.96, -0.28), vec2(0.11, 0.05));
	ALBEDO = COLOR.rgb * (1.0 + 0.16 * highlights - 0.19 * shade);
	ROUGHNESS = 1.0;
}
