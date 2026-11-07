shader_type spatial;
render_mode unshaded, depth_draw_never, cull_back, blend_mix;

#include "res://shaders/ember_surface_grid.gdshaderinc"

uniform mat4 world_to_arena;
uniform vec2 grid_origin;
uniform vec2 grid_size;
uniform float cell_size = 1.2;
uniform vec4 line_color : source_color = vec4(0.85, 0.94, 1.0, 0.66);
uniform sampler2D cell_colors : source_color, filter_nearest, repeat_disable;
varying vec2 arena_xz;

void vertex() {
	arena_xz = (world_to_arena * MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 position = arena_xz - grid_origin;
	// Half a pixel beyond the boundary keeps the outer frame complete.
	vec2 margin = fwidth(position) * 0.7;
	if (any(lessThan(position, -margin)) || any(greaterThan(position, grid_size + margin))) { discard; }
	float line = surface_grid_line(position, cell_size, 1.25, 0.002);
	vec4 fill = textureLod(cell_colors, position / grid_size, 0.0);
	vec2 phase = fract(position / cell_size);
	float edge = min(min(phase.x, phase.y), min(1.0 - phase.x, 1.0 - phase.y));
	fill.a *= smoothstep(0.035, 0.07, edge);
	float line_alpha = line * line_color.a;
	float alpha = line_alpha + fill.a * (1.0 - line_alpha);
	if (alpha < 0.01) { discard; }
	ALBEDO = (line_color.rgb * line_alpha + fill.rgb * fill.a * (1.0 - line_alpha)) / alpha;
	ALPHA = alpha;
}
